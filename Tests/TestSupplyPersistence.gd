extends Node

## Scene-run Supply persistence validation: Save/Continue restores wagon,
## Meal/Leisure targets/durations/rolls, cadence/settled triggers/counter,
## Camp stock and inventory/loot stacks; New Game resets via the coordinator.
## Run as TestSupplyPersistence.tscn.

const VendorCatalogScript = preload("res://Data/Vendors/VendorCatalog.gd")
const VendorPricingScript = preload("res://Data/Vendors/VendorPricing.gd")
const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const ItemGenerationScript = preload("res://Globals/ItemGeneration.gd")
const NewGameCoordinatorScript = preload("res://Globals/NewGameCoordinator.gd")
const SupplyBalanceScript = preload("res://Data/Supplies/SupplyBalance.gd")
const SuppliesScript = preload("res://Globals/Supplies.gd")
const TestStorage = preload("res://Tests/Support/TestStorage.gd")

const VENDOR_ID := "lazysprings_general"


class FakeSceneManager:
	extends Node
	var currentSceneKey := "location"
	var transitioning := false


var failures := 0
var fake_scene_manager = null
var item_generator = null
var storage = null


func _ready() -> void:
	storage = TestStorage.new("TestSupplyPersistence")
	storage.configure(SaveGame)
	_check(storage.isIsolated(SaveGame), "supply persistence uses the isolated test storage root")
	await get_tree().process_frame
	fake_scene_manager = FakeSceneManager.new()
	fake_scene_manager.name = "SceneManager"
	get_tree().root.add_child(fake_scene_manager)
	await _run()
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


func _run() -> void:
	_prepare_save()
	_setup_session()
	var catalog = ItemCatalogScript.new()
	Party.addItems([
		catalog.makeStackable("apple", 4),
		catalog.makeStackable("bread", 3),
		catalog.makeStackable("carrot", 1),
		catalog.makeStackable("whiskey", 2),
		catalog.makeStackable("wild_west", 2),
		catalog.makeStackable("wagon_parts", 2),
		catalog.makeStackable("wagon_tools", 1),
	])
	var bought: Dictionary = Vendors.buy(VENDOR_ID, "camp", 1)
	_check(bool(bought.get("success", false)), "one Camp is bought from general stock: %s" % str(bought))
	var camp_offer := _offer(Vendors.getVendorSnapshot(VENDOR_ID), "camp")
	_check(int(camp_offer.get("stock", -1)) == 1, "general store has one Camp remaining after purchase")

	_check(bool(Supplies.startCamp().get("ok", false)), "Camp is committed for the persisted meal")
	_check(bool(Supplies.cookMeal([{ "definitionId": "bread", "quantity": 2 }]).get("ok", false)), "Meal is cooked for persistence")
	Supplies.onActualDistance(Vector2(120, 0)) # 5 actual tiles
	_check(is_equal_approx(float(Supplies.activeMeal.remainingTiles), 95.0), "meal tile duration is partially consumed before save")

	var settled_chunk: Dictionary = Supplies.consumeForTrigger("fettle", "chunk:persist:1,0")
	_check(bool(settled_chunk.get("ok", false)), "a Fettle trigger settles before save")
	for index in range(1, 200):
		if int(Supplies.wagonDamageLevel) >= 2:
			break
		Supplies.consumeForTrigger("kilter", "persist:kilter:%d" % index)
	_check(int(Supplies.wagonDamageLevel) == 2, "Kilter wagon damage reaches Rattling before save, got %d" % int(Supplies.wagonDamageLevel))
	var settled_prog: Dictionary = Supplies.consumeForTrigger("prog", "prog:persist:0")
	_check(bool(settled_prog.get("ok", false)), "a Prog trigger settles before save")
	_check(is_equal_approx(float(Supplies.progTravelRemainder), 5.0), "partially banked Prog travel remains before save")

	var whiskey_id := _instance_id("whiskey")
	var wild_west_id := _instance_id("wild_west")
	_check(whiskey_id != "" and wild_west_id != "", "Leisure items remain available to activate before save")
	var whiskey_activation: Dictionary = Supplies.activateLeisure(whiskey_id, "whiskey", "Walker Langley")
	_check(bool(whiskey_activation.get("ok", false)), "Whiskey Leisure activates before save")
	var west_activation: Dictionary = Supplies.activateLeisure(wild_west_id, "wild_west", "Gwyneth Remington")
	_check(bool(west_activation.get("ok", false)), "Wild West activates before save")
	var expected_rolls: Array = (west_activation.get("cylinderResult", {}) as Dictionary).get("rolls", []).duplicate(true)
	_check(expected_rolls.size() >= 2 and expected_rolls.size() <= 6, "Wild West persists activation rolls")

	var expected_supplies: Dictionary = Supplies.exportState()
	var expected_inventory: Array = Party.inventory.duplicate(true)
	var expected_money := int(Party.money)
	var expected_level := int(Party.level)
	var expected_hud: Dictionary = Supplies.getHudSnapshot()
	var expected_camp_stock := int(_offer(Vendors.getVendorSnapshot(VENDOR_ID), "camp").get("stock", -1))
	_check(expected_camp_stock == 1, "Camp bounded stock state is one before save")
	_check(int(expected_hud.prog) >= 0 and int(expected_hud.kilter) == _count_definition("wagon_parts"), "HUD totals derive from the pre-save inventory")
	var before_journal: Dictionary = Party.getCharacterJournalSnapshot()
	var walker_meal := _modifier(before_journal, "Walker Langley", "Meal")
	var walker_whiskey := _modifier(before_journal, "Walker Langley", "Whiskey")
	var gwyneth_west := _modifier(before_journal, "Gwyneth Remington", "Wild West")
	_check(not walker_meal.is_empty() and is_equal_approx(float(walker_meal.get("tilesLeft", 0.0)), 95.0) and int(walker_meal.get("shootoutsLeft", 0)) == 4, "Character modifiers show Meal remaining tiles and Shootouts")
	_check(not walker_whiskey.is_empty() and int(walker_whiskey.get("shootoutsLeft", 0)) == SupplyBalanceScript.LEISURE_SHOOTOUT_DURATION, "Character modifiers show Leisure remaining Shootouts")
	_check(not gwyneth_west.is_empty(), "Character modifiers show the member-targeted Cigarette")

	print("\n--- Save, dirty the live session, then Continue ---")
	_check(bool(SaveGame.save().get("success", false)), "the dirty Supply session saves")
	var stored: Dictionary = SaveGame.readPayload()
	_check(bool(stored.get("success", false)) and stored.payload.has("supplies"), "the stored payload carries the Supplies domain")
	_check(stored.payload.supplies.activeLeisure.size() == 2 and stored.payload.supplies.wagonDamageLevel == 2, "stored payload has the exact active buffs and wagon tier")

	NewGameCoordinatorScript.resetDomains(get_tree().root, 4242)
	_check(Supplies.exportState() != expected_supplies and Party.inventory != expected_inventory, "the live session is dirtied before Continue")
	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	fake_scene_manager.currentSceneKey = "location"
	var loaded: Dictionary = SaveGame.loadSave()
	_check(bool(loaded.get("success", false)), "Continue loads the stored Supply session: %s" % str(loaded))
	fake_scene_manager.currentSceneKey = "location"

	_check(Supplies.exportState() == expected_supplies, "Supplies state restores exactly (wagon, targets, durations, rolls, cadence, triggers, counter)")
	_check(Supplies.activeMeal == expected_supplies.activeMeal and Supplies.activeLeisure == expected_supplies.activeLeisure, "active Meal and Leisure payloads are byte-for-byte equal")
	_check(is_equal_approx(float(Supplies.activeMeal.remainingTiles), 95.0) and int(Supplies.activeMeal.remainingShootouts) == 4, "active Meal duration restores exactly")
	_check(Supplies.activeLeisure.any(func(entry): return str(entry.definitionId) == "wild_west" and entry.cylinderResult.rolls == expected_rolls), "Wild West rolls restore exactly without rerolling")
	_check(Party.inventory == expected_inventory and int(Party.money) == expected_money, "Party inventory and money restore exactly")
	_check(int(Supplies.activeMeal.get("partyLevel", 0)) == 2, "captured cooking level survives Continue even when Quests restores Party.level")
	_check(int(Supplies.wagonDamageLevel) == 2 and is_equal_approx(float(Supplies.progTravelRemainder), 5.0), "wagon tier and Prog remainder restore")
	_check(Supplies.settledTriggerIds.has("chunk:persist:1,0") and Supplies.settledTriggerIds.has("prog:persist:0") and Supplies.settledTriggerIds.any(func(trigger): return str(trigger).begins_with("persist:kilter:")), "settled chunk/Prog/Kilter trigger ids restore")
	_check(int(_offer(Vendors.getVendorSnapshot(VENDOR_ID), "camp").get("stock", -1)) == expected_camp_stock, "general store Camp bounded stock restores")
	var restored_hud: Dictionary = Supplies.getHudSnapshot()
	_check(int(restored_hud.prog) == int(expected_hud.prog) and int(restored_hud.fettle) == int(expected_hud.fettle) and int(restored_hud.kilter) == int(expected_hud.kilter) and int(restored_hud.campQuantity) == int(expected_hud.campQuantity), "HUD derived totals recompute identically from restored inventory")
	_check(str(restored_hud.wagonState) == str(expected_hud.wagonState), "HUD wagon tier derives from restored damage")
	var restored_journal: Dictionary = Party.getCharacterJournalSnapshot()
	var restored_meal := _modifier(restored_journal, "Walker Langley", "Meal")
	var restored_whiskey := _modifier(restored_journal, "Walker Langley", "Whiskey")
	var restored_west := _modifier(restored_journal, "Gwyneth Remington", "Wild West")
	_check(is_equal_approx(float(restored_meal.get("tilesLeft", 0.0)), 95.0) and int(restored_meal.get("shootoutsLeft", 0)) == 4, "restored Character modifiers show Meal durations")
	_check(int(restored_whiskey.get("shootoutsLeft", 0)) == 1 and not restored_west.is_empty(), "restored Character modifiers show Leisure durations/targets")

	print("\n--- Restored triggers do not rerun and durations continue ---")
	var state_before_replay: Dictionary = Supplies.exportState()
	var inventory_before_replay: Array = Party.inventory.duplicate(true)
	for settled in ["chunk:persist:1,0", "prog:persist:0"]:
		var replay: Dictionary = Supplies.consumeForTrigger("fettle" if str(settled).begins_with("chunk:") else "prog", str(settled))
		_check(str(replay.get("code", "")) == "already_settled", "restored trigger '%s' cannot rerun" % str(settled))
	_check(Supplies.exportState() == state_before_replay and Party.inventory == inventory_before_replay, "replaying settled triggers changes no state or stack")
	_check(Supplies.activeLeisure.any(func(entry): return str(entry.definitionId) == "wild_west" and entry.cylinderResult.rolls == expected_rolls), "Wild West rolls are not rerolled by replay checks")
	Supplies.onShootoutCompleted("persist:shootout:1", "victory")
	_check(Supplies.activeLeisure.is_empty() and int(Supplies.activeMeal.remainingShootouts) == 3, "restored durations continue counting completed Shootouts")
	_check(int(Supplies.activeMeal.get("remainingTiles", 0)) == 95, "tile duration remains independent of the Shootout decrement")
	_test_malformed_supply_payloads(expected_supplies)

	print("\n--- New Game resets every Supply domain via its canonical owner ---")
	var report: Dictionary = NewGameCoordinatorScript.resetDomains(get_tree().root, 4242)
	_check(bool(report.get("Supplies", false)) and bool(report.get("Vendors", false)) and bool(report.get("Party", false)) and bool(report.get("Locations", false)), "New Game invokes each canonical domain reset, report=%s" % str(report))
	_check(Supplies.exportState() == Supplies.canonicalState(int(Locations.trailDepartureId)), "New Game clears wagon, Meal, Leisure, cadence, settled triggers and roll counter")
	_check(Supplies.activeMeal.is_empty() and Supplies.activeLeisure.is_empty() and int(Supplies.wagonDamageLevel) == 0 and int(Supplies.rollCounter) == 0 and Supplies.settledTriggerIds.is_empty(), "New Game leaves canonical empty Supply state")
	_check(not _has_definition(Party.inventory, "apple") and not _has_definition(Party.inventory, "whiskey") and not _has_definition(Party.inventory, "camp") and int(Party.level) == 1, "New Game resets Party inventory and level")
	var fresh_hud: Dictionary = Supplies.getHudSnapshot()
	_check(int(fresh_hud.prog) == 0 and int(fresh_hud.fettle) == 0 and int(fresh_hud.kilter) == 0 and int(fresh_hud.campQuantity) == 0, "New Game HUD totals derive as zero from canonical inventory")
	_check(int(_offer(Vendors.getVendorSnapshot(VENDOR_ID), "camp").get("stock", -1)) == 2, "New Game resets general store Camp stock to two")


func _test_malformed_supply_payloads(base_state: Dictionary) -> void:
	print("\n--- Canonical Supply audit rejects over-limit/invalid payloads ---")
	var overcap_mxhp: Dictionary = base_state.duplicate(true)
	overcap_mxhp["activeMeal"]["effects"]["mxHp"] = 99
	_check(!bool(SuppliesScript.auditState(overcap_mxhp).get("success", true)), "meal MxHP above the captured party-level cap is rejected")
	var overcap_resistance: Dictionary = base_state.duplicate(true)
	overcap_resistance["activeMeal"]["effects"]["resistances.bleed"] = 0.99
	_check(!bool(SuppliesScript.auditState(overcap_resistance).get("success", true)), "meal resistance above normalized cap is rejected")
	var overlong_tiles: Dictionary = base_state.duplicate(true)
	overlong_tiles["activeMeal"]["remainingTiles"] = 101.0
	_check(!bool(SuppliesScript.auditState(overlong_tiles).get("success", true)), "meal tile duration above 100 is rejected")
	var overlong_shootouts: Dictionary = base_state.duplicate(true)
	overlong_shootouts["activeMeal"]["remainingShootouts"] = 5
	_check(!bool(SuppliesScript.auditState(overlong_shootouts).get("success", true)), "meal Shootout duration above 4 is rejected")
	var wrong_meal_definition: Dictionary = base_state.duplicate(true)
	wrong_meal_definition["activeMeal"]["definitionId"] = "apple"
	_check(!bool(SuppliesScript.auditState(wrong_meal_definition).get("success", true)), "meal definition must be the camp definition")
	var leisure_index := -1
	for index in range((base_state.get("activeLeisure", []) as Array).size()):
		if str((base_state.activeLeisure[index] as Dictionary).get("definitionId", "")) == "whiskey":
			leisure_index = index
			break
	_check(leisure_index >= 0, "canonical whiskey Leisure fixture is present for malformed checks")
	if leisure_index >= 0:
		var wrong_effects: Dictionary = base_state.duplicate(true)
		wrong_effects["activeLeisure"][leisure_index]["effects"] = { "sand": 99 }
		_check(!bool(SuppliesScript.auditState(wrong_effects).get("success", true)), "Leisure effects must match the authored definition amounts")
		var wrong_duration: Dictionary = base_state.duplicate(true)
		wrong_duration["activeLeisure"][leisure_index]["remainingShootouts"] = 2
		_check(!bool(SuppliesScript.auditState(wrong_duration).get("success", true)), "Leisure duration above the authored Shootout count is rejected")
		var before_live: Dictionary = Supplies.exportState()
		_check(!bool(Supplies.importState(overcap_mxhp).get("success", true)) and Supplies.exportState() == before_live, "rejected Supply payload leaves live state untouched")


func _prepare_save() -> void:
	_check(storage.isIsolated(SaveGame), "supply persistence save path remains test-owned")
	SaveGame.deleteSave()


func _setup_session() -> void:
	item_generator = ItemGenerationScript.new()
	var item_catalog = ItemCatalogScript.new()
	Vendors.configure(
		VendorCatalogScript.new(), Party, item_generator, VendorPricingScript.new(),
		Locations, 4242, Discovery, item_catalog
	)
	NewGameCoordinatorScript.resetDomains(get_tree().root, 4242)
	Party.setInventoryManagementAllowed(true)
	Party.inventory = []
	Party._nextInstanceNumber = 1
	Party.money = 1000
	Party.level = 2
	for memberKey in Party.RECRUIT_MEMBERS:
		Party.recruitMember(memberKey)
	for memberValue in Party.party.values():
		if memberValue is Dictionary:
			memberValue["beltReservations"] = []
			memberValue["injuryDamage"] = 0
	fake_scene_manager.currentSceneKey = "location"
	fake_scene_manager.transitioning = false
	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	Supplies.trailDepartureId = int(Locations.trailDepartureId)


func _offer(snapshot: Dictionary, offerId: String) -> Dictionary:
	for offerValue in snapshot.get("offers", []):
		if offerValue is Dictionary and str(offerValue.get("offerId", "")) == offerId:
			return offerValue
	return {}


func _instance_id(definitionId: String) -> String:
	for entry in Party.inventory:
		if str(entry.get("definitionId", "")) == definitionId and int(entry.get("quantity", 0)) > 0:
			return str(entry.get("instanceId", ""))
	return ""


func _count_definition(definitionId: String) -> int:
	var total := 0
	for entry in Party.inventory:
		if str(entry.get("definitionId", "")) == definitionId:
			total += int(entry.get("quantity", 0))
	return total


func _has_definition(inventory: Array, definitionId: String) -> bool:
	for entry in inventory:
		if entry is Dictionary and str(entry.get("definitionId", "")) == definitionId:
			return true
	return false


func _modifier(journal: Dictionary, memberKey: String, modifierName: String) -> Dictionary:
	for memberValue in journal.get("members", []):
		if !(memberValue is Dictionary) or str(memberValue.get("key", "")) != memberKey:
			continue
		for modifierValue in memberValue.get("modifiers", []):
			if modifierValue is Dictionary and str(modifierValue.get("name", "")) == modifierName:
				return modifierValue
	return {}


func _cleanup() -> void:
	SaveGame.deleteSave()
	if fake_scene_manager != null and is_instance_valid(fake_scene_manager):
		fake_scene_manager.free()
	if item_generator != null and is_instance_valid(item_generator):
		item_generator.free()
	NewGameCoordinatorScript.resetDomains(get_tree().root, 4242)
	storage.cleanup()
