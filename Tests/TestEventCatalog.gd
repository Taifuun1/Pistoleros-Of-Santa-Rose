extends SceneTree

## Pure validation for the neutral event catalog, canonical production content
## and bounded definition graphs.

const ValidatorScript = preload("res://Data/Events/EventDefinitionValidator.gd")
const CatalogScript = preload("res://Data/Events/EventCatalog.gd")
const ModifierDataScript = preload("res://Data/Events/ModifierData.gd")
const ResolverScript = preload("res://Events/EventOutcomeResolver.gd")
const ZoneCatalogScript = preload("res://Overworld/OverworldZoneCatalog.gd")

var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_testProductionCatalog()
	_testProductionCoverage()
	_testRandomOutcomes()
	_testSequenceOutcomes()
	_testLootQuantityRanges()
	_testNoLegacySchema()
	_testGraphValidation()
	_testGraphEdgeCases()
	_testPoolIsolationAndCopies()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	quit(failures)


func _testProductionCatalog() -> void:
	print("--- Production catalog ---")
	var catalog = CatalogScript.new()
	var errors: Array[String] = catalog.validateAll(ZoneCatalogScript.new())
	_check(errors.is_empty(), "production event catalog validates: %s" % [errors])
	var wild_pool: Dictionary = catalog.getPool("overworld", "wild_west")
	_check(wild_pool.has("rattlesnake"), "generic ids are canonical snake_case")
	_check(wild_pool.has("abandoned_wagon"), "generic events are pooled by id")
	_check(wild_pool.has("wild_west_cache_raiders"), "Zone-specific canonical ids are preserved")
	var definition: Dictionary = wild_pool.get("rattlesnake", {})
	_check(str(definition.get("title", "")) == "Rattlesnake", "the display title is retained")
	_check(
		(
			definition.has("steps")
			and definition.steps.has("start")
			and definition.id == "rattlesnake"
		),
		"canonical content authors explicit steps directly"
	)
	_check(
		catalog.getEvent("overworld", "wild_west", "rattlesnake").title == "Rattlesnake",
		"getEvent resolves by canonical id"
	)
	_check(
		catalog.getEventByTitle("overworld", "wild_west", "Rattlesnake").id == "rattlesnake",
		"title lookup resolves the same definition"
	)
	_check(
		catalog.getTitlePool("overworld", "wild_west").has("Rattlesnake"),
		"the compatibility title pool exposes the same entry"
	)
	var location_pool: Dictionary = catalog.getPool("location", "wild_west")
	_check(
		(
			!location_pool.is_empty()
			and location_pool.has("wild_west_waylayers")
			and location_pool.has("quiet_spring")
		),
		"Location catalog authors its own generic and Zone pool"
	)
	_check(!location_pool.has("rattlesnake"), "Location catalog never borrows an Overworld event")


func _testProductionCoverage() -> void:
	print("\n--- Production graph and outcome coverage ---")
	var catalog = CatalogScript.new()
	var zone_catalog = ZoneCatalogScript.new()
	var outcomes := []
	var has_three_step := false
	var encounter_surfaces := {}
	var encounter_zones := {}
	for surface in ["overworld", "location"]:
		for zoneId in zone_catalog.zoneIds():
			var pool: Dictionary = catalog.getPool(surface, zoneId)
			_check(!pool.is_empty(), "%s pool '%s' authors events" % [surface, zoneId])
			var zone_has_encounter := false
			for eventIdValue in pool:
				var eventId := str(eventIdValue)
				var definition: Dictionary = pool[eventIdValue]
				_check(
					(
						definition.get("id", "") == eventId
						and definition.has("steps")
						and !definition.has("choices")
					),
					"production event '%s' is canonical %s content" % [eventId, surface]
				)
				if _max_depth(definition) >= 3:
					has_three_step = true
				for stepIdValue in definition.get("steps", {}):
					var step: Dictionary = definition.steps[stepIdValue]
					for choice in step.get("choices", []):
						if !(choice is Dictionary) or !(choice as Dictionary).has("outcome"):
							continue
						var outcome: Dictionary = choice.outcome
						var kind := str(outcome.get("kind", ""))
						outcomes.append(
							{
								"surface": surface,
								"zone": zoneId,
								"event_id": eventId,
								"kind": kind,
								"outcome": outcome
							}
						)
						var encounterZone := str(
							outcome.get("poolZone", outcome.get("zoneId", ""))
						)
						if kind == "encounter" and encounterZone == zoneId:
							zone_has_encounter = true
							encounter_surfaces[surface] = true
			if zone_has_encounter:
				encounter_zones["%s:%s" % [surface, zoneId]] = true
	_check(has_three_step, "production content includes a three-step event")
	for surface in ["overworld", "location"]:
		_check(
			encounter_surfaces.has(surface),
			"%s content includes a Shootout representative" % surface
		)
		for zoneId in zone_catalog.zoneIds():
			_check(
				encounter_zones.has("%s:%s" % [surface, zoneId]),
				(
					"%s Zone '%s' has a Shootout representative through its canonical pool"
					% [surface, zoneId]
				)
			)

	var resource_gain := false
	var resource_loss := false
	var positive_member := false
	var negative_member := false
	var positive_party := false
	var negative_party := false
	var positive_trade := false
	var mitigation := false
	var flavor := false
	for entry in outcomes:
		var outcome: Dictionary = entry.outcome
		var kind := str(entry.kind)
		if kind == "loot":
			for itemValue in outcome.get("items", []):
				if (
					itemValue is Dictionary
					and str((itemValue as Dictionary).get("kind", "")) == "resource"
					and (
						(itemValue as Dictionary).get("quantity", 0) is Dictionary
						or int((itemValue as Dictionary).get("quantity", 0)) > 0
					)
				):
					resource_gain = true
		elif kind == "resource_loss":
			resource_loss = true
		elif kind == "modifier" or kind == "trade":
			var definition: Dictionary = ModifierDataScript.getDefinition(
				str(outcome.get("modifier_id", ""))
			)
			var positive := true
			var has_amount := false
			for modifier in definition.get("modifiers", []):
				if (
					modifier is Dictionary
					and typeof((modifier as Dictionary).get("amount", null)) == TYPE_INT
				):
					has_amount = true
					if int((modifier as Dictionary).amount) < 0:
						positive = false
			var scope := str(outcome.get("scope", ""))
			if kind == "modifier" and has_amount:
				if scope == "member" and positive:
					positive_member = true
				if scope == "member" and !positive:
					negative_member = true
				if scope == "party" and positive:
					positive_party = true
				if scope == "party" and !positive:
					negative_party = true
			if kind == "trade" and positive and !(outcome.get("resources", []) as Array).is_empty():
				positive_trade = true
			if kind == "trade" and str(definition.get("replaces", "")) != "":
				mitigation = true
		elif kind == "none" or kind == "text":
			flavor = true
	_check(resource_gain, "production loot grants a resource stack")
	_check(resource_loss, "production content includes a resource-loss outcome")
	_check(
		positive_member and negative_member and positive_party and negative_party,
		"production content covers positive and negative member/Party modifiers"
	)
	_check(positive_trade, "production content includes a positive resource trade")
	_check(mitigation, "production content includes a mitigation trade")
	_check(flavor, "production content includes flavor-only outcomes")
	var fixed_member_target := false
	for entry in outcomes:
		var outcome: Dictionary = entry.outcome
		if (
			str(entry.kind) in ["modifier", "trade"]
			and str(outcome.get("scope", "")) == "member"
			and outcome.has("member")
		):
			fixed_member_target = true
	_check(
		!fixed_member_target, "production member-scope outcomes select a random active Party member"
	)


func _testRandomOutcomes() -> void:
	print("\n--- Weighted random outcomes and production strongbox ---")
	var resolver = ResolverScript.new()
	var choice := {
		"id": "roll",
		"label": "Roll",
		"result_text": "Fallback",
		"outcome":
		{
			"kind": "random",
			"outcomes":
			[
				{"id": "first", "weight": 1, "result_text": "First", "outcome": {"kind": "none"}},
				{"id": "second", "weight": 2, "result_text": "Second", "outcome": {"kind": "text"}},
				{"id": "third", "weight": 1, "outcome": {"kind": "none"}},
			],
		},
	}
	_check(bool(resolver.canResolve(choice).success), "three weighted outcome branches validate")
	var rng := RandomNumberGenerator.new()
	rng.seed = 91827
	var seen := {}
	var resolvedKinds := {}
	for _index in 40:
		var prepared: Dictionary = resolver.prepare(choice, {"rng": rng})
		seen[str(prepared.get("random_outcome_id", ""))] = true
		resolvedKinds[str(prepared.get("kind", ""))] = true
	_check(
		seen.size() == 3 and resolvedKinds.has("none") and resolvedKinds.has("text"),
		"selection covers every branch and resolves its concrete kind"
	)
	var missing: Dictionary = resolver.prepare({"outcome": {"kind": "random", "outcomes": []}})
	_check(!bool(missing.success), "an empty random outcome list is rejected")
	var single := choice.duplicate(true)
	single.outcome.outcomes = [single.outcome.outcomes[0]]
	_check(!bool(resolver.canResolve(single).success), "a single random branch is rejected")
	var badWeight := choice.duplicate(true)
	badWeight.outcome.outcomes[0].weight = 0
	_check(
		!bool(resolver.canResolve(badWeight).success), "a non-positive branch weight is rejected"
	)
	var nested := choice.duplicate(true)
	nested.outcome.outcomes[0].outcome = {"kind": "random", "outcomes": []}
	_check(!bool(resolver.canResolve(nested).success), "nested random outcomes are rejected")

	var catalog = CatalogScript.new()
	var camp: Dictionary = catalog.getEvent("overworld", "kipley_wilds", "kipley_wilds_outlaw_camp")
	var attackOutcome := {}
	var sneakOutcome := {}
	for stepValue in camp.get("steps", {}).values():
		for campChoice in (stepValue as Dictionary).get("choices", []):
			if str(campChoice.id) == "attack_outlaws":
				attackOutcome = campChoice.outcome
			elif str(campChoice.id) == "sneak_attack_outlaws":
				sneakOutcome = campChoice.outcome
	_check(
		(
			str(sneakOutcome.get("kind", "")) == "random"
			and (sneakOutcome.get("outcomes", []) as Array).size() == 2
		),
		"sneak attack is the first production random outcome"
	)
	var strongbox := {}
	var discovered := {}
	for branchValue in sneakOutcome.get("outcomes", []):
		var branch: Dictionary = branchValue
		if str(branch.get("id", "")) == "strongbox":
			strongbox = branch
		elif str(branch.get("id", "")) == "discovered":
			discovered = branch
	_check(
		(
			!strongbox.is_empty()
			and !discovered.is_empty()
			and int(strongbox.weight) == int(discovered.weight)
		),
		"strongbox and discovery have equal 50/50 weights"
	)
	_check(
		discovered.get("outcome", {}) == attackOutcome,
		"discovery launches the exact attack_outlaws encounter"
	)
	var expectedTablePath := "res://Data/Shootout/LootTables/KipleyWildsWeaponOrEquipment.gd"
	_check(
		str((strongbox.get("outcome", {}) as Dictionary).get("table", "")) == expectedTablePath,
		"strongbox success uses the weapon or equipment loot table"
	)
	var reward: Dictionary = resolver.prepare(
		{"outcome": strongbox.outcome}, {"rng": rng, "zoneId": "kipley_wilds"}
	)
	_check(bool(reward.get("success", false)), "strongbox preparation succeeds: %s" % str(reward.get("reason", "")))
	if !bool(reward.get("success", false)):
		return
	var transaction: Dictionary = reward.get("transaction", {})
	_check(
		int(transaction.get("money", -1)) >= 18 and int(transaction.get("money", -1)) <= 28,
		"strongbox preparation rolls its guaranteed money"
	)
	var items: Array = transaction.get("items", [])
	var gearCount := 0
	for item in items:
		if item is Dictionary and ["weapon", "equipment"].has(str(item.get("itemType", ""))):
			gearCount += 1
	var tableScript = load(expectedTablePath)
	var tableHolder = tableScript.new()
	var expectedRolls := int(tableHolder.data.get("rolls", 0))
	tableHolder.free()
	_check(
		expectedRolls > 0 and items.size() == expectedRolls and gearCount == expectedRolls,
		"strongbox preparation generates one random gear item per authored table roll (expected %d, got %d)" % [expectedRolls, items.size()]
	)


func _testSequenceOutcomes() -> void:
	print("\n--- Ordered sequence outcomes ---")
	var resolver = ResolverScript.new()
	var zoneCatalog = ZoneCatalogScript.new()
	var valid := {
		"outcome":
		{
			"kind": "sequence",
			"outcomes":
			[
				{"kind": "loot", "money": 4},
				{"kind": "injury", "amount": 2},
				{"kind": "encounter", "poolZone": "wild_west"},
			],
		},
	}
	_check(
		bool(resolver.canResolve(valid, zoneCatalog).success),
		"loot, injury and a trailing Shootout validate as a sequence"
	)
	var prepared: Dictionary = resolver.prepare(valid, {})
	_check(
		(
			bool(prepared.success)
			and str(prepared.kind) == "sequence"
			and int(prepared.transaction.money) == 4
			and (prepared.children as Array).size() == 3
			and (prepared.outcome.outcomes as Array).size() == 3
		),
		"sequence preparation preserves children and merges the party transaction"
	)
	var invalidOutcomes := [
		{"kind": "sequence"},
		{"kind": "sequence", "outcomes": [{"kind": "loot", "money": 1}]},
		{
			"kind": "sequence",
			"outcomes":
			[
				{"kind": "loot", "money": 1},
				{"kind": "loot", "money": 1},
				{"kind": "loot", "money": 1},
				{"kind": "loot", "money": 1},
				{"kind": "loot", "money": 1},
			],
		},
		{
			"kind": "sequence",
			"outcomes": [{"kind": "none"}, {"kind": "loot", "money": 1}],
		},
		{
			"kind": "sequence",
			"outcomes": [{"kind": "text"}, {"kind": "loot", "money": 1}],
		},
		{
			"kind": "sequence",
			"outcomes":
			[
				{"kind": "random", "outcomes": [{"kind": "none"}, {"kind": "text"}]},
				{"kind": "loot", "money": 1},
			],
		},
		{
			"kind": "sequence",
			"outcomes":
			[
				{
					"kind": "sequence",
					"outcomes": [{"kind": "injury", "amount": 1}, {"kind": "loot", "money": 1}],
				},
				{"kind": "loot", "money": 1},
			],
		},
		{
			"kind": "sequence",
			"outcomes":
			[
				{"kind": "encounter", "poolZone": "wild_west"},
				{"kind": "injury", "amount": 1},
			],
		},
		{
			"kind": "sequence",
			"outcomes":
			[
				{"kind": "encounter", "poolZone": "wild_west"},
				{"kind": "scene", "sceneKey": "overworld"},
			],
		},
		{
			"kind": "sequence",
			"outcomes":
			[
				{"kind": "injury", "amount": 1},
				{"kind": "encounter", "poolZone": "wild_west"},
			],
			"extra": true,
		},
	]
	for index in invalidOutcomes.size():
		_check(
			!bool(resolver.canResolve({"outcome": invalidOutcomes[index]}, zoneCatalog).success),
			"malformed sequence outcome %d is rejected" % index
		)
	var nestedRandom := {
		"outcome":
		{
			"kind": "random",
			"outcomes":
			[
				{
					"id": "ambush",
					"weight": 1,
					"outcome":
					{
						"kind": "sequence",
						"outcomes":
						[
							{"kind": "injury", "amount": 1},
							{"kind": "loot", "money": 1},
						],
					},
				},
				{"id": "quiet", "weight": 1, "outcome": {"kind": "none"}},
			],
		},
	}
	_check(
		bool(resolver.canResolve(nestedRandom, zoneCatalog).success),
		"random branches can contain sequences"
	)
	var nestedBoth := {
		"outcome":
		{
			"kind": "random",
			"outcomes":
			[
				{
					"id": "ambush",
					"weight": 1,
					"outcome":
					{
						"kind": "sequence",
						"outcomes":
						[
							{"kind": "loot", "money": 1},
							{"kind": "injury", "amount": 1},
						],
					},
				},
				{
					"id": "quiet",
					"weight": 1,
					"outcome":
					{
						"kind": "sequence",
						"outcomes":
						[
							{"kind": "loot", "money": 2},
							{"kind": "injury", "amount": 1},
						],
					},
				},
			],
		},
	}
	var nestedRng := RandomNumberGenerator.new()
	nestedRng.seed = 7789
	var nestedPrepared: Dictionary = resolver.prepare(nestedBoth, {"rng": nestedRng})
	_check(
		(
			bool(nestedPrepared.success)
			and str(nestedPrepared.kind) == "sequence"
			and (nestedPrepared.children as Array).size() == 2
			and nestedPrepared.has("transaction")
			and (int(nestedPrepared.transaction.money) == 1 or int(nestedPrepared.transaction.money) == 2)
		),
		"a selected random sequence branch prepares its merged sequence transaction"
	)


func _testLootQuantityRanges() -> void:
	print("\n--- Ranged event loot quantities ---")
	var resolver = ResolverScript.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 33017
	var catalog = CatalogScript.new()
	var meadow: Dictionary = catalog.getEvent("location", "kipley_wilds", "lush_meadow")
	var choicesSeen := {}
	var rolledQuantities := {}
	for stepValue in meadow.get("steps", {}).values():
		for choice in (stepValue as Dictionary).get("choices", []):
			choicesSeen[str(choice.id)] = true
			var entry: Dictionary = choice.outcome.items[0]
			_check(
				str(entry.kind) == "resource" and entry.quantity == {"min": 3, "max": 9},
				"%s uses a 3-9 resource quantity" % str(choice.id)
			)
			var prepared: Dictionary = resolver.prepare(choice, {"rng": rng})
			_check(bool(prepared.success), "%s ranged loot prepares" % str(choice.id))
			if !bool(prepared.success):
				continue
			var item: Dictionary = prepared.transaction.items[0]
			var quantity := int(item.quantity)
			rolledQuantities[quantity] = true
			_check(
				(
					quantity >= 3
					and quantity <= 9
					and str(item.definitionId) == str(entry.definition_id)
				),
				"%s rolls inside its range for the selected herb" % str(choice.id)
			)
			_check(
				int(prepared.outcome.items[0].quantity) == quantity,
				"%s held summary and transaction use the same roll" % str(choice.id)
			)
	_check(choicesSeen.size() == 3, "all three lush_meadow choices use ranged loot")
	_check(rolledQuantities.size() > 1, "meadow quantities vary with the event RNG")
	var invalidMin := {
		"kind": "loot",
		"items":
		[{"kind": "resource", "definition_id": "bee_balm", "quantity": {"min": 0, "max": 3}}]
	}
	_check(
		!bool(resolver.canResolve({"outcome": invalidMin}).success),
		"a zero range minimum is rejected"
	)
	var reversedRange := {
		"kind": "loot",
		"items":
		[{"kind": "resource", "definition_id": "bee_balm", "quantity": {"min": 3, "max": 1}}]
	}
	_check(
		!bool(resolver.canResolve({"outcome": reversedRange}).success),
		"a reversed range is rejected"
	)
	var extraKey := {
		"kind": "loot",
		"items":
		[
			{
				"kind": "resource",
				"definition_id": "bee_balm",
				"quantity": {"min": 1, "max": 3, "chance": 1.0}
			}
		]
	}
	_check(
		!bool(resolver.canResolve({"outcome": extraKey}).success),
		"unknown quantity range keys are rejected"
	)
	var rangeDictOutcome := {"kind": "loot", "money": {"min": 20, "max": 35}}
	_check(
		bool(resolver.canResolve({"outcome": rangeDictOutcome}).success),
		"a ranged inline money dictionary validates"
	)
	var moneyRng := RandomNumberGenerator.new()
	moneyRng.seed = 99173
	var moneyPrepared: Dictionary = resolver.prepare({"outcome": rangeDictOutcome}, {"rng": moneyRng})
	_check(
		(
			bool(moneyPrepared.success)
			and int(moneyPrepared.outcome.money) >= 20
			and int(moneyPrepared.outcome.money) <= 35
			and int(moneyPrepared.transaction.money) == int(moneyPrepared.outcome.money)
		),
		"ranged inline money rolls once for held outcome and transaction"
	)
	var rangeArrayOutcome := {"kind": "loot", "money": [{"min": 20, "max": 35}]}
	_check(
		bool(resolver.canResolve({"outcome": rangeArrayOutcome}).success),
		"an array-wrapped ranged inline money validates"
	)
	var arrayPrepared: Dictionary = resolver.prepare({"outcome": rangeArrayOutcome}, {"rng": moneyRng})
	_check(
		(
			bool(arrayPrepared.success)
			and int(arrayPrepared.outcome.money) >= 20
			and int(arrayPrepared.outcome.money) <= 35
		),
		"array-wrapped ranged inline money rolls inside its range"
	)
	var reversedMoney := {"kind": "loot", "money": {"min": 35, "max": 20}}
	_check(
		!bool(resolver.canResolve({"outcome": reversedMoney}).success),
		"a reversed ranged inline money is rejected"
	)
	var negativeMoney := {"kind": "loot", "money": {"min": -1, "max": 20}}
	_check(
		!bool(resolver.canResolve({"outcome": negativeMoney}).success),
		"negative ranged inline money is rejected"
	)
	var emptyMoneyArray := {"kind": "loot", "money": []}
	_check(
		!bool(resolver.canResolve({"outcome": emptyMoneyArray}).success),
		"an empty ranged money array is rejected"
	)


func _testNoLegacySchema() -> void:
	print("\n--- Legacy authoring path removed ---")
	_check(
		!ResourceLoader.exists("res://Data/Events/EventLegacyAdapter.gd"),
		"the temporary legacy event adapter is removed"
	)
	var catalog_source := FileAccess.get_file_as_string("res://Data/Events/EventCatalog.gd")
	_check(
		!catalog_source.contains("EventLegacyAdapter"), "EventCatalog has no legacy conversion path"
	)
	var validator = ValidatorScript.new()
	var flat := {
		"text": "Flat legacy body.",
		"image_type": "item",
		"choices":
		[
			{"label": "One", "result": "one", "outcome": {"kind": "none"}},
			{"label": "Two", "result": "two", "outcome": {"kind": "none"}},
		],
	}
	var errors: Array[String] = validator.validateEvent(
		"flat_legacy", flat, ZoneCatalogScript.new()
	)
	_check(
		!errors.is_empty(),
		"flat result-only content is rejected by the canonical validator: %s" % [errors]
	)
	var catalog = CatalogScript.new()
	var sources: Dictionary = catalog.SURFACE_FILES
	var files := []
	for surfaceValue in sources:
		var config: Dictionary = sources[surfaceValue]
		files.append(str(config.get("generic", "")))
		var zones: Dictionary = config.get("zones", {})
		for zoneIdValue in zones:
			files.append(str(zones[zoneIdValue]))
	for path in files:
		if !ResourceLoader.exists(path):
			continue
		var holder = load(path).new()
		var events = holder.events
		if holder is Node:
			holder.free()
		for eventIdValue in events:
			var eventData: Dictionary = events[eventIdValue]
			_check(
				!eventData.has("choices") and eventData.get("id", "") == str(eventIdValue),
				(
					"authored file event '%s' in %s uses canonical steps"
					% [str(eventIdValue), path.get_file()]
				)
			)


func _testGraphValidation() -> void:
	print("\n--- Event graph validation ---")
	var validator = ValidatorScript.new()
	var zoneCatalog = ZoneCatalogScript.new()
	_check(
		validator.validateEvent("one", _terminalEvent(["a", "b"], "one"), zoneCatalog).is_empty(),
		"a one-step event validates"
	)
	_check(
		validator.validateEvent("two", _chainedEvent(2, "two"), zoneCatalog).is_empty(),
		"a two-step event validates"
	)
	_check(
		validator.validateEvent("three", _chainedEvent(3, "three"), zoneCatalog).is_empty(),
		"a three-step event validates"
	)
	var four = _chainedEvent(4, "four")
	_check(
		containsText(
			validator.validateEvent("four", four, zoneCatalog), "exceeds the choice limit"
		),
		"a fourth choice is rejected"
	)
	var single = _terminalEvent(["only"], "single")
	_check(
		validator.validateEvent("single", single, zoneCatalog).is_empty(),
		"a single-choice event validates"
	)
	var tooFew = _terminalEvent([], "few")
	_check(
		containsText(validator.validateEvent("few", tooFew, zoneCatalog), "too few choices"),
		"zero choices are rejected"
	)
	var cycle := _chainedEvent(2, "cycle")
	cycle.steps.step_2.choices[0] = {"id": "loop", "label": "Loop", "next_step": "step_1"}
	_check(
		containsText(validator.validateEvent("cycle", cycle, zoneCatalog), "forms a cycle"),
		"a cycle cannot bypass the depth limit"
	)
	var orphan := _terminalEvent(["a", "b"], "orphan")
	orphan.steps["unused"] = {
		"text": "Never reached",
		"choices": [{"id": "x", "label": "X", "result_text": "X", "outcome": {"kind": "none"}}]
	}
	_check(
		containsText(validator.validateEvent("orphan", orphan, zoneCatalog), "unreachable"),
		"unreachable steps are rejected"
	)
	var both := _terminalEvent(["a", "b"], "both")
	both.steps.start.choices[0]["next_step"] = "start"
	_check(
		containsText(validator.validateEvent("both", both, zoneCatalog), "exactly one"),
		"a choice cannot carry both navigation and outcome"
	)
	var missingText := _terminalEvent(["a", "b"], "text")
	missingText.steps.start.choices[0].erase("result_text")
	_check(
		containsText(
			validator.validateEvent("text", missingText, zoneCatalog), "result_text is empty"
		),
		"terminal result text is required"
	)
	var badOutcome := _terminalEvent(["a", "b"], "outcome")
	badOutcome.steps.start.choices[0].outcome = {"kind": "teleport"}
	_check(
		containsText(
			validator.validateEvent("outcome", badOutcome, zoneCatalog), "outcome is unavailable"
		),
		"unsupported outcomes fail validation"
	)
	var badWeight := _terminalEvent(["a", "b"], "weight")
	badWeight.weight = 0
	_check(
		containsText(validator.validateEvent("weight", badWeight, zoneCatalog), "positive integer"),
		"non-positive weight is rejected"
	)


func _testGraphEdgeCases() -> void:
	print("\n--- Event graph identifier edge cases ---")
	var validator = ValidatorScript.new()
	var badId := _terminalEvent(["a", "b"])
	badId.id = "different"
	_check(
		containsText(
			validator.validateEvent("terminal", badId, ZoneCatalogScript.new()), "does not match id"
		),
		"definition id must match its catalog key"
	)
	var badChoice := _terminalEvent(["a", "b"])
	badChoice.steps.start.choices[0].id = "not valid"
	_check(
		containsText(
			validator.validateEvent("terminal", badChoice, ZoneCatalogScript.new()), "valid id"
		),
		"choice ids must be identifiers"
	)
	var duplicate := _terminalEvent(["a", "b"])
	duplicate.steps.start.choices[1].id = "a"
	_check(
		containsText(
			validator.validateEvent("terminal", duplicate, ZoneCatalogScript.new()),
			"duplicate choice id"
		),
		"choice ids must be unique"
	)


func _testPoolIsolationAndCopies() -> void:
	print("\n--- Pool isolation and copy safety ---")
	var catalog = CatalogScript.new()
	var wild: Dictionary = catalog.getPool("overworld", "wild_west")
	var kipley: Dictionary = catalog.getPool("overworld", "kipley_wilds")
	_check(
		wild.has("wild_west_cache_raiders") and !kipley.has("wild_west_cache_raiders"),
		"wild_west content does not leak into Kipley"
	)
	_check(
		kipley.has("kipley_wilds_outlaw_camp") and !wild.has("kipley_wilds_outlaw_camp"),
		"Kipley content does not leak into wild_west"
	)
	wild["rattlesnake"].title = "Mutated"
	_check(
		catalog.getEvent("overworld", "wild_west", "rattlesnake").title == "Rattlesnake",
		"pool callers receive deep copies"
	)


func _max_depth(definition: Dictionary) -> int:
	var steps: Dictionary = definition.get("steps", {})
	var start := str(definition.get("start_step", ""))
	if !steps.has(start):
		return 0
	return _depth_from(steps, start, 0)


func _depth_from(steps: Dictionary, stepId: String, depth: int) -> int:
	var stepValue = steps.get(stepId, null)
	if !(stepValue is Dictionary):
		return depth
	var maximum := depth + 1
	for choice in (stepValue as Dictionary).get("choices", []):
		if choice is Dictionary and (choice as Dictionary).has("next_step"):
			maximum = maxi(maximum, _depth_from(steps, str(choice.next_step), depth + 1))
	return maximum


func _terminalEvent(choiceIds: Array, eventId := "terminal") -> Dictionary:
	var choices := []
	for index in choiceIds.size():
		choices.append(
			{
				"id": str(choiceIds[index]),
				"label": "Choice",
				"result_text": "Result",
				"outcome": {"kind": "none"}
			}
		)
	return {
		"id": eventId,
		"title": "Terminal",
		"weight": 1,
		"start_step": "start",
		"steps": {"start": {"text": "Body", "image_type": "item", "music": "", "choices": choices}},
	}


func _chainedEvent(count: int, eventId := "chain") -> Dictionary:
	var event := {"id": eventId, "title": "Chain", "weight": 1, "start_step": "step_1", "steps": {}}
	for index in range(1, count):
		event.steps["step_%d" % index] = {
			"text": "Body",
			"image_type": "item",
			"choices":
			[
				{"id": "continue", "label": "Continue", "next_step": "step_%d" % (index + 1)},
				{
					"id": "stop",
					"label": "Stop",
					"result_text": "Stopped",
					"outcome": {"kind": "none"}
				},
			],
		}
	event.steps["step_%d" % count] = {
		"text": "Body",
		"image_type": "item",
		"choices":
		[
			{
				"id": "finish",
				"label": "Finish",
				"result_text": "Finished",
				"outcome": {"kind": "none"}
			},
			{"id": "wait", "label": "Wait", "result_text": "Waited", "outcome": {"kind": "none"}},
		],
	}
	return event


func containsText(errors: Array[String], fragment: String) -> bool:
	for error in errors:
		if error.contains(fragment):
			return true
	return false


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
