extends SceneTree

## Headless Phase 0 Supply schema, balance and pure-rules validation.
## Run with: godot --headless --script res://Tests/TestSupplyRules.gd

const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const SupplyBalanceScript = preload("res://Data/Supplies/SupplyBalance.gd")
const SupplyRulesScript = preload("res://Globals/SupplyRules.gd")
const ResourceConversionScript = preload("res://Globals/ResourceConversion.gd")
const PartyScript = preload("res://Globals/Party.gd")

const EXPECTED_SUPPLY_TABLE := {
	"apple": ["chuck", "prog", "cheap", 3, 8, [1, 3]],
	"bread": ["chuck", "prog", "cheap", 3, 8, [1, 3]],
	"beans": ["chuck", "prog", "cheap", 3, 8, [1, 3]],
	"cabbage": ["chuck", "prog", "cheap", 3, 8, [1, 3]],
	"carrot": ["chuck", "prog", "cheap", 6, 6, [1, 2]],
	"corn": ["chuck", "prog", "cheap", 6, 6, [1, 2]],
	"ham": ["chuck", "prog", "medium", 8, 4, [1, 2]],
	"peach": ["chuck", "prog", "medium", 8, 4, [1, 2]],
	"spam": ["chuck", "prog", "medium", 8, 4, [1, 2]],
	"tomato": ["chuck", "prog", "medium", 8, 4, [1, 2]],
	"barley": ["chuck", "prog", "medium", 8, 3, [1, 1]],
	"salt": ["chuck", "prog", "medium", 8, 3, [1, 1]],
	"camp": ["camp", "none", "expensive", 20, 1, []],
	"apple_jack": ["drink", "fettle", "expensive", 15, 1, []],
	"cider": ["drink", "fettle", "cheap", 5, 4, [1, 1]],
	"gin": ["drink", "fettle", "expensive", 15, 1, []],
	"sarsaparilla": ["drink", "fettle", "medium", 12, 2, [1, 1]],
	"whiskey": ["drink", "fettle", "cheap", 5, 4, [1, 1]],
	"church_goers": ["cigarette", "fettle", "medium", 8, 5, [1, 2]],
	"gold_rush": ["cigarette", "fettle", "medium", 8, 5, [1, 2]],
	"good_samaritan": ["cigarette", "fettle", "medium", 8, 5, [1, 2]],
	"virginio": ["cigarette", "fettle", "medium", 8, 5, [1, 2]],
	"wild_west": ["cigarette", "fettle", "medium", 8, 5, [1, 2]],
	"bare_ankle": ["girlie", "fettle", "medium", 12, 1, [1, 1]],
	"curvy_cowgirl": ["girlie", "fettle", "medium", 12, 1, [1, 1]],
	"rough_rider": ["girlie", "fettle", "medium", 12, 1, [1, 1]],
	"saloon_madam": ["girlie", "fettle", "expensive", 25, 1, []],
	"wagon_parts": ["parts", "kilter", "medium", 5, 4, [1, 2]],
	"wagon_tools": ["tools", "none", "medium", 10, 2, []],
}

const EXPECTED_MEAL_EFFECTS := {
	"apple": ["mxHp", 1],
	"bread": ["sixShootin", 1],
	"beans": ["taffyin", 1],
	"cabbage": ["highTailin", 1],
	"carrot": ["resistances.bleed", 10],
	"corn": ["resistances.poison", 10],
	"ham": ["mxHp", 2],
	"peach": ["sixShootin", 2],
	"spam": ["highTailin", 2],
	"tomato": ["taffyin", 2],
	"barley": ["sand", 1],
	"salt": ["style", 1],
}

var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var catalog = ItemCatalogScript.new()
	_testProductionDefinitions(catalog)
	_testBalanceAndResolvedDecisions()
	_testProjectTotals(catalog)
	_testAutomaticConsumption(catalog)
	_testMealPreview()
	_testWagonRepairDuration()
	_testLegacyAndTrailReturnBoundaries(catalog)
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	quit(failures)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)


func _testProductionDefinitions(catalog) -> void:
	print("--- Supply production definitions ---")
	_check(catalog.validate().is_empty(), "item catalog validates with supply definitions: %s" % [catalog.validate()])
	var supplyCount := 0
	for definitionIdValue in catalog.definitions:
		var definitionKey := str(definitionIdValue)
		var definition: Dictionary = catalog.definitions[definitionIdValue]
		if str(definition.get("itemType", "")) != "supply":
			continue
		supplyCount += 1
		_check(EXPECTED_SUPPLY_TABLE.has(definitionKey), "unexpected supply definition '%s'" % definitionKey)
		if !EXPECTED_SUPPLY_TABLE.has(definitionKey):
			continue
		var expected: Array = EXPECTED_SUPPLY_TABLE[definitionKey]
		_check(str(definition.get("supplyKind", "")) == str(expected[0]), "%s kind matches table" % definitionKey)
		_check(str(definition.get("supplyTrack", "")) == str(expected[1]), "%s track matches table" % definitionKey)
		_check(str(definition.get("priceTier", "")) == str(expected[2]), "%s tier matches table" % definitionKey)
		_check(int(definition.get("unitPrice", 0)) == int(expected[3]), "%s unitPrice matches table" % definitionKey)
		_check(int(definition.get("stackLimit", 0)) == int(expected[4]), "%s stackLimit matches table" % definitionKey)
		_check(definition.get("autoUseUnits", null) == expected[5], "%s autoUseUnits matches table" % definitionKey)
		_check(str(definition.get("name", "")) != "", "%s has a display name" % definitionKey)
		_check(str(definition.get("category", "")) == "supplies", "%s uses the supplies category" % definitionKey)
		_check(str(definition.get("description", "")) != "", "%s has a description" % definitionKey)
		_check(definition.get("droppable", null) == true, "%s is droppable" % definitionKey)
		var sprite := str(definition.get("sprite", ""))
		_check(sprite.begins_with("res://Assets/") and ResourceLoader.exists(sprite), "%s resolves its production sprite '%s'" % [definitionKey, sprite])
		_check(not definition.has("combatId"), "%s does not reuse the consumable combatId schema" % definitionKey)
		_check(catalog.supplyDefinitionErrors(definitionKey, definition).is_empty(), "%s passes supply schema lint" % definitionKey)
	_check(supplyCount == EXPECTED_SUPPLY_TABLE.size(), "all %d resolved supply definitions are authored, got %d" % [EXPECTED_SUPPLY_TABLE.size(), supplyCount])
	for expectedIdValue in EXPECTED_SUPPLY_TABLE:
		var expectedId := str(expectedIdValue)
		_check(!catalog.getDefinition(expectedId).is_empty(), "supply definition '%s' exists" % expectedId)

	for definitionId in EXPECTED_MEAL_EFFECTS:
		var expectedEffect: Array = EXPECTED_MEAL_EFFECTS[definitionId]
		var definition: Dictionary = catalog.getDefinition(str(definitionId))
		var activation: Dictionary = definition.get("activation", {})
		_check(str(activation.get("kind", "")) == "meal_ingredient", "%s is a meal ingredient" % definitionId)
		_check(str(activation.get("stat", "")) == str(expectedEffect[0]), "%s meal stat matches table" % definitionId)
		_check(int(activation.get("amount", 0)) == int(expectedEffect[1]), "%s meal amount matches table" % definitionId)

	var expectedDrinkEffects := {
		"apple_jack": { "sand": 4 },
		"cider": { "style": 2 },
		"gin": { "style": 4 },
		"sarsaparilla": { "style": 3, "sand": 3 },
		"whiskey": { "sand": 2 },
	}
	for definitionId in expectedDrinkEffects:
		var activation: Dictionary = catalog.getDefinition(str(definitionId)).get("activation", {})
		_check(activation.get("kind", "") == "leisure" and activation.get("targetScope", "") == "member" and int(activation.get("shootouts", 0)) == 1, "%s is a one-Shootout member leisure" % definitionId)
		_check(_effectsMap(activation.get("effects", [])) == expectedDrinkEffects[definitionId], "%s drink effects match resolved values" % definitionId)

	var expectedGirlieEffects := {
		"bare_ankle": { "damage.lead.rifle": 2 },
		"curvy_cowgirl": { "damage.lead.revolver": 2 },
		"rough_rider": { "damage.lead.shotgun": 2 },
		"saloon_madam": { "damage.lead.revolver": 4, "damage.lead.rifle": 4, "damage.lead.shotgun": 4 },
	}
	for definitionId in expectedGirlieEffects:
		var activation: Dictionary = catalog.getDefinition(str(definitionId)).get("activation", {})
		_check(activation.get("kind", "") == "leisure" and activation.get("targetScope", "") == "party" and int(activation.get("shootouts", 0)) == 1, "%s is a one-Shootout party leisure" % definitionId)
		_check(_effectsMap(activation.get("effects", [])) == expectedGirlieEffects[definitionId], "%s girlie effects match resolved values" % definitionId)

	var cigarettes := {
		"church_goers": { "kind": "quality_floor", "floor": 1, "numericOnly": true },
		"gold_rush": { "kind": "parity_shift", "parity": "even", "amount": 2, "numericOnly": true },
		"good_samaritan": { "kind": "parity_shift", "parity": "odd", "amount": 2, "numericOnly": true },
		"virginio": {
			"kind": "indexed_shift",
			"shifts": [{ "index": 1, "amount": 3 }, { "index": 2, "amount": -3 }],
			"numericOnly": true,
		},
		"wild_west": {
			"kind": "numeric_roll", "min": 0, "max": 3,
			"independent": true, "persist": true, "numericOnly": true,
		},
	}
	for definitionId in cigarettes:
		var activation: Dictionary = catalog.getDefinition(str(definitionId)).get("activation", {})
		_check(activation.get("kind", "") == "leisure" and activation.get("targetScope", "") == "member" and int(activation.get("shootouts", 0)) == 1, "%s is a one-Shootout member leisure" % definitionId)
		_check(activation.get("effects", null) == [], "%s carries no stat effects" % definitionId)
		_check(activation.get("cylinder", null) == cigarettes[definitionId], "%s cylinder effect matches resolved decision" % definitionId)
		_check((activation.get("cylinder", {}) as Dictionary).get("numericOnly", null) == true, "%s only touches numeric Chambers, never special Chambers" % definitionId)
	var wildWest: Dictionary = catalog.getDefinition("wild_west").get("activation", {}).get("cylinder", {})
	_check(wildWest.get("min", -1) == 0 and wildWest.get("max", -1) == 3, "Wild West rolls 0-3 inclusive")
	_check(wildWest.get("independent", false) == true and wildWest.get("persist", false) == true, "Wild West rolls independently once and persists")

	var campActivation: Dictionary = catalog.getDefinition("camp").get("activation", {})
	_check(campActivation == { "kind": "camp", "targetScope": "party" }, "Camp activation is party-scoped camp")
	_check(str(catalog.getDefinition("camp").get("sprite", "")) == SupplyBalanceScript.CAMP_SPRITE, "Camp uses the resolved Meal1 sprite")
	_check(str(catalog.getDefinition("wagon_tools").get("sprite", "")) == SupplyBalanceScript.TOOLS_SPRITE, "Tools use the documented WagonParts sprite fallback")
	for trackKey in ["prog", "fettle", "kilter"]:
		var iconPath := str(SupplyBalanceScript.HUD_ICON_PATHS.get(trackKey, ""))
		_check(iconPath.begins_with("res://Assets/Icons/") and ResourceLoader.exists(iconPath), "%s HUD icon exists at %s" % [trackKey, iconPath])
	var partsActivation: Dictionary = catalog.getDefinition("wagon_parts").get("activation", {})
	_check(partsActivation == { "kind": "automatic_only" }, "Parts are automatic-use only")
	var toolsActivation: Dictionary = catalog.getDefinition("wagon_tools").get("activation", {})
	_check(toolsActivation == { "kind": "repair_wagon", "targetScope": "party", "repairLevels": 1 }, "Tools repair one wagon level")


func _effectsMap(effects: Array) -> Dictionary:
	var result := {}
	for effectValue in effects:
		if effectValue is Dictionary:
			result[str(effectValue.get("stat", ""))] = int(effectValue.get("amount", 0))
	return result


func _testBalanceAndResolvedDecisions() -> void:
	print("\n--- Supply balance knobs, caps and wagon tiers ---")
	_check(SupplyBalanceScript.PROG_TILES_PER_TRIGGER == 20, "Prog cadence is 20 actual tiles")
	_check(is_equal_approx(SupplyBalanceScript.PROG_ROLL_CHANCE, 0.5) and is_equal_approx(SupplyBalanceScript.FETTLE_ROLL_CHANCE, 0.5) and is_equal_approx(SupplyBalanceScript.KILTER_ROLL_CHANCE, 0.5), "all three tracks roll at 50%")
	_check(SupplyBalanceScript.EMPTY_PROG_MXHP_PENALTY == 2, "empty-Prog penalty is 2 effective MxHP")
	_check(SupplyBalanceScript.EMPTY_KILTER_DAMAGE == 1, "empty-Kilter penalty is +1 damage level")
	_check(SupplyBalanceScript.MEAL_TILE_DURATION == 100 and SupplyBalanceScript.MEAL_SHOOTOUT_DURATION == 4, "meal duration is 100 tiles or 4 Shootouts")
	_check(SupplyBalanceScript.LEISURE_SHOOTOUT_DURATION == 1, "leisure duration is 1 Shootout")
	_check(SupplyBalanceScript.TOOL_REPAIR_AMOUNT == 1, "one Tool repairs one level")
	_check(SupplyBalanceScript.CAMP_STACK_LIMIT == 1 and SupplyBalanceScript.CAMP_STOCK_PER_STORE_PER_TRAIL == 2, "Camp stacks to 1 and stocks 2 per store/Trail")
	_check(is_equal_approx(SupplyBalanceScript.CONSUMPTION_FEEDBACK_SECONDS, 1.0), "consumption feedback lasts 1 second")
	_check(is_equal_approx(SupplyBalanceScript.WAGON_SPEED_FLOOR, 0.85), "wagon speed floor is 85%")

	var caps1: Dictionary = SupplyBalanceScript.mealCapsForLevel(1)
	var caps2: Dictionary = SupplyBalanceScript.mealCapsForLevel(2)
	var caps3: Dictionary = SupplyBalanceScript.mealCapsForLevel(3)
	var caps4: Dictionary = SupplyBalanceScript.mealCapsForLevel(4)
	_check(caps1 == { "mxHp": 4, "sixShootin": 2, "highTailin": 2, "taffyin": 2, "style": 3, "sand": 3, "resistances.bleed": 10, "resistances.poison": 10 }, "level 1 meal caps match table")
	_check(caps2 == { "mxHp": 8, "sixShootin": 4, "highTailin": 4, "taffyin": 4, "style": 6, "sand": 6, "resistances.bleed": 22, "resistances.poison": 22 }, "level 2 meal caps match table")
	_check(caps3 == { "mxHp": 12, "sixShootin": 6, "highTailin": 6, "taffyin": 6, "style": 9, "sand": 9, "resistances.bleed": 34, "resistances.poison": 34 }, "level 3 meal caps match table")
	_check(caps4 == { "mxHp": 16, "sixShootin": 8, "highTailin": 8, "taffyin": 8, "style": 12, "sand": 12, "resistances.bleed": 46, "resistances.poison": 46 }, "each later level adds +4/+2/+2/+2/+3/+3/+12/+12")
	_check(SupplyBalanceScript.mealCapsForLevel(0) == caps1, "party levels below 1 clamp to level 1 caps")
	_check(SupplyBalanceScript.tierAllowsAutomaticUse("cheap") and SupplyBalanceScript.tierAllowsAutomaticUse("medium"), "Cheap and Medium may auto-use")
	_check(!SupplyBalanceScript.tierAllowsAutomaticUse("expensive"), "Expensive never auto-uses")

	var expectedWagon := [
		[0, "Undamaged", 0, 0, 0, 1.0, 1.0],
		[1, "Road-worn", -2, -5, -3, 0.95, 0.95],
		[2, "Rattling", -4, -15, -6, 0.85, 0.85],
		[3, "Busted", -6, -25, -9, 0.75, 0.85],
	]
	for row in expectedWagon:
		var effects: Dictionary = SupplyRulesScript.wagonEffects(int(row[0]))
		_check(str(effects.get("state", "")) == str(row[1]), "wagon level %d state %s" % [int(row[0]), str(row[1])])
		_check(int(effects.get("baseStatModifier", 99)) == int(row[2]), "wagon level %d base modifier %d is exclusive" % [int(row[0]), int(row[2])])
		_check(int(effects.get("speedPercent", 99)) == int(row[3]), "wagon level %d speed modifier %d" % [int(row[0]), int(row[3])])
		_check(int(effects.get("styleSandModifier", 99)) == int(row[4]), "wagon level %d Style/Sand modifier %d" % [int(row[0]), int(row[4])])
		_check(is_equal_approx(float(effects.get("rawSpeedMultiplier", -1.0)), float(row[5])), "wagon level %d raw speed multiplier" % int(row[0]))
		_check(is_equal_approx(float(effects.get("effectiveSpeedMultiplier", -1.0)), float(row[6])), "wagon level %d applies the 85%% speed floor" % int(row[0]))
		var statEffects: Dictionary = effects.get("statEffects", {})
		_check(statEffects == {
			"mxHp": int(row[2]), "sixShootin": int(row[2]), "highTailin": int(row[2]), "taffyin": int(row[2]),
			"style": int(row[4]), "sand": int(row[4]),
		}, "wagon level %d base-stat scope is MxHP/Six/High/Taffyin plus Style/Sand only" % int(row[0]))


func _testProjectTotals(catalog) -> void:
	print("\n--- Pure Supply totals projection ---")
	var inventory := [
		{ "instanceId": "a1", "itemType": "supply", "definitionId": "apple", "quantity": 2 },
		{ "instanceId": "a2", "itemType": "supply", "definitionId": "apple", "quantity": 1 },
		{ "instanceId": "b1", "itemType": "supply", "definitionId": "bread", "quantity": 2 },
		{ "instanceId": "w1", "itemType": "supply", "definitionId": "whiskey", "quantity": 4 },
		{ "instanceId": "p1", "itemType": "supply", "definitionId": "wagon_parts", "quantity": 2 },
		{ "instanceId": "t1", "itemType": "supply", "definitionId": "wagon_tools", "quantity": 1 },
		{ "instanceId": "c1", "itemType": "supply", "definitionId": "camp", "quantity": 1 },
		{ "instanceId": "e1", "itemType": "supply", "definitionId": "apple_jack", "quantity": 2 },
		{ "instanceId": "e2", "itemType": "supply", "definitionId": "saloon_madam", "quantity": 1 },
		{ "instanceId": "l1", "itemType": "consumable", "definitionId": "paregoric", "quantity": 1 },
		{ "instanceId": "r1", "itemType": "resources", "definitionId": "gold_nugget", "quantity": 3 },
	]
	var totals: Dictionary = SupplyRulesScript.projectTotals(inventory, catalog.definitions, 2, [{ "remainingTiles": 35 }])
	_check(bool(totals.get("ok", false)), "projectTotals succeeds")
	_check(int(totals.get("prog", -1)) == 5, "Prog sums carried Cheap/Medium Chuck units across split stacks, got %d" % int(totals.get("prog", -1)))
	_check(int(totals.get("fettle", -1)) == 4, "Fettle sums only Cheap/Medium drinks/cigarettes/girlies, got %d" % int(totals.get("fettle", -1)))
	_check(int(totals.get("kilter", -1)) == 2, "Kilter sums Parts only, got %d" % int(totals.get("kilter", -1)))
	_check(int(totals.get("campsRemaining", -1)) == 1, "Camp quantity is derived separately")
	_check(int(totals.get("wagonDamageLevel", -1)) == 2, "projectTotals forwards the current wagon level")
	_check(totals.get("activeDurations", []) == [{ "remainingTiles": 35 }], "projectTotals forwards active duration summaries")

	var expensiveOnly := [
		{ "instanceId": "x1", "itemType": "supply", "definitionId": "apple_jack", "quantity": 2 },
		{ "instanceId": "x2", "itemType": "supply", "definitionId": "gin", "quantity": 1 },
		{ "instanceId": "x3", "itemType": "supply", "definitionId": "saloon_madam", "quantity": 1 },
		{ "instanceId": "x4", "itemType": "supply", "definitionId": "camp", "quantity": 1 },
	]
	var emptyTotals: Dictionary = SupplyRulesScript.projectTotals(expensiveOnly, catalog.definitions)
	_check(int(emptyTotals.get("prog", -1)) == 0 and int(emptyTotals.get("fettle", -1)) == 0 and int(emptyTotals.get("kilter", -1)) == 0, "Expensive items and Camp never contribute to Prog/Fettle/Kilter totals")
	_check(int(emptyTotals.get("campsRemaining", -1)) == 1, "Camp still counts toward camps remaining")


func _testAutomaticConsumption(catalog) -> void:
	print("\n--- Pure automatic consumption planning ---")
	var emptyPlan: Dictionary = SupplyRulesScript.planAutomaticConsumption("unknown", "trigger", [], catalog.definitions)
	_check(!bool(emptyPlan.get("ok", true)) and str(emptyPlan.get("reason", "")) == "invalid_track", "unknown track is refused")
	var emptyTriggerPlan: Dictionary = SupplyRulesScript.planAutomaticConsumption("prog", "", [], catalog.definitions)
	_check(!bool(emptyTriggerPlan.get("ok", true)) and str(emptyTriggerPlan.get("reason", "")) == "invalid_trigger", "empty trigger id is refused")

	var progPenalty := _findPlan("prog", [], catalog, true, func(plan: Dictionary) -> bool:
		return str(plan.get("penalty", "")) == SupplyBalanceScript.PENALTY_PROG_STARVATION)
	_check(!progPenalty.is_empty(), "a successful empty-Prog trigger returns the starvation penalty")
	if !progPenalty.is_empty():
		var plan: Dictionary = progPenalty.result
		_check(plan.consumed == [] and plan.stacks == [] and plan.feedback == [], "empty-Prog trigger consumes nothing")
	_check(_findPlan("prog", [], catalog, false) != {}, "the 50% Prog roll can also fail without penalty")
	var failedFound := _findPlan("prog", [], catalog, false)
	if !failedFound.is_empty():
		var failedPlan: Dictionary = failedFound.result
		_check(failedPlan.penalty == "" and failedPlan.consumed == [] and bool(failedPlan.ok), "a failed roll performs no penalty or consumption")

	var kilterPenalty := _findPlan("kilter", [], catalog, true, func(plan: Dictionary) -> bool:
		return str(plan.get("penalty", "")) == SupplyBalanceScript.PENALTY_KILTER_DAMAGE)
	_check(!kilterPenalty.is_empty(), "a successful empty-Kilter trigger returns the damage penalty")
	var fettleEmpty := _findPlan("fettle", [], catalog, true)
	_check(!fettleEmpty.is_empty() and str(fettleEmpty.result.get("penalty", "x")) == "", "empty Fettle has no starvation penalty")

	var toolsOnly := [{ "instanceId": "t1", "itemType": "supply", "definitionId": "wagon_tools", "quantity": 1 }]
	var kilterTools := _findPlan("kilter", toolsOnly, catalog, true, func(plan: Dictionary) -> bool:
		return str(plan.get("penalty", "")) == SupplyBalanceScript.PENALTY_KILTER_DAMAGE)
	_check(!kilterTools.is_empty() and kilterTools.result.consumed == [], "Tools never count as Kilter stock or auto-consume")
	var expensiveFettle := [
		{ "instanceId": "aj", "itemType": "supply", "definitionId": "apple_jack", "quantity": 2 },
		{ "instanceId": "gin", "itemType": "supply", "definitionId": "gin", "quantity": 1 },
	]
	var fettleExpensive := _findPlan("fettle", expensiveFettle, catalog, true)
	_check(!fettleExpensive.is_empty() and fettleExpensive.result.consumed == [], "Expensive items never auto-consume on Fettle triggers")

	var cheapInventory := [
		{ "instanceId": "cider1", "itemType": "supply", "definitionId": "cider", "quantity": 2 },
		{ "instanceId": "whiskey1", "itemType": "supply", "definitionId": "whiskey", "quantity": 2 },
		{ "instanceId": "sars1", "itemType": "supply", "definitionId": "sarsaparilla", "quantity": 1 },
	]
	var cheapHit := _findPlan("fettle", cheapInventory, catalog, true)
	_check(!cheapHit.is_empty(), "a successful Fettle trigger resolves")
	if !cheapHit.is_empty():
		var result: Dictionary = cheapHit.result
		_check(result.consumed == [{ "definitionId": "cider", "quantity": 1, "unitPrice": 5 }], "cheapest price then definitionId consumes Cider first, got %s" % [result.consumed])
		_check(str(result.penalty) == "" and result.feedback == result.consumed, "successful consumption reports matching feedback and no penalty")
		_check(result.stacks == [{ "instanceId": "cider1", "definitionId": "cider", "quantity": 1 }], "stack plan targets the exact carried stack")
		var repeated: Dictionary = SupplyRulesScript.planAutomaticConsumption("fettle", str(cheapHit.triggerId), cheapInventory, catalog.definitions)
		_check(repeated == result, "the same trigger id deterministically replans the same consumption")

	var noCider := [
		{ "instanceId": "whiskey1", "itemType": "supply", "definitionId": "whiskey", "quantity": 1 },
		{ "instanceId": "sars1", "itemType": "supply", "definitionId": "sarsaparilla", "quantity": 1 },
	]
	var whiskeyHit := _findPlan("fettle", noCider, catalog, true)
	_check(!whiskeyHit.is_empty() and whiskeyHit.result.consumed == [{ "definitionId": "whiskey", "quantity": 1, "unitPrice": 5 }], "cheapest-first picks Whiskey over Sarsaparilla")

	var splitApple := [
		{ "instanceId": "ap1", "itemType": "supply", "definitionId": "apple", "quantity": 1 },
		{ "instanceId": "ap2", "itemType": "supply", "definitionId": "apple", "quantity": 1 },
	]
	var splitHit := _findPlan("prog", splitApple, catalog, true, func(plan: Dictionary) -> bool:
		return !(plan.consumed as Array).is_empty() and int((plan.consumed as Array)[0].get("quantity", 0)) == 2)
	_check(!splitHit.is_empty(), "an Apple roll of 2 consumes across two split stacks")
	if !splitHit.is_empty():
		var plan: Dictionary = splitHit.result
		_check(plan.consumed == [{ "definitionId": "apple", "quantity": 2, "unitPrice": 3 }], "split consumption reports one consumed definition total")
		_check(plan.stacks == [
			{ "instanceId": "ap1", "definitionId": "apple", "quantity": 1 },
			{ "instanceId": "ap2", "definitionId": "apple", "quantity": 1 },
		], "split consumption plans both exact stacks, got %s" % [plan.stacks])
		_check(str(plan.penalty) == "", "consuming all split stock is not a phantom penalty")

	var cascadeInventory := [
		{ "instanceId": "ap1", "itemType": "supply", "definitionId": "apple", "quantity": 1 },
		{ "instanceId": "ca1", "itemType": "supply", "definitionId": "carrot", "quantity": 1 },
	]
	var cascadeHit := _findPlan("prog", cascadeInventory, catalog, true, func(plan: Dictionary) -> bool:
		return (plan.consumed as Array).size() == 2)
	_check(!cascadeHit.is_empty(), "short cheapest stock cascades to the next-cheapest definition")
	if !cascadeHit.is_empty():
		var plan: Dictionary = cascadeHit.result
		_check(str(plan.consumed[0].definitionId) == "apple" and str(plan.consumed[1].definitionId) == "carrot", "cascade keeps cheapest-first order")
		_check(int(plan.consumed[0].quantity) == 1 and int(plan.consumed[1].quantity) >= 1 and int(plan.consumed[1].quantity) <= 2, "cascade rolls within each definition's auto-use range")
		_check(str(plan.penalty) == "", "partial cascade never reports phantom zero-stock penalty")
		var totalStacks := 0
		for stack in plan.stacks:
			totalStacks += int(stack.quantity)
		_check(totalStacks == int(plan.consumed[0].quantity) + int(plan.consumed[1].quantity), "stack plan sums to the consumed quantity")

	var rangeInventory := []
	for definitionId in ["apple", "bread", "carrot", "cider", "whiskey", "sarsaparilla", "wagon_parts"]:
		rangeInventory.append({ "instanceId": "s_" + str(definitionId), "itemType": "supply", "definitionId": str(definitionId), "quantity": 5 })
	var anyProg := _findPlan("prog", rangeInventory, catalog, true)
	_check(!anyProg.is_empty(), "dense Prog stock resolves a deterministic planned consumption")
	if !anyProg.is_empty():
		var plan: Dictionary = anyProg.result
		for entryValue in plan.consumed:
			var entry: Dictionary = entryValue
			var definition: Dictionary = catalog.getDefinition(str(entry.definitionId))
			var autoRange: Array = definition.get("autoUseUnits", [])
			_check(int(entry.quantity) >= int(autoRange[0]) and int(entry.quantity) <= int(autoRange[1]), "%s consumption stays in its inclusive auto-use range" % str(entry.definitionId))


func _findPlan(track: String, inventory: Array, catalog, wantTriggered: bool, condition: Callable = Callable()) -> Dictionary:
	for index in range(1, 1000):
		var triggerId := "supply-test:%s:%d" % [track, index]
		var plan: Dictionary = SupplyRulesScript.planAutomaticConsumption(track, triggerId, inventory, catalog.definitions)
		if bool(plan.get("triggered", false)) != wantTriggered:
			continue
		if condition.is_valid() and !bool(condition.call(plan)):
			continue
		return { "triggerId": triggerId, "result": plan }
	return {}


func _testMealPreview() -> void:
	print("\n--- Pure meal preview and caps ---")
	var carrotPreview: Dictionary = SupplyRulesScript.previewMeal([{ "definitionId": "carrot", "quantity": 1 }], 1)
	_check(bool(carrotPreview.get("ok", false)), "a single Carrot preview succeeds")
	_check(int(carrotPreview.ingredientTotals.get("resistances.bleed", 0)) == 10, "Carrot authors +10 percentage points in the meal total")
	_check(int(carrotPreview.cappedTotals.get("resistances.bleed", 0)) == 10, "Carrot is capped as percentage points at level 1")
	_check(is_equal_approx(float(carrotPreview.effects.get("resistances.bleed", 0.0)), 0.10), "Carrot converts to +0.10 normalized Bleed resistance, got %s" % str(carrotPreview.effects.get("resistances.bleed", 0.0)))
	var cornPreview: Dictionary = SupplyRulesScript.previewMeal([{ "definitionId": "corn", "quantity": 1 }], 1)
	_check(is_equal_approx(float(cornPreview.effects.get("resistances.poison", 0.0)), 0.10), "Corn converts to +0.10 normalized Poison resistance")
	_check(carrotPreview.duration == { "tiles": 100, "shootouts": 4 }, "meal preview reports both duration limits")
	_check(carrotPreview.targetScope == "party" and int(carrotPreview.partyLevel) == 1, "meal preview targets the party at cooking level")

	var duplicateSelection := [
		{ "definitionId": "apple", "quantity": 1, "instanceId": "stack_a" },
		{ "definitionId": "apple", "quantity": 1, "instanceId": "stack_b" },
		{ "definitionId": "ham", "quantity": 1 },
	]
	var duplicatePreview: Dictionary = SupplyRulesScript.previewMeal(duplicateSelection, 1)
	_check(bool(duplicatePreview.get("ok", false)) and int(duplicatePreview.ingredientTotals.get("mxHp", 0)) == 4, "duplicate Chuck selections sum freely")
	_check(int(duplicatePreview.cappedTotals.get("mxHp", 0)) == 4 and int(duplicatePreview.effects.get("mxHp", 0)) == 4, "MxHP cap 4 applies at level 1")
	var overCapSelection := [
		{ "definitionId": "apple", "quantity": 20 },
		{ "definitionId": "bread", "quantity": 20 },
		{ "definitionId": "beans", "quantity": 20 },
		{ "definitionId": "cabbage", "quantity": 20 },
		{ "definitionId": "salt", "quantity": 20 },
		{ "definitionId": "barley", "quantity": 20 },
		{ "definitionId": "carrot", "quantity": 20 },
		{ "definitionId": "corn", "quantity": 20 },
	]
	var expectedCapsByLevel := {
		1: { "mxHp": 4, "sixShootin": 2, "highTailin": 2, "taffyin": 2, "style": 3, "sand": 3, "resistances.bleed": 10, "resistances.poison": 10 },
		2: { "mxHp": 8, "sixShootin": 4, "highTailin": 4, "taffyin": 4, "style": 6, "sand": 6, "resistances.bleed": 22, "resistances.poison": 22 },
		3: { "mxHp": 12, "sixShootin": 6, "highTailin": 6, "taffyin": 6, "style": 9, "sand": 9, "resistances.bleed": 34, "resistances.poison": 34 },
		4: { "mxHp": 16, "sixShootin": 8, "highTailin": 8, "taffyin": 8, "style": 12, "sand": 12, "resistances.bleed": 46, "resistances.poison": 46 },
	}
	for level in expectedCapsByLevel:
		var preview: Dictionary = SupplyRulesScript.previewMeal(overCapSelection, int(level))
		_check(bool(preview.get("ok", false)), "level %d preview succeeds" % int(level))
		_check(preview.cappedTotals == expectedCapsByLevel[level], "level %d caps apply to the meal ingredient total, got %s" % [int(level), str(preview.cappedTotals)])
		_check(is_equal_approx(float(preview.effects.get("resistances.bleed", -1.0)), float(expectedCapsByLevel[level]["resistances.bleed"]) / 100.0), "level %d Bleed effect normalizes capped percentage points" % int(level))
		_check(is_equal_approx(float(preview.effects.get("resistances.poison", -1.0)), float(expectedCapsByLevel[level]["resistances.poison"]) / 100.0), "level %d Poison effect normalizes capped percentage points" % int(level))
		_check(int(preview.partyLevel) == int(level), "level %d is captured in the preview" % int(level))

	var emptyPreview: Dictionary = SupplyRulesScript.previewMeal([], 1)
	_check(bool(emptyPreview.get("ok", false)) and int(emptyPreview.ingredientTotals.get("mxHp", -1)) == 0 and int(emptyPreview.effects.get("mxHp", -1)) == 0, "empty selection is a valid zero-effect meal")
	_check(int(emptyPreview.ingredientTotals.get("mxHp", -1)) == 0, "empty selection starts at zero")
	_check(SupplyRulesScript.previewMeal([], 0).partyLevel == 1, "preview clamps party level below 1 to level 1")

	_check(str(SupplyRulesScript.previewMeal([{ "definitionId": "missing", "quantity": 1 }], 1).get("reason", "")) == "unknown_item", "unknown meal item is rejected")
	_check(str(SupplyRulesScript.previewMeal([{ "definitionId": "whiskey", "quantity": 1 }], 1).get("reason", "")) == "not_ingredient", "non-Chuck supply is not a meal ingredient")
	_check(str(SupplyRulesScript.previewMeal([{ "definitionId": "camp", "quantity": 1 }], 1).get("reason", "")) == "not_ingredient", "Camp is not a meal ingredient")
	_check(str(SupplyRulesScript.previewMeal([{ "definitionId": "apple", "quantity": 0 }], 1).get("reason", "")) == "invalid_quantity", "zero ingredient quantity is rejected")
	_check(str(SupplyRulesScript.previewMeal([{ "definitionId": "apple", "quantity": "1" }], 1).get("reason", "")) == "invalid_quantity", "non-integer ingredient quantity is rejected")
	_check(str(SupplyRulesScript.previewMeal([{ "definitionId": "", "quantity": 1 }], 1).get("reason", "")) == "invalid_selection", "empty definition id is rejected")
	_check(str(SupplyRulesScript.previewMeal([{ "definitionId": "apple", "quantity": 1, "extra": true }], 1).get("reason", "")) == "invalid_selection", "unknown selection key is rejected")
	_check(str(SupplyRulesScript.previewMeal(["not a dictionary"], 1).get("reason", "")) == "invalid_selection", "non-dictionary selection entry is rejected")


func _testWagonRepairDuration() -> void:
	print("\n--- Pure repair and duration planning ---")
	var repair: Dictionary = SupplyRulesScript.previewRepair(3, 1)
	_check(bool(repair.get("ok", false)) and int(repair.fromLevel) == 3 and int(repair.toLevel) == 2 and int(repair.toolsRemaining) == 0 and bool(repair.repaired), "one Tool repairs Busted to Rattling")
	_check(str(SupplyRulesScript.previewRepair(0, 1).get("reason", "")) == "not_damaged", "Undamaged wagon needs no repair")
	_check(str(SupplyRulesScript.previewRepair(2, 0).get("reason", "")) == "no_tools", "repair needs a carried Tool")
	_check(str(SupplyRulesScript.previewRepair(4, 1).get("reason", "")) == "invalid_level", "invalid Kilter level is refused")
	var doubleRepair: Dictionary = SupplyRulesScript.previewRepair(1, 2)
	_check(bool(doubleRepair.get("ok", false)) and int(doubleRepair.toLevel) == 0 and int(doubleRepair.toolsRemaining) == 1, "a repair uses exactly one Tool and one level")

	var mealTimer: Dictionary = SupplyBalanceScript.initialMealDuration()
	_check(mealTimer == { "remainingTiles": 100, "remainingShootouts": 4 }, "initial meal duration is 100 tiles and 4 Shootouts")
	var advanced: Dictionary = SupplyRulesScript.advanceDuration(mealTimer, 30.0, 1)
	_check(bool(advanced.get("ok", false)) and not bool(advanced.expired), "partial travel and Shootout do not expire the meal")
	_check(is_equal_approx(float(advanced.remainingTiles), 70.0) and int(advanced.remainingShootouts) == 3, "duration decrements both counters")
	var expiredByShootouts: Dictionary = SupplyRulesScript.advanceDuration(advanced, 0.0, 3)
	_check(bool(expiredByShootouts.expired) and int(expiredByShootouts.remainingShootouts) == 0, "4 completed Shootouts expire the meal")
	var expiredByTiles: Dictionary = SupplyRulesScript.advanceDuration(mealTimer, 100.0, 0)
	_check(bool(expiredByTiles.expired) and is_equal_approx(float(expiredByTiles.remainingTiles), 0.0), "100 actual tiles expire the meal")
	var clampedDuration: Dictionary = SupplyRulesScript.advanceDuration(mealTimer, 250.0, 9)
	_check(bool(clampedDuration.expired) and is_equal_approx(float(clampedDuration.remainingTiles), 0.0) and int(clampedDuration.remainingShootouts) == 0, "duration counters clamp at zero")
	_check(str(SupplyRulesScript.advanceDuration({ "remainingTiles": 10 }, 1.0, 0).get("reason", "")) == "invalid_duration", "malformed duration dictionary is refused")
	_check(str(SupplyRulesScript.advanceDuration(mealTimer, -1.0, 0).get("reason", "")) == "invalid_input", "negative travel is refused")


func _testLegacyAndTrailReturnBoundaries(catalog) -> void:
	print("\n--- Legacy consumable/resource and Trail Return boundaries ---")
	var paregoric: Dictionary = catalog.getDefinition("paregoric")
	_check(str(paregoric.get("itemType", "")) == "consumable" and int(paregoric.get("stackLimit", 0)) == 5 and str(paregoric.get("combatId", "")) == "Paregoric", "legacy consumable schema is unchanged")
	var gold: Dictionary = catalog.getDefinition("gold_nugget")
	_check(str(gold.get("itemType", "")) == "resources" and int(gold.get("stackLimit", 0)) == 4, "legacy resource schema is unchanged")
	var supplyAttempt := {
		"attempt_id": "supply-boundary",
		"source": "test.supply",
		"outputs": [{ "definition_id": "apple", "quantity": 1 }],
	}
	var supplyErrors: Array = ResourceConversionScript.validateAttempt(supplyAttempt, catalog)
	_check(!supplyErrors.is_empty(), "Supply items are never valid minigame conversion outputs")
	_check(ResourceConversionScript.reasonForErrors(supplyErrors) == "unknown_resource", "Supply conversion rejection reports unknown_resource")
	var resourceAttempt := {
		"attempt_id": "legacy-resource-boundary",
		"source": "test.supply",
		"outputs": [{ "definition_id": "gold_nugget", "quantity": 1 }],
	}
	_check(ResourceConversionScript.validateAttempt(resourceAttempt, catalog).is_empty(), "legacy resource conversion still validates")
	_check(!PartyScript.RESERVABLE_ITEM_TYPES.has("supply"), "Supply items never enter the Shootout belt reservation type")
