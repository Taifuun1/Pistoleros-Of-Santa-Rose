extends Node

## Scene-run Phase 2 lifecycle validation: Town recovery clears wagon, Meal,
## Leisure and cadence state once while retaining supplies and legacy stacks;
## Abandon/Trail Return uses the Town route; non-Town end does not invent reset.
## Run as TestSupplyLifecycle.tscn.

const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")

var failures := 0


func _ready() -> void:
	_test_town_reset_and_inventory_preservation()
	_test_non_town_route_does_not_reset()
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


func _test_town_reset_and_inventory_preservation() -> void:
	print("--- Town recovery: injury reset, wagon/Meal/Leisure cleared once, supplies retained ---")
	_reset_clean()
	var catalog = ItemCatalogScript.new()
	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	var departure := int(Locations.trailDepartureId)
	Supplies.trailDepartureId = departure
	Party.addItems([
		catalog.makeStackable("apple", 2),
		catalog.makeStackable("whiskey", 1),
		catalog.makeStackable("wagon_parts", 1),
		catalog.makeStackable("camp", 1),
		catalog.makeStackable("paregoric", 1),
	])
	# A carried resource stack must also survive Town unchanged.
	Party.inventory.append({ "instanceId": "town_test_gold", "definitionId": "gold_nugget", "itemType": "resources", "quantity": 2 })
	Party._nextInstanceNumber = 100
	var dirty_result: Dictionary = Supplies.importState({
		"formatVersion": 1,
		"trailDepartureId": departure,
		"wagonDamageLevel": 2,
		"activeMeal": {
			"sourceId": "meal:1", "definitionId": "camp", "partyLevel": 2,
			"effects": { "mxHp": 4, "resistances.bleed": 0.2 },
			"targetMemberKeys": ["Walker Langley"], "remainingTiles": 70.0,
			"remainingShootouts": 3,
		},
		"activeLeisure": [{
			"sourceId": "leisure:1", "instanceId": "whiskey_1", "definitionId": "whiskey",
			"targetScope": "member", "member": "Walker Langley", "effects": { "sand": 2 },
			"cylinder": {}, "cylinderResult": {}, "remainingShootouts": 1,
		}],
		"progTravelRemainder": 7.5,
		"settledTriggerIds": ["prog:%d:0" % departure, "chunk:session:1,0", "event:event_window_1"],
		"rollCounter": 3,
	})
	_check(bool(dirty_result.get("success", false)), "dirty Supply state imports before Town: %s" % str(dirty_result))
	Party.applyInjury(8)
	var injured := false
	for memberValue in Party.party.values():
		if memberValue is Dictionary and int(memberValue.get("injuryDamage", 0)) > 0:
			injured = true
	_check(injured, "journey injury exists before Town recovery")
	var inventory_before: Array = Party.inventory.duplicate(true)
	var money_before: int = int(Party.money)
	var supply_before: Dictionary = Supplies.exportState()

	var wagon_events := [0]
	var supply_events := [0]
	var on_wagon = func(_level: int) -> void: wagon_events[0] += 1
	var on_supply = func(_snapshot) -> void: supply_events[0] += 1
	Supplies.wagonChanged.connect(on_wagon)
	Supplies.supplyChanged.connect(on_supply)
	var town_result: Dictionary = Locations.enterTown("Lazysprings")
	_check(bool(town_result.get("success", false)) and bool(town_result.get("endedTrail", false)), "entering Town ends the active Trail")
	for key in Party.party.keys():
		var member: Dictionary = Party.party[key]
		_check(int(member.get("injuryDamage", -1)) == 0, "%s journey injury is reset at Town" % str(key))
		_check(int(member.get("hp", -1)) == Party.effectiveMaxHp(member), "%s HP equals full effective MxHP after buffs clear" % str(key))
	_check(int(Supplies.wagonDamageLevel) == 0 and Supplies.activeMeal.is_empty() and Supplies.activeLeisure.is_empty(), "Town restores a clean wagon, Meal and Leisure state")
	_check(is_equal_approx(float(Supplies.progTravelRemainder), 0.0) and Supplies.settledTriggerIds.is_empty(), "Town clears Supply cadence and settled trigger state")
	_check(wagon_events[0] == 1 and supply_events[0] == 1, "one Town entry emits one wagon change and one Supply change, got %d/%d" % [wagon_events[0], supply_events[0]])
	_check(Party.inventory == inventory_before, "Town retains unused supplies, consumables and resources")
	_check(_quantity("apple") == 2 and _quantity("whiskey") == 1 and _quantity("wagon_parts") == 1 and _quantity("camp") == 1 and _quantity("paregoric") == 1 and _quantity("gold_nugget") == 2, "every carried stack quantity is unchanged")
	_check(int(Party.money) == money_before, "Town reset never converts or spends supply/resource inventory")
	_check(Supplies.exportState() != supply_before, "Town reset actually changed the dirty Supply state")

	var repeated: Dictionary = Locations.enterTown("Lazysprings")
	_check(bool(repeated.get("success", false)) and wagon_events[0] == 1 and supply_events[0] == 1, "a repeated Town entry clears nothing twice and emits no duplicate Supply state change")
	Supplies.wagonChanged.disconnect(on_wagon)
	Supplies.supplyChanged.disconnect(on_supply)


func _test_non_town_route_does_not_reset() -> void:
	print("\n--- Non-Town end does not invent a Supply reset ---")
	_reset_clean()
	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	var departure := int(Locations.trailDepartureId)
	Supplies.trailDepartureId = departure
	var state: Dictionary = Supplies.canonicalState(departure)
	state["wagonDamageLevel"] = 2
	state["progTravelRemainder"] = 5.0
	state["settledTriggerIds"] = ["prog:%d:0" % departure]
	state["activeMeal"] = {
		"sourceId": "meal:non_town", "definitionId": "camp", "partyLevel": 1,
		"effects": { "mxHp": 4 }, "targetMemberKeys": ["Walker Langley"],
		"remainingTiles": 50.0, "remainingShootouts": 2,
	}
	_check(bool(Supplies.importState(state).get("success", false)), "dirty state imports before a non-Town end")
	var before: Dictionary = Supplies.exportState()
	var ended: Dictionary = Locations.endTrail()
	_check(bool(ended.get("success", false)) and !Locations.isOnTrail(), "the Trail ends without entering a Town")
	_check(Supplies.exportState() == before, "non-Town Vamoose/end invents no Supply reset")

	# Abandon/Trail Return enters Town through the same authoritative route.
	var town_result: Dictionary = Locations.enterTown("Lazysprings")
	_check(bool(town_result.get("success", false)), "Abandon/Trail Return into Town uses the authoritative Town route")
	_check(int(Supplies.wagonDamageLevel) == 0 and Supplies.activeMeal.is_empty() and Supplies.settledTriggerIds.is_empty(), "the Town route clears wagon, Meal and triggers")
	_check(Supplies.exportState() == Supplies.canonicalState(departure), "Town leaves the canonical Supply state for that departure cycle")


func _quantity(definitionId: String) -> int:
	var total := 0
	for entry in Party.inventory:
		if str(entry.get("definitionId", "")) == definitionId:
			total += int(entry.get("quantity", 0))
	return total


func _reset_clean() -> void:
	Locations.resetForNewGame()
	Supplies.resetForNewGame()
	Party.resetForNewGame()
	Party.inventory = []
	Party._nextInstanceNumber = 1
	for memberValue in Party.party.values():
		if memberValue is Dictionary:
			memberValue["beltReservations"] = []
			memberValue["injuryDamage"] = 0


func _cleanup() -> void:
	Locations.resetForNewGame()
	Supplies.resetForNewGame()
	Party.resetForNewGame()
