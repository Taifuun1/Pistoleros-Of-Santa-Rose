extends Node

## Scene-run Phase 4 meal projection validation: cooking-time caps, MxHP before
## journey injury, canonical derived stat paths/resistances, no injury/healing,
## and captured party level not recalculating after level-up.
## Run as TestMealProjection.tscn.

const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const SupplyBalanceScript = preload("res://Data/Supplies/SupplyBalance.gd")
const SupplyRulesScript = preload("res://Globals/SupplyRules.gd")
const EventModifierProjectorScript = preload("res://Shootout/EventModifierProjector.gd")


class FakeSceneManager:
	extends Node
	var currentSceneKey := "overworld"
	var transitioning := false


var failures := 0
var fake_scene_manager = null


func _ready() -> void:
	await get_tree().process_frame
	fake_scene_manager = FakeSceneManager.new()
	fake_scene_manager.name = "SceneManager"
	get_tree().root.add_child(fake_scene_manager)
	_test_level_capture_and_canonical_projection()
	_test_mxhp_before_injury_and_no_healing()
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


func _test_level_capture_and_canonical_projection() -> void:
	print("--- Meal caps, canonical derived stats, and captured cooking level ---")
	_reset_context()
	Party.level = 1
	var catalog = ItemCatalogScript.new()
	Party.addItems([
		catalog.makeStackable("camp", 1),
		catalog.makeStackable("ham", 3),
		catalog.makeStackable("carrot", 2),
		catalog.makeStackable("bread", 4),
		catalog.makeStackable("beans", 4),
		catalog.makeStackable("salt", 2),
		catalog.makeStackable("barley", 2),
		catalog.makeStackable("corn", 1),
	])
	var before_rows := {
		"sixShootin": _row(Party.getCharacterJournalSnapshot(), "Walker Langley", "stats.sixShootin"),
		"taffyin": _row(Party.getCharacterJournalSnapshot(), "Walker Langley", "stats.taffyin"),
		"style": _row(Party.getCharacterJournalSnapshot(), "Walker Langley", "stats.defense.style"),
		"sand": _row(Party.getCharacterJournalSnapshot(), "Walker Langley", "stats.defense.sand"),
		"bleed": _row(Party.getCharacterJournalSnapshot(), "Walker Langley", "stats.resistances.bleed"),
		"poison": _row(Party.getCharacterJournalSnapshot(), "Walker Langley", "stats.resistances.poison"),
	}
	_check(bool(Supplies.startCamp().get("ok", false)), "Camp opens for cooking")
	var selection := [
		{ "definitionId": "ham", "quantity": 3 },
		{ "definitionId": "carrot", "quantity": 2 },
		{ "definitionId": "bread", "quantity": 4 },
		{ "definitionId": "beans", "quantity": 4 },
		{ "definitionId": "salt", "quantity": 2 },
		{ "definitionId": "barley", "quantity": 2 },
		{ "definitionId": "corn", "quantity": 1 },
	]
	var preview: Dictionary = Supplies.previewMeal(selection)
	_check(bool(preview.get("ok", false)) and int(preview.partyLevel) == 1, "preview captures level 1")
	_check(preview.get("targetMemberKeys", []) == ["Walker Langley", "Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"], "preview targets all recruited members, including the bench")
	_check(int(preview.ingredientTotals.mxHp) == 6 and int(preview.cappedTotals.mxHp) == 4, "preview shows uncapped MxHP 6 capped to 4 at level 1")
	_check(int(preview.ingredientTotals.get("resistances.bleed", 0)) == 20 and is_equal_approx(float(preview.effects.get("resistances.bleed", 0.0)), 0.1), "Bleed totals cap at 10 percentage points then normalize to 0.1")
	_check((preview.get("duration", {}) as Dictionary) == { "tiles": 100, "shootouts": 4 }, "preview reports both duration limits")
	var cook: Dictionary = Supplies.cookMeal(selection)
	_check(bool(cook.get("ok", false)) and str(cook.get("definitionId", "")) == "camp", "cookMeal commits: %s" % str(cook))
	_check(int(cook.get("partyLevel", 0)) == 1 and Supplies.activeMeal.get("partyLevel", 0) == 1, "cooking captures level 1 in active state")
	_check(cook.get("effects", {}) == {
		"mxHp": 4, "sixShootin": 2, "highTailin": 0, "taffyin": 2,
		"style": 2, "sand": 2, "resistances.bleed": 0.1, "resistances.poison": 0.1,
	}, "cooked meal stores capped normalized effects, got %s" % str(cook.get("effects", {})))
	_check(cook.get("targetMemberKeys", []) == preview.get("targetMemberKeys", []), "cooked meal snapshots all recruited member keys")
	_check(int(Supplies.activeMeal.remainingTiles) == 100 and int(Supplies.activeMeal.remainingShootouts) == 4, "cooked meal starts with both duration counters")
	_check(_quantity("ham") == 0 and _quantity("carrot") == 0 and _quantity("bread") == 0 and _quantity("beans") == 0 and _quantity("salt") == 0 and _quantity("barley") == 0 and _quantity("corn") == 0, "cook consumes the exact selected ingredient stacks")
	_check(Supplies.getCampAvailability().reason == "camp_in_progress" or Supplies.getCampAvailability().reason == "active_meal", "a cooked meal/camp flow blocks another camp")

	# Canonical derived paths and resistance projection for both active members.
	for memberKey in ["Walker Langley", "Morrison Branson"]:
		var sheet: Dictionary = Party.getCharacterJournalSnapshot()
		var six_row := _row(sheet, memberKey, "stats.sixShootin")
		var taffy_row := _row(sheet, memberKey, "stats.taffyin")
		var style_row := _row(sheet, memberKey, "stats.defense.style")
		var sand_row := _row(sheet, memberKey, "stats.defense.sand")
		var bleed_row := _row(sheet, memberKey, "stats.resistances.bleed")
		var poison_row := _row(sheet, memberKey, "stats.resistances.poison")
		_check(int(six_row.effective) == int(six_row.base) + 2, "%s Six Shootin' uses the canonical meal modifier" % memberKey)
		_check(int(taffy_row.effective) == int(taffy_row.base) + 2, "%s Taffyin' uses the canonical meal modifier" % memberKey)
		_check(int(sand_row.effective) == int(sand_row.base) + 2, "%s Sand uses the canonical meal modifier" % memberKey)
		_check(int(style_row.effective) == int(style_row.base) + 2 + (int(sand_row.base) * 0) + (int(taffy_row.effective) / 2 - int(taffy_row.base) / 2), "%s Style follows the canonical Taffyin'/Style derivation" % memberKey)
		_check(is_equal_approx(float(bleed_row.effective), float(bleed_row.base) + 0.1), "%s Bleed resistance adds normalized 0.10" % memberKey)
		_check(is_equal_approx(float(poison_row.effective), float(poison_row.base) + 0.1), "%s Poison resistance adds normalized 0.10" % memberKey)
		var fight_data: Dictionary = Party.getFightData(memberKey)
		var modifiers: Array = fight_data.get("eventStatModifiers", [])
		_check(EventModifierProjectorScript.totalFor(modifiers, "mxHp") == 4 and EventModifierProjectorScript.totalFor(modifiers, "sixShootin") == 2 and EventModifierProjectorScript.totalFor(modifiers, "taffyin") == 2, "%s fight projection carries Meal MxHP/Six/Taffyin" % memberKey)
		_check(EventModifierProjectorScript.totalFor(modifiers, "style") == 2 and EventModifierProjectorScript.totalFor(modifiers, "sand") == 2, "%s fight projection carries Meal Style/Sand" % memberKey)
		_check(is_equal_approx(float(fight_data.stats.resistances.bleed), float(bleed_row.base) + 0.1) and is_equal_approx(float(fight_data.stats.resistances.poison), float(poison_row.base) + 0.1), "%s fight resistances include Meal normalized values" % memberKey)

	# Level-up after cooking does not recalculate the active meal.
	Party.level = 4
	_check(int(Supplies.activeMeal.partyLevel) == 1 and Supplies.activeMeal.effects == cook.effects, "level-up leaves the active meal at its captured level/effects")
	var after_levelup: Array = Party.getFightData("Walker Langley").get("eventStatModifiers", [])
	_check(EventModifierProjectorScript.totalFor(after_levelup, "mxHp") == 4, "active meal MxHP stays at the level-1 cap after level-up")
	var level4_preview: Dictionary = Supplies.previewMeal(selection)
	_check(int(level4_preview.partyLevel) == 4 and int(level4_preview.cappedTotals.mxHp) == mini(int(level4_preview.ingredientTotals.mxHp), int(level4_preview.caps.mxHp)) and int(level4_preview.cappedTotals.mxHp) == 6, "a fresh preview uses the current level-4 caps (6 uncapped below the 16 cap)")
	var caps4: Dictionary = SupplyBalanceScript.mealCapsForLevel(4)
	_check(caps4.mxHp == 16 and caps4.sixShootin == 8 and caps4["resistances.bleed"] == 46, "later-level cap formula remains extended")


func _test_mxhp_before_injury_and_no_healing() -> void:
	print("\n--- Meal MxHP before journey injury; no injury recovery ---")
	_reset_context()
	Party.level = 1
	var catalog = ItemCatalogScript.new()
	Party.addItems([
		catalog.makeStackable("camp", 2),
		catalog.makeStackable("ham", 2),
	])
	var walker: Dictionary = Party.party["Walker Langley"]
	walker["injuryDamage"] = 8
	walker["injuryRate"] = 4
	var stats_before: Dictionary = Party._calculateStats(walker)
	var base_max_before := int(stats_before.get("baseMaxHp", 0))
	var penalty_before := int(stats_before.get("injuryPenalty", 0))
	var hp_before := int(walker.get("hp", 0))
	_check(bool(Supplies.startCamp().get("ok", false)), "Camp opens for the injury-ordering meal")
	var cook: Dictionary = Supplies.cookMeal([{ "definitionId": "ham", "quantity": 2 }])
	_check(bool(cook.get("ok", false)) and int(cook.effects.mxHp) == 4, "Ham x2 grants capped +4 MxHP at level 1")
	_check(int(walker.get("injuryDamage", 0)) == 8 and int(walker.get("injuryRate", 0)) == 4, "cooking never reduces or heals journey injury")
	var effective_expected := maxi(1, base_max_before + 4 - penalty_before)
	_check(Party.effectiveMaxHp(walker) == effective_expected, "effective MxHP is base + Meal MxHP - journey penalty, got %d expected %d" % [Party.effectiveMaxHp(walker), effective_expected])
	_check(int(walker.get("hp", 0)) == effective_expected, "current HP follows the new effective MxHP (%d) without healing injury" % effective_expected)
	var journal_row := _row(Party.getCharacterJournalSnapshot(), "Walker Langley", "mxHp")
	_check(int(journal_row.get("effective", 0)) == effective_expected, "Journal MxHP applies Meal before the injury penalty")
	var fight_data: Dictionary = Party.getFightData("Walker Langley")
	_check(int(fight_data.get("journeyInjuryPenalty", -1)) == penalty_before, "fight penalty stays unchanged by the Meal")
	_check(EventModifierProjectorScript.totalFor(fight_data.get("eventStatModifiers", []), "mxHp") == 4, "fight MxHP modifier carries the Meal amount")
	_check(int(walker.get("injuryDamage", 0)) == 8 and _quantity("camp") == 1, "no standalone recovery or extra Camp consumption occurred")


func _quantity(definitionId: String) -> int:
	var total := 0
	for entry in Party.inventory:
		if str(entry.get("definitionId", "")) == definitionId:
			total += int(entry.get("quantity", 0))
	return total


func _row(journal: Dictionary, memberKey: String, path: String) -> Dictionary:
	for memberValue in journal.get("members", []):
		if !(memberValue is Dictionary) or str(memberValue.get("key", "")) != memberKey:
			continue
		for rowValue in memberValue.get("statRows", []):
			if rowValue is Dictionary and str(rowValue.get("path", "")) == path:
				return rowValue
	return {}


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
	Party.level = 1
	for memberValue in Party.party.values():
		if memberValue is Dictionary:
			memberValue["beltReservations"] = []
			memberValue["injuryDamage"] = 0
	fake_scene_manager.currentSceneKey = "overworld"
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
