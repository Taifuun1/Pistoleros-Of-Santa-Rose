extends Node

## Scene-run Phase 3 Leisure validation: preview/context reasons, member targets
## (all five, including bench), exact consumption, recast/independent stacking,
## canonical stat projection, duration reset, and Wild West activation rolls.
## Run as TestSupplyActivation.tscn.

const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const EventModifierProjectorScript = preload("res://Shootout/EventModifierProjector.gd")

const FIFTH_MEMBER := "Morrison Branson"


class FakeSceneManager:
	extends Node
	var currentSceneKey := "location"
	var transitioning := false


var failures := 0
var fake_scene_manager = null


func _ready() -> void:
	await get_tree().process_frame
	fake_scene_manager = FakeSceneManager.new()
	fake_scene_manager.name = "SceneManager"
	get_tree().root.add_child(fake_scene_manager)
	_test_preview_contexts_and_targets()
	_test_activation_consumption_stacking_and_projection()
	_test_duration_and_town_reset()
	_test_wild_west_activation_and_persistence()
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


func _test_preview_contexts_and_targets() -> void:
	print("--- Leisure Use preview: contexts, targets and no side effects ---")
	_reset_context()
	_add_supplies({
		"whiskey": 2, "cider": 1, "wagon_tools": 2, "apple": 1,
	})
	_set_wagon_level(2)
	var whiskey_id := _instance_id("whiskey")
	var before_state: Dictionary = Supplies.exportState()
	var before_inventory: Array = Party.inventory.duplicate(true)
	var preview: Dictionary = Supplies.getSupplyUsePreview(whiskey_id, "Walker Langley")
	_check(bool(preview.get("success", false)) and bool(preview.get("requiresTarget", false)), "Whiskey preview succeeds for a selected member")
	_check(preview.get("targetScope", "") == "member" and (preview.get("targets", []) as Array).size() == 5, "Drink includes all five recruited members as targets, including the bench")
	_check(_target_keys(preview).has(FIFTH_MEMBER), "the benched fifth member is a valid target")
	_check(preview.get("effectLines", []) == ["+2 Sand"] and str(preview.get("durationText", "")).contains("1 completed Shootout"), "preview shows the resolved effect and duration")
	_check(Supplies.exportState() == before_state and Party.inventory == before_inventory, "preview never consumes or mutates")

	fake_scene_manager.currentSceneKey = "overworld"
	var overworld: Dictionary = Supplies.getSupplyUsePreview(whiskey_id, "Walker Langley")
	_check(!bool(overworld.get("success", true)) and str(overworld.get("reason", "")) == "overworld", "Overworld disables Leisure with a readable reason")
	_check(bool(Supplies.getSupplyUsePreview(_instance_id("wagon_tools"), "").get("success", false)), "Tools remain usable from the Overworld")
	fake_scene_manager.currentSceneKey = "shootout"
	_check(str(Supplies.getSupplyUsePreview(whiskey_id, "Walker Langley").get("reason", "")) == "shootout", "Shootout disables Leisure")
	_check(str(Supplies.getSupplyUsePreview(_instance_id("wagon_tools"), "").get("reason", "")) == "shootout", "Shootout disables Tools")
	fake_scene_manager.transitioning = true
	fake_scene_manager.currentSceneKey = "location"
	_check(str(Supplies.getSupplyUsePreview(whiskey_id, "Walker Langley").get("reason", "")) == "transitioning", "Scene transition disables Leisure")
	_check(str(Supplies.getSupplyUsePreview(_instance_id("wagon_tools"), "").get("reason", "")) == "transitioning", "Scene transition disables Tools")
	fake_scene_manager.transitioning = false
	Locations.enterTown("Lazysprings")
	var off_trail: Dictionary = Supplies.getSupplyUsePreview(whiskey_id, "Walker Langley")
	_check(!bool(off_trail.get("success", true)) and str(off_trail.get("reason", "")) == "off_trail", "Town/Off-Trail disables Leisure")
	_check(str(Supplies.getSupplyUsePreview(_instance_id("wagon_tools"), "").get("reason", "")) == "off_trail", "Town/Off-Trail disables Tools")
	Locations.startTrail()
	Supplies.trailDepartureId = int(Locations.trailDepartureId)

	var missing: Dictionary = Supplies.getSupplyUsePreview(whiskey_id, "")
	_check(!bool(missing.get("success", true)) and str(missing.get("reason", "")) == "missing_target", "Drinks require an explicit member target")
	var unknown: Dictionary = Supplies.getSupplyUsePreview(whiskey_id, "Nobody Here")
	_check(!bool(unknown.get("success", true)) and str(unknown.get("reason", "")) == "unknown_member", "unknown member target is refused")
	var bench: Dictionary = Supplies.getSupplyUsePreview(whiskey_id, FIFTH_MEMBER)
	_check(bool(bench.get("success", false)) and str(bench.get("selectedTarget", "")) == FIFTH_MEMBER, "the benched member can be selected")
	var apple_preview: Dictionary = Supplies.getSupplyUsePreview(_instance_id("apple"), "Walker Langley")
	_check(!bool(apple_preview.get("success", true)) and str(apple_preview.get("reason", "")) == "wrong_item_type", "Chuck/Camp/other supplies are not Use-dispatched")
	_set_wagon_level(0)
	var tool_undamaged: Dictionary = Supplies.getSupplyUsePreview(_instance_id("wagon_tools"), "")
	_check(!bool(tool_undamaged.get("success", true)) and str(tool_undamaged.get("reason", "")) == "not_damaged", "Tools preview reports an undamaged wagon")
	_set_wagon_level(2)
	var before_failure_state: Dictionary = Supplies.exportState()
	var before_failure_inventory: Array = Party.inventory.duplicate(true)

	var failed_activation: Dictionary = Supplies.activateLeisure(whiskey_id, "whiskey", "")
	_check(!bool(failed_activation.get("ok", true)) and str(failed_activation.get("code", "")) == "missing_target", "activation without a target fails before consuming")
	var failed_mismatch: Dictionary = Supplies.activateLeisure(whiskey_id, "cider", "Walker Langley")
	_check(!bool(failed_mismatch.get("ok", true)) and str(failed_mismatch.get("code", "")) == "definition_mismatch", "definition mismatch fails before consuming")
	var failed_apple: Dictionary = Supplies.activateLeisure(_instance_id("apple"), "apple", "Walker Langley")
	_check(str(failed_apple.get("code", "")) == "wrong_item_type", "non-Leisure supply cannot be activated as Leisure")
	_check(Supplies.exportState() == before_failure_state and Party.inventory == before_failure_inventory, "failed activations consume and mutate nothing")


func _test_activation_consumption_stacking_and_projection() -> void:
	print("\n--- Exact consumption, recast replacement, independent stacking and canonical projection ---")
	_reset_context()
	_add_supplies({
		"whiskey": 2, "cider": 1, "saloon_madam": 1, "bare_ankle": 1,
	})
	var whiskey_id := _instance_id("whiskey")
	var cider_id := _instance_id("cider")
	var walker_before: Dictionary = Party.getFightData("Walker Langley")
	var walker_mods_before: Array = walker_before.get("eventStatModifiers", [])
	var gwyneth_before_mods: Array = Party.getFightData("Gwyneth Remington").get("eventStatModifiers", [])
	var moves_before: Array = walker_before.get("moves", []).duplicate(true)
	var belt_before: Dictionary = Party.getBeltSnapshot("Walker Langley").duplicate(true)
	_check(EventModifierProjectorScript.totalFor(walker_mods_before, "sand") == 0, "baseline Sand has no Supply modifier")

	var whiskey: Dictionary = Supplies.activateLeisure(whiskey_id, "whiskey", "Walker Langley")
	_check(bool(whiskey.get("ok", false)) and str(whiskey.get("sourceId", "")) == "leisure:1", "Whiskey activates with a stable source identity")
	_check(_quantity("whiskey") == 1 and Supplies.activeLeisure.size() == 1, "activation consumes exactly one item instance and creates one buff")
	_check(Supplies.activeLeisure[0].effects == { "sand": 2 } and int(Supplies.activeLeisure[0].remainingShootouts) == 1, "Whiskey snapshots +2 Sand for one completed Shootout")
	var walker_after: Array = Party.getFightData("Walker Langley").get("eventStatModifiers", [])
	_check(_supply_total(walker_after, "sand", "whiskey") == 2, "canonical fight projection applies +2 Sand to the target")
	_check(EventModifierProjectorScript.totalFor(walker_after, "sand") == 2, "EventModifierProjector sees the Leisure Sand modifier")
	_check(_supply_total(Party.getFightData("Gwyneth Remington").get("eventStatModifiers", []), "sand", "whiskey") == 0 and gwyneth_before_mods.size() == Party.getFightData("Gwyneth Remington").get("eventStatModifiers", []).size(), "member-targeted Drink does not leak to another member")
	var sand_row := _row(Party.getCharacterJournalSnapshot(), "Walker Langley", "stats.defense.sand")
	_check(int(sand_row.get("effective", 0)) == int(sand_row.get("base", 0)) + 2, "Journal effective Sand uses the canonical Leisure modifier, got %s" % str(sand_row))

	var cider: Dictionary = Supplies.activateLeisure(cider_id, "cider", "Walker Langley")
	_check(bool(cider.get("ok", false)) and Supplies.activeLeisure.size() == 2 and _quantity("cider") == 0, "a different Drink stacks independently and consumes its stack")
	var walker_stacked: Array = Party.getFightData("Walker Langley").get("eventStatModifiers", [])
	_check(_supply_total(walker_stacked, "sand", "whiskey") == 2 and _supply_total(walker_stacked, "style", "cider") == 2, "Walker carries both Sand and Style modifiers with separate source identities")
	_check(_supply_instance_ids(walker_stacked) == ["leisure:1", "leisure:2"], "independent buffs retain distinct source ids")

	var recast: Dictionary = Supplies.activateLeisure(whiskey_id, "whiskey", "Walker Langley")
	_check(bool(recast.get("ok", false)) and bool(recast.get("replaced", false)) and str(recast.get("sourceId", "")) == "leisure:3", "recasting the same definition/member replaces with a new source id")
	_check(_quantity("whiskey") == 0 and Supplies.activeLeisure.size() == 2, "recast consumes one item and does not duplicate the buff")
	_check(Supplies.activeLeisure.any(func(entry): return str(entry.sourceId) == "leisure:3"), "new Whiskey source id is active")
	_check(!Supplies.exportState().activeLeisure.any(func(entry): return str(entry.sourceId) == "leisure:1"), "replaced Whiskey source identity is gone")
	var walker_recast: Array = Party.getFightData("Walker Langley").get("eventStatModifiers", [])
	_check(_supply_total(walker_recast, "sand", "whiskey") == 2, "recast Whiskey still totals +2 Sand, not +4")
	_check(_supply_total(walker_recast, "style", "cider") == 2, "recast keeps the independent Cider buff")

	var girlie_id := _instance_id("saloon_madam")
	var girlie: Dictionary = Supplies.activateLeisure(girlie_id, "saloon_madam")
	_check(bool(girlie.get("ok", false)) and _quantity("saloon_madam") == 0, "Saloon Madam activates for the party and targets all recruited members")
	_check(str(girlie.get("targetScope", "")) == "party" and str(girlie.get("member", "")) == "", "party Girlie has party scope and no single member key")
	_check(Party.formation.find(FIFTH_MEMBER) < 0 and Party.party.has(FIFTH_MEMBER), "the fifth member is benched yet recruited")
	for memberKey in Party.party.keys():
		var mods: Array = Party.getFightData(str(memberKey)).get("eventStatModifiers", [])
		for familyKey in ["damage.lead.revolver", "damage.lead.rifle", "damage.lead.shotgun"]:
			_check(_supply_total(mods, familyKey, "saloon_madam") == 4, "%s receives +4 %s from Saloon Madam" % [str(memberKey), familyKey])
		_check(_supply_total(mods, "damage.explosive.gunpowder", "saloon_madam") == 0 and _supply_total(mods, "damage.lasso", "saloon_madam") == 0, "%s receives no Explosive or Lasso change" % str(memberKey))
	var bare_ankle: Dictionary = Supplies.activateLeisure(_instance_id("bare_ankle"), "bare_ankle")
	_check(bool(bare_ankle.get("ok", false)), "Bare Ankle activates for the party")
	var walker_girlies: Array = Party.getFightData("Walker Langley").get("eventStatModifiers", [])
	_check(_supply_total(walker_girlies, "damage.lead.rifle", "bare_ankle") == 2 and _supply_total(walker_girlies, "damage.lead.revolver", "bare_ankle") == 0 and _supply_total(walker_girlies, "damage.lead.shotgun", "bare_ankle") == 0, "Bare Ankle only adds Rifle Lead, not other families/Explosive/Lasso")
	_check(_supply_total(walker_girlies, "damage.lead.rifle", "saloon_madam") == 4, "different Girlie definitions stack independently")

	_check(Party.getFightData("Walker Langley").get("moves", []) == moves_before, "Leisure activation never changes Moves")
	_check(Party.getBeltSnapshot("Walker Langley") == belt_before, "Leisure activation never changes belt reservations")
	_check(not Party.getFightData("Walker Langley").get("supplyCylinderModifiers", []).any(func(entry): return str(entry.get("definitionId", "")) == "whiskey"), "Drinks/Girlies do not create a Cylinder layer")


func _test_duration_and_town_reset() -> void:
	print("\n--- Duration and reset ---")
	_reset_context()
	_add_supplies({ "whiskey": 1, "cider": 1 })
	Supplies.activateLeisure(_instance_id("whiskey"), "whiskey", "Walker Langley")
	Supplies.activateLeisure(_instance_id("cider"), "cider", "Gwyneth Remington")
	_check(Supplies.activeLeisure.size() == 2, "two leisure buffs are active before the Shootout")
	Supplies.onShootoutCompleted("act:shootout:1", "victory")
	_check(Supplies.activeLeisure.is_empty(), "one completed Shootout expires one-Shootout Leisure buffs")
	_check(_supply_total(Party.getFightData("Walker Langley").get("eventStatModifiers", []), "sand", "whiskey") == 0, "expired Leisure effects leave canonical projection")
	_check(_quantity("whiskey") == 0 and _quantity("cider") == 0, "consumed-before-buff stacks are not restored on expiry")
	_add_supplies({ "whiskey": 1 })
	Supplies.activateLeisure(_instance_id("whiskey"), "whiskey", "Walker Langley")
	Locations.enterTown("Lazysprings")
	_check(Supplies.activeLeisure.is_empty(), "Town reset clears active Leisure buffs")
	_check(_quantity("whiskey") == 0, "Town reset does not convert or restore consumed supplies")


func _test_wild_west_activation_and_persistence() -> void:
	print("\n--- Wild West activation-time rolls and persistence ---")
	_reset_context()
	_add_supplies({ "wild_west": 3 })
	var west_id := _instance_id("wild_west")
	var activated: Dictionary = Supplies.activateLeisure(west_id, "wild_west", "Walker Langley")
	_check(bool(activated.get("ok", false)), "Wild West activates: %s" % str(activated))
	var entry: Dictionary = Supplies.activeLeisure[0]
	var result: Dictionary = entry.get("cylinderResult", {})
	var rolls = result.get("rolls", null)
	_check(rolls is Array and (rolls as Array).size() >= 2 and (rolls as Array).size() <= 6, "Wild West saves one roll per weapon-length Chamber")
	if rolls is Array:
		var all_in_range := true
		for value in rolls:
			if typeof(value) != TYPE_INT or int(value) < 0 or int(value) > 3:
				all_in_range = false
		_check(all_in_range, "every saved Wild West roll is an integer 0-3 inclusive")
		_check((rolls as Array).size() == _weapon_length("Walker Langley"), "Wild West roll count follows the target's equipped weapon length")
	var modifier_entries: Array = Party.getFightData("Walker Langley").get("supplyCylinderModifiers", [])
	var wild_modifier := {}
	for modifierValue in modifier_entries:
		if modifierValue is Dictionary and str(modifierValue.get("definitionId", "")) == "wild_west":
			wild_modifier = modifierValue
	_check(not wild_modifier.is_empty() and wild_modifier.get("cylinderResult", {}).get("rolls", []) == rolls, "fight projection carries the exact saved Wild West rolls")
	_check(not Party.getFightData("Gwyneth Remington").get("supplyCylinderModifiers", []).any(func(entryValue): return str(entryValue.get("definitionId", "")) == "wild_west"), "Wild West is member-targeted and does not leak to another member")

	var state: Dictionary = Supplies.exportState()
	var saved_rolls: Array = (rolls as Array).duplicate(true)
	Supplies.resetForNewGame()
	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	Supplies.trailDepartureId = int(Locations.trailDepartureId)
	state["trailDepartureId"] = int(Locations.trailDepartureId)
	_check(bool(Supplies.importState(state).get("success", false)), "saved Wild West state imports after Continue")
	_check(Supplies.activeLeisure[0].get("cylinderResult", {}).get("rolls", []) == saved_rolls, "Save/Continue restores the exact Wild West rolls without rerolling")
	_check(Party.getFightData("Walker Langley").get("supplyCylinderModifiers", [])[0].get("cylinderResult", {}).get("rolls", []) == saved_rolls, "restored fight projection keeps the same Wild West rolls")
	var saw_zero := false
	for seed_index in range(1, 60):
		for value in Supplies._roll_wild_west("zero-check:%d" % seed_index, 6):
			if int(value) == 0:
				saw_zero = true
	_check(saw_zero, "Wild West independent rolls include zero")
	var recast: Dictionary = Supplies.activateLeisure(_instance_id("wild_west"), "wild_west", "Walker Langley")
	_check(bool(recast.get("ok", false)) and bool(recast.get("replaced", false)), "recasting Wild West replaces the previous Wild West buff")
	_check(Supplies.activeLeisure.size() == 1, "recast Wild West keeps one layer on the member")


func _weapon_length(memberKey: String) -> int:
	var member: Dictionary = Party.party.get(memberKey, {})
	var equipment: Dictionary = member.get("equipment", {}) if member.get("equipment", {}) is Dictionary else {}
	var weapon: Dictionary = equipment.get("weapon", {}) if equipment.get("weapon", {}) is Dictionary else {}
	var definitionId := str(weapon.get("definitionId", ""))
	var family := str(weapon.get("family", ""))
	var weaponData = preload("res://Data/Items/WeaponData.gd").new()
	var magazines = weaponData.get("magazines")
	var magazine = []
	if magazines is Dictionary:
		if definitionId != "" and magazines.has(definitionId):
			magazine = magazines[definitionId]
		elif family != "" and magazines.has(family):
			magazine = magazines[family]
	return clampi((magazine as Array).size(), 2, 6) if magazine is Array and !(magazine as Array).is_empty() else 4


func _supply_total(modifiers: Array, statKey: String, definitionId: String) -> int:
	var total := 0
	for modifierValue in modifiers:
		if !(modifierValue is Dictionary):
			continue
		var modifier: Dictionary = modifierValue
		if str(modifier.get("definition_id", "")) != definitionId:
			continue
		if str(modifier.get("stat", "")) == statKey:
			total += int(modifier.get("amount", 0))
	return total


func _supply_instance_ids(entries) -> Array:
	var ids := []
	for entryValue in entries:
		if entryValue is Dictionary:
			if entryValue.has("instance_id"):
				ids.append(str(entryValue.get("instance_id", "")))
			elif entryValue.has("sourceId"):
				ids.append(str(entryValue.get("sourceId", "")))
	return ids


func _row(journal: Dictionary, memberKey: String, path: String) -> Dictionary:
	for memberValue in journal.get("members", []):
		if !(memberValue is Dictionary) or str(memberValue.get("key", "")) != memberKey:
			continue
		for rowValue in memberValue.get("statRows", []):
			if rowValue is Dictionary and str(rowValue.get("path", "")) == path:
				return rowValue
	return {}


func _set_wagon_level(level: int) -> void:
	var state: Dictionary = Supplies.exportState()
	state["wagonDamageLevel"] = int(level)
	var result: Dictionary = Supplies.importState(state)
	_check(bool(result.get("success", false)), "wagon fixture import succeeds: %s" % str(result))


func _target_keys(preview: Dictionary) -> Array:
	var keys := []
	for targetValue in preview.get("targets", []):
		if targetValue is Dictionary:
			keys.append(str(targetValue.get("key", "")))
	return keys


func _add_supplies(quantities: Dictionary) -> void:
	var catalog = ItemCatalogScript.new()
	var items := []
	for definitionId in quantities:
		items.append(catalog.makeStackable(str(definitionId), int(quantities[definitionId])))
	var result: Dictionary = Party.addItems(items)
	_check(bool(result.get("success", false)), "supply fixture items are carried: %s" % str(result))


func _quantity(definitionId: String) -> int:
	var total := 0
	for entry in Party.inventory:
		if str(entry.get("definitionId", "")) == definitionId:
			total += int(entry.get("quantity", 0))
	return total


func _instance_id(definitionId: String) -> String:
	for entry in Party.inventory:
		if str(entry.get("definitionId", "")) == definitionId and int(entry.get("quantity", 0)) > 0:
			return str(entry.get("instanceId", ""))
	return ""


func _reset_context() -> void:
	Locations.resetForNewGame()
	Supplies.resetForNewGame()
	Party.resetForNewGame()
	for memberKey in Party.RECRUIT_MEMBERS:
		Party.recruitMember(memberKey)
	Party.setInventoryManagementAllowed(true)
	Party.inventory = []
	Party._nextInstanceNumber = 1
	Party.money = 200
	for memberValue in Party.party.values():
		if memberValue is Dictionary:
			memberValue["beltReservations"] = []
	fake_scene_manager.currentSceneKey = "location"
	fake_scene_manager.transitioning = false
	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	Supplies.trailDepartureId = int(Locations.trailDepartureId)


func _cleanup() -> void:
	if fake_scene_manager != null and is_instance_valid(fake_scene_manager):
		fake_scene_manager.free()
	Locations.resetForNewGame()
	Supplies.resetForNewGame()
	Party.resetForNewGame()
