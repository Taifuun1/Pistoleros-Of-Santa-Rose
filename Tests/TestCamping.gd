extends Node

## Scene-run Phase 4 camping validation: Camp commitment/no-refund, context and
## active-meal availability, duplicate ingredients, cap table/levels, exact
## atomic consumption with failure parity, party-wide targets, dual durations,
## Town reset, and the CampScreen scene flow.
## Run as TestCamping.tscn.

const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const SupplyBalanceScript = preload("res://Data/Supplies/SupplyBalance.gd")
const CampScreenScene = preload("res://UI/Supplies/CampScreen.tscn")


class FakeSceneManager:
	extends Node
	var currentSceneKey := "overworld"
	var transitioning := false


class FakeEvents:
	extends Node
	signal closed(result: Dictionary)
	var active := false

	func isActive() -> bool:
		return active


var failures := 0
var fake_scene_manager = null
var fake_events = null


func _ready() -> void:
	await get_tree().process_frame
	fake_scene_manager = FakeSceneManager.new()
	fake_scene_manager.name = "SceneManager"
	get_tree().root.add_child(fake_scene_manager)
	fake_events = FakeEvents.new()
	fake_events.name = "CampFakeEvents"
	add_child(fake_events)
	_test_availability_commitment_and_contexts()
	_test_selection_caps_and_atomic_cook()
	_test_empty_selection_and_failures()
	_test_durations_and_town_reset()
	await _test_camp_screen_ui()
	_cleanup()
	print("")
	if failures == 0:
		print("ALL CHECKS PASSED")
	else:
		print("%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)


func _test_availability_commitment_and_contexts() -> void:
	print("--- Camp availability, immediate commitment, contexts and no refund ---")
	_reset_context(false)
	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	Supplies.trailDepartureId = int(Locations.trailDepartureId)
	_add_items({ "camp": 1 })
	_add_items({ "camp": 1 })
	_check(_stacks_for("camp") == 2, "Camp stackLimit 1 splits carried Camps into separate stacks")
	_check(int(Supplies.getCampAvailability().get("campsRemaining", 0)) == 2, "availability reports carried Camp count")

	fake_scene_manager.currentSceneKey = "shootout"
	_check(str(Supplies.startCamp().get("code", "")) == "shootout", "Camp is disabled in a Shootout")
	fake_scene_manager.currentSceneKey = "overworld"
	fake_scene_manager.transitioning = true
	_check(str(Supplies.startCamp().get("code", "")) == "transitioning", "Camp is disabled during scene transition")
	fake_scene_manager.transitioning = false
	fake_events.active = true
	_check(str(Supplies.startCamp().get("code", "")) == "modal", "Camp is disabled while another modal is open")
	fake_events.active = false
	fake_scene_manager.currentSceneKey = "location"
	_check(bool(Supplies.getCampAvailability().get("ok", false)), "Camp is available On Trail in a Location")
	fake_scene_manager.currentSceneKey = "overworld"
	Locations.enterTown("Lazysprings")
	_check(str(Supplies.startCamp().get("code", "")) == "off_trail", "Camp is disabled Off Trail/Town")
	Locations.startTrail()
	Supplies.trailDepartureId = int(Locations.trailDepartureId)

	var camp_events := [0]
	var on_camp = func(_snapshot) -> void: camp_events[0] += 1
	Supplies.campOpened.connect(on_camp)
	var started: Dictionary = Supplies.startCamp()
	_check(bool(started.get("ok", false)) and bool(started.get("success", false)) and int(started.get("campRemaining", -1)) == 1, "pressing Camp consumes exactly one Camp immediately")
	_check(_quantity("camp") == 1 and _stacks_for("camp") == 1 and camp_events[0] == 1, "Camp inventory drops by one stack and campOpened emits once")
	_check(Supplies.activeMeal.is_empty(), "Camp button itself grants no meal/heal")
	var second_while_open: Dictionary = Supplies.startCamp()
	_check(str(second_while_open.get("code", "")) == "camp_in_progress" and _quantity("camp") == 1, "a second Camp press during the open flow is refused")
	var closed: Dictionary = Supplies.closeCampScreen()
	_check(bool(closed.get("ok", false)) and bool(closed.get("refunded", false)) == false, "closing an uncooked camp screen refunds nothing")
	_check(_quantity("camp") == 1 and Supplies.activeMeal.is_empty(), "closing before Cook leaves Camp consumed and grants no meal")
	var started_second: Dictionary = Supplies.startCamp()
	_check(bool(started_second.get("ok", false)) and _quantity("camp") == 0, "the remaining Camp stack opens a second camping flow")
	Supplies.closeCampScreen()
	_check(str(Supplies.startCamp().get("code", "")) == "no_camp", "zero Camps disables camping")
	_check(str(Supplies.getCampAvailability().get("code", "")) == "no_camp", "availability explains the zero-Camp state")
	Supplies.campOpened.disconnect(on_camp)

	# Active meal blocks Camp even when another Camp is carried.
	_add_items({ "camp": 2, "apple": 1 })
	_check(bool(Supplies.startCamp().get("ok", false)), "Camp opens for the active-meal block check")
	var cooked: Dictionary = Supplies.cookMeal([{ "definitionId": "apple", "quantity": 1 }])
	_check(bool(cooked.get("ok", false)) and _quantity("camp") == 1, "Cook commits a meal and consumes no extra Camp")
	_check(str(Supplies.startCamp().get("code", "")) == "active_meal", "an active meal blocks another camp")
	_check(str(Supplies.getCampAvailability().get("code", "")) == "active_meal", "availability reports the active meal")


func _test_selection_caps_and_atomic_cook() -> void:
	print("\n--- Freeform duplicate ingredients, caps by level and atomic exact consumption ---")
	_reset_context(true)
	_add_items({ "camp": 1, "whiskey": 1 })
	# Create two distinct Apple stacks (8 + 1) so duplicate-stack selection is covered.
	_add_items({ "apple": 8 })
	_add_items({ "apple": 1 })
	_add_items({ "bread": 4, "carrot": 2, "corn": 1 })
	Party.level = 1
	var apple_ids := _instance_ids("apple")
	_check(apple_ids.size() == 2, "two distinct Apple stacks are available for duplicate selection")
	var whiskey_id := _instance_id("whiskey")
	_check(bool(Supplies.startCamp().get("ok", false)), "Camp opens for selection validation")
	var inventory_before: Array = Party.inventory.duplicate(true)
	var invalid_cases := [
		["zero quantity", [{ "instanceId": apple_ids[0], "definitionId": "apple", "quantity": 0 }], "invalid_quantity"],
		["too many from stack", [{ "instanceId": apple_ids[0], "definitionId": "apple", "quantity": 9 }], "insufficient_quantity"],
		["non-ingredient", [{ "instanceId": whiskey_id, "definitionId": "whiskey", "quantity": 1 }], "not_ingredient"],
		["unknown instance", [{ "instanceId": "missing_stack", "definitionId": "apple", "quantity": 1 }], "unknown_item"],
		["definition mismatch", [{ "instanceId": apple_ids[0], "definitionId": "bread", "quantity": 1 }], "definition_mismatch"],
	]
	for caseValue in invalid_cases:
		var failed: Dictionary = Supplies.cookMeal(caseValue[1])
		_check(!bool(failed.get("ok", true)) and str(failed.get("code", "")) == str(caseValue[2]), "%s cook fails with %s" % [str(caseValue[0]), str(caseValue[2])])
		_check(Party.inventory == inventory_before and Supplies.activeMeal.is_empty(), "%s failure consumes nothing and grants no meal" % str(caseValue[0]))

	var large_selection := [
		{ "definitionId": "apple", "quantity": 20 },
		{ "definitionId": "bread", "quantity": 20 },
		{ "definitionId": "carrot", "quantity": 20 },
		{ "definitionId": "corn", "quantity": 20 },
	]
	var expected_caps := {
		1: { "mxHp": 4, "sixShootin": 2, "highTailin": 2, "taffyin": 2, "style": 3, "sand": 3, "resistances.bleed": 10, "resistances.poison": 10 },
		2: { "mxHp": 8, "sixShootin": 4, "highTailin": 4, "taffyin": 4, "style": 6, "sand": 6, "resistances.bleed": 22, "resistances.poison": 22 },
		3: { "mxHp": 12, "sixShootin": 6, "highTailin": 6, "taffyin": 6, "style": 9, "sand": 9, "resistances.bleed": 34, "resistances.poison": 34 },
		4: { "mxHp": 16, "sixShootin": 8, "highTailin": 8, "taffyin": 8, "style": 12, "sand": 12, "resistances.bleed": 46, "resistances.poison": 46 },
	}
	for level in expected_caps:
		Party.level = int(level)
		var preview: Dictionary = Supplies.previewMeal(large_selection)
		_check(bool(preview.get("ok", false)) and int(preview.partyLevel) == int(level), "level %d preview uses current party level" % int(level))
		_check(preview.caps == expected_caps[level], "level %d caps match the cap table" % int(level))
		_check(int(preview.ingredientTotals.mxHp) == 20 and int(preview.cappedTotals.mxHp) == int(expected_caps[level].mxHp), "level %d uncapped MxHP is capped correctly" % int(level))
		_check(is_equal_approx(float(preview.effects.get("resistances.bleed", 0.0)), float(expected_caps[level]["resistances.bleed"]) / 100.0), "level %d Bleed caps then normalizes" % int(level))
	Party.level = 1

	var apple_one: Dictionary = _stack(apple_ids[0])
	var apple_two: Dictionary = _stack(apple_ids[1])
	var selection := [
		{ "instanceId": apple_ids[0], "definitionId": "apple", "quantity": 5 },
		{ "instanceId": apple_ids[1], "definitionId": "apple", "quantity": 1 },
		{ "definitionId": "bread", "quantity": 4 },
		{ "definitionId": "carrot", "quantity": 2 },
		{ "definitionId": "corn", "quantity": 1 },
	]
	var cook_events := [0]
	var on_cook = func(_result) -> void: cook_events[0] += 1
	Supplies.mealCooked.connect(on_cook)
	var cooked: Dictionary = Supplies.cookMeal(selection)
	_check(bool(cooked.get("ok", false)) and cook_events[0] == 1, "Cook commits once and emits mealCooked once")
	_check(int(cooked.get("partyLevel", 0)) == 1, "cooking captures level 1")
	_check(cooked.get("effects", {}) == {
		"mxHp": 4, "sixShootin": 2, "highTailin": 0, "taffyin": 0,
		"style": 0, "sand": 0, "resistances.bleed": 0.1, "resistances.poison": 0.1,
	}, "Cook caps duplicate Apple/Bread and normalizes resistance effects, got %s" % str(cooked.get("effects", {})))
	_check(Supplies.activeMeal.get("targetMemberKeys", []).size() == 5 and Supplies.activeMeal.targetMemberKeys.has("Morrison Branson"), "cooked meal snapshots all five recruited members including the bench")
	_check(int(Supplies.activeMeal.remainingTiles) == 100 and int(Supplies.activeMeal.remainingShootouts) == 4, "meal starts with 100 tiles and 4 Shootouts")
	_check(Supplies._campFlowActive == false, "Cook closes the camp flow; no cancellation path remains")
	_check(_quantity("apple") == 3, "Cook removes exactly the selected Apple quantities across duplicate stacks (5 + 1 of 8+1 leaves 3)")
	_check(_quantity("bread") == 0 and _quantity("carrot") == 0 and _quantity("corn") == 0, "Cook removes selected ingredient stacks exactly")
	_check(_quantity("whiskey") == 1 and _quantity("camp") == 0, "non-selected supplies are untouched and the committed Camp is spent")
	_check(not (apple_one.is_empty() or apple_two.is_empty()), "both Apple stacks existed before cooking")
	var consumed_ids := []
	for stack in cooked.get("consumedStacks", []):
		if stack is Dictionary:
			consumed_ids.append(str(stack.get("instanceId", "")))
	_check(consumed_ids.has(apple_ids[0]) and consumed_ids.has(apple_ids[1]), "ConsumedStacks records both exact Apple stack ids")
	_check(str(Supplies.cookMeal(selection).get("code", "")) == "camp_not_open", "Cook confirmation is one-shot once the meal is committed")
	Supplies.mealCooked.disconnect(on_cook)

	# Level capture: changing party level later never recalculates the active meal.
	Party.level = 4
	_check(int(Supplies.activeMeal.get("partyLevel", 0)) == 1 and int(Party.getFightData("Walker Langley").get("eventStatModifiers", []).filter(func(e): return str(e.get("definition_id", "")) == "supply_meal").filter(func(e): return str(e.get("stat", "")) == "mxHp").map(func(e): return int(e.get("amount", 0))).reduce(func(a, b): return a + b, 0)) == 4, "active meal keeps its captured level-1 MxHP cap after level-up")


func _test_empty_selection_and_failures() -> void:
	print("\n--- Minimum ingredient count is zero and failures are atomic ---")
	_reset_context(true)
	_add_items({ "camp": 1, "apple": 2 })
	_check(bool(Supplies.startCamp().get("ok", false)), "Camp opens for empty-selection cooking")
	var before: Array = Party.inventory.duplicate(true)
	var empty_cook: Dictionary = Supplies.cookMeal([])
	_check(bool(empty_cook.get("ok", false)) and Party.inventory == before, "empty selection is legal and consumes no ingredients")
	_check(Supplies.activeMeal.get("effects", {}).values().all(func(value): return int(value) == 0), "empty meal has zero final effects")
	_check(int(Supplies.activeMeal.get("remainingShootouts", 0)) == 4 and Supplies.activeMeal.get("targetMemberKeys", []).size() == 5, "empty meal still has full duration and party targets")
	_check(_quantity("camp") == 0 and _quantity("apple") == 2, "empty cooking leaves carried ingredients untouched")


func _test_durations_and_town_reset() -> void:
	print("\n--- Meal dual durations and Town reset ---")
	_reset_context(true)
	_add_items({ "camp": 3, "apple": 40 })
	var base_mxhp: int = Party.effectiveMaxHp(Party.party["Walker Langley"])
	_check(bool(Supplies.startCamp().get("ok", false)), "Camp opens for the tile-duration meal")
	_check(bool(Supplies.cookMeal([{ "definitionId": "apple", "quantity": 2 }]).get("ok", false)), "tile-duration meal cooks")
	_check(Party.effectiveMaxHp(Party.party["Walker Langley"]) == base_mxhp + 2, "active meal MxHP applies before expiry")
	var still_active := true
	for _step in 5:
		Supplies.onActualDistance(Vector2(240, 0)) # 10 actual tiles each
		if Supplies.activeMeal.is_empty():
			still_active = false
	_check(still_active and is_equal_approx(float(Supplies.activeMeal.get("remainingTiles", 0.0)), 50.0), "50 actual Overworld tiles leave 50 meal tiles")
	_check(Party.effectiveMaxHp(Party.party["Walker Langley"]) == base_mxhp + 2, "active meal remains projected during its duration")
	for _step in 5:
		Supplies.onActualDistance(Vector2(240, 0))
		still_active = not Supplies.activeMeal.is_empty()
	_check(not still_active, "100 actual Overworld tiles expire the meal")
	_check(Party.effectiveMaxHp(Party.party["Walker Langley"]) == base_mxhp, "expired meal MxHP leaves effective projection")
	_check(int(Party.party["Walker Langley"].get("hp", 0)) == base_mxhp, "expired meal reconciles current HP to effective MxHP")

	_check(bool(Supplies.startCamp().get("ok", false)), "Camp opens for the Shootout-duration meal")
	_check(bool(Supplies.cookMeal([{ "definitionId": "apple", "quantity": 2 }]).get("ok", false)), "Shootout-duration meal cooks")
	_check(Party.effectiveMaxHp(Party.party["Walker Langley"]) == base_mxhp + 2, "second meal MxHP applies")
	var outcomes := ["victory", "defeat", "fled", "vamoose"]
	for index in range(0, 3):
		Supplies.onShootoutCompleted("camp-duration:%d" % index, outcomes[index])
		_check(not Supplies.activeMeal.is_empty() and int(Supplies.activeMeal.remainingShootouts) == 3 - index, "Shootout %d decrements meal duration" % (index + 1))
	Supplies.onShootoutCompleted("camp-duration:3", outcomes[3])
	_check(Supplies.activeMeal.is_empty(), "4 completed Shootouts (victory/defeat/fled/vamoose) expire the meal")
	_check(Party.effectiveMaxHp(Party.party["Walker Langley"]) == base_mxhp, "Shootout-expired meal removes its projected MxHP")

	# Whichever expires first: Shootouts may end a meal while tiles remain.
	_check(bool(Supplies.startCamp().get("ok", false)), "Camp opens for the whichever-first meal")
	_check(bool(Supplies.cookMeal([{ "definitionId": "apple", "quantity": 1 }]).get("ok", false)), "whichever-first meal cooks")
	Supplies.onActualDistance(Vector2(240, 0))
	Supplies.onActualDistance(Vector2(240, 0))
	for index in 4:
		Supplies.onShootoutCompleted("camp-first:%d" % index, outcomes[index])
	_check(Supplies.activeMeal.is_empty(), "Shootout limit expires the meal before the remaining tile counter")

	_add_items({ "camp": 1, "apple": 3 })
	_check(bool(Supplies.startCamp().get("ok", false)), "Camp opens for the Town-reset meal")
	_check(bool(Supplies.cookMeal([{ "definitionId": "apple", "quantity": 1 }]).get("ok", false)), "Town-reset meal cooks")
	var apples_before_town := _quantity("apple")
	Locations.enterTown("Lazysprings")
	_check(Supplies.activeMeal.is_empty(), "Town entry clears an active meal")
	_check(_quantity("apple") == apples_before_town, "Town reset retains unused supply inventory")
	_check(Party.effectiveMaxHp(Party.party["Walker Langley"]) == Party._calculateStats(Party.party["Walker Langley"]).get("mxHp", -1), "Town reset removes meal projections")


func _test_camp_screen_ui() -> void:
	print("\n--- CampScreen scene: Camp button, live preview, Cook and no cancel path ---")
	_reset_context(true)
	fake_scene_manager.currentSceneKey = "overworld"
	_add_items({ "camp": 1, "apple": 3 })
	var apple_id := _instance_id("apple")
	var screen = CampScreenScene.instantiate()
	screen.suppliesProvider = Supplies
	screen.inventoryProvider = Party
	add_child(screen)
	await get_tree().process_frame
	_check(screen.campButton != null and !screen.campButton.disabled, "CampScreen exposes an enabled Camp button when camping is available")
	_check(screen.find_child("CancelButton", true, false) == null and screen.find_child("Cancel", true, false) == null, "CampScreen has no cancel/refund control")
	screen.campButton.pressed.emit()
	_check(_quantity("camp") == 0 and screen.campPanel.visible, "pressing the Camp button consumes a Camp and opens the screen immediately")
	_check(screen.closeButton.visible == false, "no close/cancel path exists before Cook")
	_check(screen.ingredientsList.get_child_count() >= 1, "CampScreen lists carried Chuck ingredients")
	screen._adjustSelection(apple_id, "apple", 2)
	_check(screen.getSelection() == [{ "instanceId": apple_id, "definitionId": "apple", "quantity": 2 }], "ingredient plus/minus adjusts live selection without cooking")
	var uncapped: String = screen.uncappedLabel.text
	var caps: String = screen.capsLabel.text
	var effects: String = screen.effectsLabel.text
	var duration: String = screen.durationLabel.text
	_check(uncapped.contains("MxHP +2") and caps.contains("MxHP 4") and caps.contains("Bleed resistance 10%"), "CampScreen shows uncapped sums and party-level caps")
	_check(effects.contains("Meal: MxHP +2") and duration.contains("100 Overworld tiles") and duration.contains("4 completed Shootouts"), "CampScreen shows final effects and both duration limits")
	_check(screen.targetLabel.text.contains("5"), "CampScreen states that all recruited members are affected")
	screen.cookButton.pressed.emit()
	_check(not Supplies.activeMeal.is_empty() and screen.closeButton.visible, "Cook commits the meal and reveals only a post-cook Close")
	_check(screen.campButton.disabled, "Camp stays disabled while the cooked meal is active")
	screen.closeButton.pressed.emit()
	_check(not screen.campPanel.visible, "post-cook Close dismisses the camp screen")
	_check(not Supplies.activeMeal.is_empty() and screen.feedbackLabel.text.contains("meal is already active"), "closing after Cook keeps the meal and explains the active-meal block")
	screen.free()


func _add_items(quantities: Dictionary) -> void:
	var catalog = ItemCatalogScript.new()
	var items := []
	for definitionId in quantities:
		items.append(catalog.makeStackable(str(definitionId), int(quantities[definitionId])))
	var result: Dictionary = Party.addItems(items)
	_check(bool(result.get("success", false)), "camping fixture items are carried: %s" % str(result))


func _quantity(definitionId: String) -> int:
	var total := 0
	for entry in Party.inventory:
		if str(entry.get("definitionId", "")) == definitionId:
			total += int(entry.get("quantity", 0))
	return total


func _stacks_for(definitionId: String) -> int:
	var count := 0
	for entry in Party.inventory:
		if str(entry.get("definitionId", "")) == definitionId:
			count += 1
	return count


func _instance_ids(definitionId: String) -> Array:
	var ids := []
	for entry in Party.inventory:
		if str(entry.get("definitionId", "")) == definitionId:
			ids.append(str(entry.get("instanceId", "")))
	return ids


func _instance_id(definitionId: String) -> String:
	var ids := _instance_ids(definitionId)
	return str(ids[0]) if !ids.is_empty() else ""


func _stack(instanceId: String) -> Dictionary:
	for entry in Party.inventory:
		if str(entry.get("instanceId", "")) == instanceId:
			return entry
	return {}


func _reset_context(on_trail: bool) -> void:
	Locations.resetForNewGame()
	Supplies.resetForNewGame()
	Party.resetForNewGame()
	for memberKey in Party.RECRUIT_MEMBERS:
		Party.recruitMember(memberKey)
	Party.setInventoryManagementAllowed(true)
	Party.inventory = []
	Party._nextInstanceNumber = 1
	Party.money = 200
	Party.level = 1
	for memberValue in Party.party.values():
		if memberValue is Dictionary:
			memberValue["beltReservations"] = []
			memberValue["injuryDamage"] = 0
	fake_scene_manager.currentSceneKey = "overworld"
	fake_scene_manager.transitioning = false
	fake_events.active = false
	Supplies.bindProviders(Party, Locations, fake_events, Vendors)
	Locations.enterTown("Lazysprings")
	if on_trail:
		Locations.startTrail()
		Supplies.trailDepartureId = int(Locations.trailDepartureId)


func _cleanup() -> void:
	if fake_events != null and is_instance_valid(fake_events):
		fake_events.queue_free()
	Supplies.bindProviders(Party, Locations, Events, Vendors)
	if fake_scene_manager != null and is_instance_valid(fake_scene_manager):
		fake_scene_manager.free()
	Locations.resetForNewGame()
	Supplies.resetForNewGame()
	Party.resetForNewGame()
