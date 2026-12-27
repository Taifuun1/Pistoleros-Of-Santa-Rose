extends SceneTree

const SessionScript = preload("res://Location/Location Generation/GeneratedLocationSession.gd")
const PlannerScript = preload("res://Location/Location Generation/LocationEventPlanner.gd")
const CatalogScript = preload("res://Data/Events/EventCatalog.gd")
const ZoneCatalogScript = preload("res://Overworld/OverworldZoneCatalog.gd")

var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_testRules()
	_testArrivalActionPlanning()
	_testDeterministicSelection()
	_testCapabilityFiltering()
	_testZonesAndErrors()
	_testSeededSampling()
	_testProductionContent()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	quit(failures)


func _testRules() -> void:
	print("--- Event rule validation ---")
	var missing: Dictionary = PlannerScript.validateRules(null)
	_check(bool(missing.success) and int(missing.chance) == 0 and int(missing.shootoutChance) == 0 and int(missing.directShootoutChance) == 0, "missing rules are disabled")
	var empty: Dictionary = PlannerScript.validateRules({})
	_check(bool(empty.success) and int(empty.chance) == 0 and int(empty.shootoutChance) == 0 and int(empty.directShootoutChance) == 0, "empty rules are disabled")
	var valid: Dictionary = PlannerScript.validateRules({ "chance": 35, "shootoutChance": 25 })
	_check(bool(valid.success) and int(valid.chance) == 35 and int(valid.shootoutChance) == 25 and int(valid.directShootoutChance) == 0, "valid integer percentages pass and direct defaults to zero")
	var validDirect: Dictionary = PlannerScript.validateRules({ "chance": 35, "shootoutChance": 25, "directShootoutChance": 10 })
	_check(bool(validDirect.success) and int(validDirect.directShootoutChance) == 10, "directShootoutChance validates")
	for broken in [
		{ "chance": 35 },
		{ "shootoutChance": 25 },
		{ "chance": -1, "shootoutChance": 0 },
		{ "chance": 0, "shootoutChance": 101 },
		{ "chance": 35.0, "shootoutChance": 25 },
		{ "chance": "35", "shootoutChance": 25 },
		{ "chance": 0, "shootoutChance": 0, "extra": 1 },
		{ "chance": 0, "shootoutChance": 0, "directShootoutChance": -1 },
		{ "chance": 0, "shootoutChance": 0, "directShootoutChance": 101 },
		{ "chance": 0, "shootoutChance": 0, "directShootoutChance": 10.0 },
		{ "chance": 0, "shootoutChance": 0, "directShootoutChance": "10" },
		[],
	]:
		_check(!bool(PlannerScript.validateRules(broken).success), "invalid rules fail: %s" % [str(broken)])


func _testArrivalActionPlanning() -> void:
	print("\n--- Deterministic none, event and direct Shootout planning ---")
	var session = _session(20261223)
	var flavor := _event("flavor_test", [_choice("leave", { "kind": "none" })])
	var combat := _event("combat_test", [_choice("fight", { "kind": "encounter", "poolZone": "wild_west" })])
	var pool := { "flavor_test": flavor, "combat_test": combat }
	var zero: Dictionary = PlannerScript.plan(
		session, Vector2i(1, 0), { "chance": 0, "shootoutChance": 100, "directShootoutChance": 100 }, pool, "wild_west")
	_check(str(zero.get("arrival_action", "")) == "none" and str(zero.get("event_id", "x")).is_empty() and !bool(zero.get("allows_shootout", true)) and bool(zero.get("resolved", false)) and !zero.has("reason"), "zero chance produces a resolved none action")
	var entry: Dictionary = PlannerScript.plan(
		session, session.entryChunk, { "chance": 100, "shootoutChance": 100, "directShootoutChance": 100 }, pool, "wild_west")
	_check(str(entry.get("arrival_action", "")) == "none" and bool(entry.get("resolved", false)), "the entry chunk always plans none")
	var direct: Dictionary = PlannerScript.plan(
		session, Vector2i(1, 0), { "chance": 100, "shootoutChance": 0, "directShootoutChance": 100 }, pool, "wild_west")
	_check(direct == { "arrival_action": "shootout", "event_id": "", "allows_shootout": true, "resolved": false }, "direct chance 100 produces a pending direct Shootout at chance 100")
	var eventOnly: Dictionary = PlannerScript.plan(
		session, Vector2i(1, 0), { "chance": 100, "shootoutChance": 100, "directShootoutChance": 0 }, pool, "wild_west")
	_check(str(eventOnly.get("event_id", "")) in ["flavor_test", "combat_test"] and bool(eventOnly.get("allows_shootout", false)) and !bool(eventOnly.get("resolved", true)), "encounter-capable Event planning stays on the event action")
	var flavorOnly: Dictionary = PlannerScript.plan(
		session, Vector2i(1, 0), { "chance": 100, "shootoutChance": 0, "directShootoutChance": 0 }, pool, "wild_west")
	_check(str(flavorOnly.get("arrival_action", "")) == "event" and str(flavorOnly.get("event_id", "")) == "flavor_test" and !bool(flavorOnly.get("allows_shootout", true)), "flavor-only Event planning permits only non-encounter Events")
	var mixedRules := { "chance": 100, "shootoutChance": 0, "directShootoutChance": 50 }
	var actions := {}
	for x in 100:
		var chunk := Vector2i(x, 1)
		var plan: Dictionary = PlannerScript.plan(session, chunk, mixedRules, pool, "wild_west")
		_check(plan == PlannerScript.plan(session, chunk, mixedRules, pool, "wild_west"), "the action plan is stable for chunk %s" % str(chunk))
		actions[str(plan.get("arrival_action", ""))] = int(actions.get(str(plan.get("arrival_action", "")), 0)) + 1
	_check(int(actions.get("event", 0)) > 0 and int(actions.get("shootout", 0)) > 0, "seeded direct sampling produces both Event and direct Shootout actions (%s)" % str(actions))
	_check(!actions.has("none"), "action roll 100 never produces none")
	var missingCombat: Dictionary = PlannerScript.plan(
		session, Vector2i(1, 0), { "chance": 100, "shootoutChance": 100, "directShootoutChance": 0 }, { "flavor_test": flavor }, "wild_west")
	_check(str(missingCombat.get("reason", "")) == "missing_encounter_candidate", "an encounter-capable Event plan without encounter content is a content error")


func _testDeterministicSelection() -> void:
	print("\n--- Deterministic sorted candidate selection ---")
	var session = _session(424242)
	var flavor_a := _event("flavor_a", [_choice("a_leave", { "kind": "none" }), _choice("a_stay", { "kind": "none" })])
	var flavor_b := _event("flavor_b", [_choice("b_leave", { "kind": "none" }), _choice("b_stay", { "kind": "none" })])
	var first := {}
	first["flavor_b"] = flavor_b
	first["flavor_a"] = flavor_a
	var second := {}
	second["flavor_a"] = flavor_a
	second["flavor_b"] = flavor_b
	var rules := { "chance": 100, "shootoutChance": 0 }
	var chosen_id := ""
	for x in 40:
		var chunk := Vector2i(x, 0)
		var plan_a: Dictionary = PlannerScript.plan(session, chunk, rules, first, "wild_west")
		var plan_b: Dictionary = PlannerScript.plan(session, chunk, rules, second, "wild_west")
		_check(plan_a == plan_b, "dictionary insertion order does not change chunk %s" % str(chunk))
		if !str(plan_a.get("event_id", "")).is_empty():
			chosen_id = str(plan_a.event_id)
			break
	_check(chosen_id != "", "an offered chunk selects one stable candidate")
	var zero: Dictionary = PlannerScript.plan(session, Vector2i.ZERO, { "chance": 0, "shootoutChance": 0 }, first, "wild_west")
	_check(str(zero.get("event_id", "x")).is_empty() and !zero.has("reason") and !bool(zero.get("allows_shootout", true)), "zero chance produces an empty no-event plan")
	var entry: Dictionary = PlannerScript.plan(session, session.entryChunk, rules, first, "wild_west")
	_check(str(entry.get("event_id", "x")).is_empty() and !entry.has("reason") and !bool(entry.get("allows_shootout", true)), "the entry chunk never plans an event even at 100% chance")

func _testCapabilityFiltering() -> void:
	print("\n--- Encounter capability filtering ---")
	var session = _session(1337)
	var combat := _event("combat_test", [
		_choice("talk", { "kind": "none" }),
		_choice("fight", { "kind": "encounter", "poolZone": "wild_west" }),
	])
	var flavor := _event("flavor_test", [_choice("leave", { "kind": "none" }), _choice("wait", { "kind": "none" })])
	var chained := _event("chained_combat", [_choice("look", { "kind": "none" })])
	chained.steps.start = {
		"text": "First.", "choices": [
			{ "id": "run", "label": "Run", "result_text": "Ran", "outcome": { "kind": "none" } },
			{ "id": "closer", "label": "Closer", "next_step": "fight_step" },
		],
	}
	chained.steps["fight_step"] = {
		"text": "Second.", "choices": [
			{ "id": "draw", "label": "Draw", "result_text": "Drew", "outcome": { "kind": "encounter", "poolZone": "wild_west" } },
		],
	}
	_check(PlannerScript.containsEncounter(combat), "a terminal encounter choice is detected")
	_check(!PlannerScript.containsEncounter(flavor), "a flavor event has no encounter capability")
	_check(PlannerScript.containsEncounter(chained), "a nested terminal encounter choice is detected")
	var sequenced := _event("sequenced_combat", [
		_choice("talk", { "kind": "none" }),
		_choice("ambush", {
			"kind": "sequence",
			"outcomes": [
				{ "kind": "injury", "amount": 1 },
				{ "kind": "encounter", "poolZone": "wild_west" },
			],
		}),
	])
	_check(PlannerScript.containsEncounter(sequenced), "an encounter inside a sequence is detected")
	var random_encounter := _event("random_combat", [
		_choice("talk", { "kind": "none" }),
		_choice("gamble", {
			"kind": "random",
			"outcomes": [
				{ "id": "fight", "weight": 1, "outcome": { "kind": "encounter", "poolZone": "wild_west" } },
				{ "id": "quiet", "weight": 1, "outcome": { "kind": "none" } },
			],
		}),
	])
	_check(PlannerScript.containsEncounter(random_encounter), "an encounter inside a random branch is detected")

	var denied_pool := { "combat_test": combat, "flavor_test": flavor }
	var denied_rules := { "chance": 100, "shootoutChance": 0 }
	for x in 20:
		var denied: Dictionary = PlannerScript.plan(session, Vector2i(x, 1), denied_rules, denied_pool, "wild_west")
		_check(str(denied.get("event_id", "")) == "flavor_test" and !bool(denied.get("allows_shootout", true)), "a non-shootout chunk never selects an encounter-bearing event")
	var only_combat: Dictionary = PlannerScript.plan(session, Vector2i(1, 0), denied_rules, { "combat_test": combat }, "wild_west")
	_check(str(only_combat.get("reason", "")) == "empty_pool", "a non-shootout pool with only combat is a content error")

	var eligible_rules := { "chance": 100, "shootoutChance": 100 }
	var saw_flavor := false
	var saw_combat := false
	for value in [{ "combat_test": combat, "flavor_test": flavor }, { "chained_combat": chained, "flavor_test": flavor }]:
		var pool: Dictionary = value
		for x in 80:
			var eligible: Dictionary = PlannerScript.plan(session, Vector2i(x, 2), eligible_rules, pool, "wild_west")
			_check(bool(eligible.get("allows_shootout", false)), "shootout-eligible chunk permits encounter-bearing events")
			if str(eligible.get("event_id", "")) == "flavor_test":
				saw_flavor = true
			elif !str(eligible.get("event_id", "")).is_empty():
				saw_combat = true
	_check(saw_flavor and saw_combat, "a shootout-eligible chunk may still select a noncombat event")
	var no_encounter: Dictionary = PlannerScript.plan(session, Vector2i(1, 0), eligible_rules, { "flavor_test": flavor }, "wild_west")
	_check(str(no_encounter.get("reason", "")) == "missing_encounter_candidate", "an eligible chunk without any encounter event is a content error")


func _testZonesAndErrors() -> void:
	print("\n--- Zone resolution guard and validation errors ---")
	var session = _session(7)
	var flavor := _event("flavor_test", [_choice("leave", { "kind": "none" }), _choice("wait", { "kind": "none" })])
	var rules := { "chance": 100, "shootoutChance": 0 }
	var pool := { "flavor_test": flavor }
	var missing_zone: Dictionary = PlannerScript.plan(session, Vector2i.ZERO, rules, pool, "")
	_check(str(missing_zone.get("reason", "")) == "zone_unavailable", "a direct run without an anchor is refused instead of defaulting")
	var unknown_zone: Dictionary = PlannerScript.plan(session, Vector2i.ZERO, rules, pool, "nowhere")
	_check(str(unknown_zone.get("reason", "")) == "zone_unavailable", "an unknown Zone is refused")
	var invalid_chunk: Dictionary = PlannerScript.plan(session, Vector2i(99, 99), rules, pool, "wild_west")
	_check(str(invalid_chunk.get("reason", "")) == "invalid_chunk", "a chunk outside the layout is refused")
	var invalid_rules: Dictionary = PlannerScript.plan(session, Vector2i.ZERO, { "chance": 150, "shootoutChance": 0 }, pool, "wild_west")
	_check(str(invalid_rules.get("reason", "")) == "invalid_rules", "invalid rules are refused before rolling")
	var zone_catalog = ZoneCatalogScript.new()
	_check(zone_catalog.zoneForChunk(Vector2i(8, 12)) == "wild_west", "the saved Overworld anchor maps through the canonical Zone catalog")
	var empty_pool: Dictionary = PlannerScript.plan(session, Vector2i(1, 0), rules, {}, "wild_west")
	_check(str(empty_pool.get("reason", "")) == "empty_pool", "an offered chunk with an empty pool is a content error")


func _testSeededSampling() -> void:
	print("\n--- Seeded chance sampling stays near configured knobs ---")
	var session = _session(20261222)
	var combat := {
		"id": "sample_combat", "title": "Sample Combat", "weight": 1, "start_step": "start",
		"steps": { "start": {
			"text": "A test fight.", "image_type": "encounter", "music": "",
			"choices": [
				{ "id": "fight", "label": "Fight", "result_text": "Fought.", "outcome": { "kind": "encounter", "poolZone": "wild_west" } },
				{ "id": "flee", "label": "Flee", "result_text": "Fled.", "outcome": { "kind": "none" } },
			],
		} },
	}
	var flavor := {
		"id": "sample_flavor", "title": "Sample Flavor", "weight": 1, "start_step": "start",
		"steps": { "start": {
			"text": "A quiet test.", "image_type": "nature", "music": "",
			"choices": [
				{ "id": "rest", "label": "Rest", "result_text": "Rested.", "outcome": { "kind": "none" } },
				{ "id": "leave", "label": "Leave", "result_text": "Left.", "outcome": { "kind": "none" } },
			],
		} },
	}
	var pool := { "sample_combat": combat, "sample_flavor": flavor }
	var rules := { "chance": 50, "shootoutChance": 50 }
	var total := 0
	var offered := 0
	var eligible := 0
	for x in 100:
		for y in 3:
			var chunk := Vector2i(x, y)
			var plan: Dictionary = PlannerScript.plan(session, chunk, rules, pool, "wild_west")
			_check(!plan.has("reason"), "seeded sampling plan succeeds for chunk %d,%d" % [x, y])
			if chunk == session.entryChunk:
				_check(str(plan.get("event_id", "x")).is_empty() and !bool(plan.get("allows_shootout", true)), "seeded sampling leaves the entry chunk event-free")
				continue
			total += 1
			if str(plan.get("event_id", "")) == "":
				continue
			offered += 1
			if bool(plan.get("allows_shootout", false)):
				eligible += 1
	var offered_rate := float(offered) / float(total)
	var eligible_rate := float(eligible) / float(maxi(offered, 1))
	_check(offered > 0 and offered < total, "seeded sampling produces both no-event and offered chunks (%d/%d)" % [offered, total])
	_check(abs(offered_rate - 0.5) < 0.12, "seeded offer rate stays near the configured chance (%.3f)" % offered_rate)
	_check(eligible > 0 and eligible < offered, "seeded shootout sampling produces both eligible and non-eligible offers (%d/%d)" % [eligible, offered])
	_check(abs(eligible_rate - 0.5) < 0.15, "seeded shootout rate stays near the configured chance (%.3f)" % eligible_rate)


func _testProductionContent() -> void:
	print("\n--- Production definition and Location catalog ---")
	for definitionId in ["ClearwaterGrove", "DonnafolkCave", "WestFieldMines", "ClearwaterGroveExpedition"]:
		var definition = load("res://Data/Location Generation/%s.gd" % definitionId).new()
		var variables: Dictionary = definition.generationVariables
		_check(variables.has("events"), "%s authors event knobs" % definitionId)
		_check(bool(PlannerScript.validateRules(variables.get("events", null)).success), "%s event knobs validate" % definitionId)
		if definition is Node:
			definition.free()
	var catalog = CatalogScript.new()
	var zone_catalog = ZoneCatalogScript.new()
	var errors: Array[String] = catalog.validateAll(zone_catalog)
	_check(errors.is_empty(), "the production Location catalog validates: %s" % [str(errors)])
	for zoneId in zone_catalog.zoneIds():
		var pool: Dictionary = catalog.getPool("location", zoneId)
		_check(pool.has("quiet_spring") and pool.has("abandoned_claim") and pool.has("prospectors_cache") and pool.has("sinkhole_trail"), "Location generic pool reaches '%s'" % zoneId)
		_check(pool.has("herb_gatherer_cache") and pool.has("fragrant_bloom") and pool.has("briar_tangle"), "Location generic pool includes the herbalist events in '%s'" % zoneId)
		var encounter_ids := []
		var has_resource_gain := false
		var has_resource_loss := false
		var has_flavor := false
		for eventId in pool:
			var definition: Dictionary = pool[eventId]
			_check(definition.get("id", "") == str(eventId) and definition.has("steps") and !definition.has("choices"), "Location event '%s' uses canonical explicit steps" % str(eventId))
			if PlannerScript.containsEncounter(definition):
				encounter_ids.append(str(eventId))
			for stepIdValue in definition.get("steps", {}):
				for choice in (definition.steps[stepIdValue] as Dictionary).get("choices", []):
					if !(choice is Dictionary) or !(choice as Dictionary).has("outcome"):
						continue
					var outcome: Dictionary = choice.outcome
					var kind := str(outcome.get("kind", ""))
					if kind == "loot":
						has_resource_gain = true
					elif kind == "resource_loss":
						has_resource_loss = true
					elif kind == "none" or kind == "text":
						has_flavor = true
		_check(!encounter_ids.is_empty(), "Location pool '%s' includes an encounter-bearing event" % zoneId)
		_check(has_resource_gain and has_resource_loss and has_flavor, "Location pool '%s' covers resource gain/loss and flavor outcomes" % zoneId)
		var independent_zone_event := false
		for candidate in encounter_ids:
			if !["quiet_spring", "abandoned_claim", "bent_signpost", "old_survey_stones", "prospectors_cache", "sinkhole_trail"].has(str(candidate)):
				independent_zone_event = true
				break
		_check(independent_zone_event, "Location pool '%s' has an independent Zone-specific event" % zoneId)


func _event(eventId: String, choices: Array, weight := 1) -> Dictionary:
	return {
		"id": eventId,
		"title": eventId,
		"weight": weight,
		"start_step": "start",
		"steps": {
			"start": {
				"text": "Test event.",
				"image_type": "",
				"music": "",
				"choices": choices,
			},
		},
	}


func _choice(choiceId: String, outcome: Dictionary) -> Dictionary:
	return {
		"id": choiceId,
		"label": choiceId,
		"result_text": choiceId,
		"outcome": outcome,
	}


func _session(seedValue: int):
	var session = SessionScript.create("Event Test", "DonnafolkCave", "Donnafolk Cave", Vector2i(32, 64))
	session.instanceId = "static:event_test"
	session.sessionSeed = seedValue
	var layout := []
	for x in 100:
		layout.append(Vector2i(x, 0))
		layout.append(Vector2i(x, 1))
		layout.append(Vector2i(x, 2))
	session.setLayout(layout)
	return session


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)

