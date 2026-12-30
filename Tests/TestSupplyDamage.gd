extends Node

## Scene-run Phase 2 damage/wagon/projection validation: zero-Prog starvation,
## Kilter damage and repair, wagon stat/MxHP/speed projection, and Tools rules.
## Run as TestSupplyDamage.tscn.

const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const SupplyRulesScript = preload("res://Globals/SupplyRules.gd")
const EventModifierProjectorScript = preload("res://Shootout/EventModifierProjector.gd")


class FakeSceneManager:
	extends Node
	var currentSceneKey := "shootout"
	var transitioning := false


var failures := 0


func _ready() -> void:
	await get_tree().process_frame
	_test_starvation()
	_test_kilter_damage_and_parts()
	_test_wagon_projection()
	_test_tools_and_repair()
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


func _test_starvation() -> void:
	print("--- Zero-Prog starvation: 2 x each member's injuryRate ---")
	_reset_on_trail()
	var rates := {}
	var before := {}
	for key in Party.party.keys():
		var member: Dictionary = Party.party[key]
		rates[key] = maxi(1, int(member.get("injuryRate", 4)))
		before[key] = int(member.get("injuryDamage", 0))
	var floor_member := str(Party.party.keys()[0])
	Party.party[floor_member]["injuryDamage"] = 100000
	before[floor_member] = 100000
	var success: Dictionary = _find_success("prog", "starve")
	_check(bool(success.get("ok", false)), "a successful empty-Prog trigger resolves")
	_check(str(success.get("penalty", "")) == "prog_starvation", "empty Prog reports the starvation penalty")
	for key in Party.party.keys():
		var member: Dictionary = Party.party[key]
		var expected_delta := 2 * int(rates[key])
		var actual_delta := int(member.get("injuryDamage", 0)) - int(before[key])
		_check(actual_delta == expected_delta, "member %s receives 2 x injuryRate (%d) raw injury, got %d" % [str(key), expected_delta, actual_delta])
	_check(Party.effectiveMaxHp(Party.party[floor_member]) == 1, "effective MxHP remains floored at 1 after starvation")
	_check(int(Party.party[floor_member].get("hp", 0)) == 1, "current HP mirrors the MxHP floor outside Shootouts")

	var settled_before := int(success.get("triggered", false))
	_check(settled_before, "the successful trigger is recorded")
	var injury_snapshot := _injury_snapshot()
	var replay: Dictionary = Supplies.consumeForTrigger("prog", str(success.get("triggerId", "")))
	_check(str(replay.get("code", "")) == "already_settled" and _injury_snapshot() == injury_snapshot, "replaying the same starvation trigger applies no further injury")

	_reset_on_trail()
	var miss_before := _injury_snapshot()
	var miss: Dictionary = _find_miss("prog", "miss")
	_check(not miss.is_empty() and str(miss.get("penalty", "x")) == "" and _injury_snapshot() == miss_before, "a failed Prog roll applies no starvation penalty")
	var miss_replay: Dictionary = Supplies.consumeForTrigger("prog", str(miss.get("triggerId", "")))
	_check(str(miss_replay.get("code", "")) == "already_settled" and _injury_snapshot() == miss_before, "a failed roll also settles once and cannot reroll")

	_reset_on_trail()
	var fettle_before := _injury_snapshot()
	var fettle_success: Dictionary = _find_success("fettle", "fettle_empty")
	_check(bool(fettle_success.get("ok", false)) and str(fettle_success.get("penalty", "x")) == "" and _injury_snapshot() == fettle_before, "empty Fettle has no starvation or other penalty")

	_reset_on_trail()
	var off_before := _injury_snapshot()
	Locations.enterTown("Lazysprings")
	var off_result: Dictionary = Supplies.consumeForTrigger("prog", "prog:off:0")
	_check(!bool(off_result.get("ok", true)) and str(off_result.get("code", "")) == "off_trail" and _injury_snapshot() == off_before, "Off-Trail Prog triggers are refused before any injury")


func _test_kilter_damage_and_parts() -> void:
	print("\n--- Kilter damage 0-3, Parts consumption, and Busted clamp ---")
	_reset_on_trail()
	var wagon_events := [0]
	var on_wagon = func(_level: int) -> void: wagon_events[0] += 1
	Supplies.wagonChanged.connect(on_wagon)
	for expected_level in [1, 2, 3]:
		var success: Dictionary = _find_success("kilter", "damage_%d" % expected_level)
		_check(bool(success.get("ok", false)) and str(success.get("penalty", "")) == "kilter_damage", "empty Kilter reports damage at step %d" % expected_level)
		_check(int(Supplies.wagonDamageLevel) == expected_level, "Kilter damage advances to %d" % expected_level)
	_check(wagon_events[0] == 3, "each Kilter damage level emits one wagon change, got %d" % wagon_events[0])
	var capped: Dictionary = _find_success("kilter", "damage_cap")
	_check(bool(capped.get("ok", false)) and int(Supplies.wagonDamageLevel) == 3 and wagon_events[0] == 3, "Busted clamps at level 3 without another wagon signal")
	_check(str(Supplies.onShootoutCompleted("", "victory").get("code", "")) == "invalid_result", "empty result id guard still works")
	Supplies.wagonChanged.disconnect(on_wagon)

	_reset_on_trail()
	var catalog = ItemCatalogScript.new()
	Party.addItems([catalog.makeStackable("wagon_parts", 3)])
	var parts_before := _quantity("wagon_parts")
	var covered: Dictionary = _find_success("kilter", "covered")
	var parts_after := _quantity("wagon_parts")
	_check(bool(covered.get("ok", false)) and int(Supplies.wagonDamageLevel) == 0, "Parts cover the Kilter trigger so the wagon takes no damage")
	_check(parts_before - parts_after >= 1 and parts_before - parts_after <= 2, "covered Kilter consumes 1-2 Parts, got %d" % (parts_before - parts_after))
	var consumed: Array = covered.get("consumed", [])
	_check(!consumed.is_empty() and str(consumed[0].get("definitionId", "")) == "wagon_parts", "covered Kilter reports the consumed Parts definition")


func _test_wagon_projection() -> void:
	print("\n--- Wagon tier projection: base stats/MxHP, Style/Sand and speed floor ---")
	_reset_on_trail()
	var walker: Dictionary = Party.party["Walker Langley"]
	var baseline_mxhp: int = Party.effectiveMaxHp(walker)
	var expected_speeds := [1.0, 0.95, 0.85, 0.85]
	for level in range(0, 4):
		_set_wagon_level(level)
		_check(is_equal_approx(Supplies.getSpeedMultiplier(), float(expected_speeds[level])), "wagon level %d effective speed multiplier is %.2f" % [level, float(expected_speeds[level])])
	_check(is_equal_approx(float(SupplyRulesScript.wagonEffects(3).get("effectiveSpeedMultiplier", 0.0)), 0.85), "Busted raw 75% speed is floored to 85%")

	_set_wagon_level(2)
	var level2_mxhp: int = Party.effectiveMaxHp(walker)
	_check(level2_mxhp == maxi(1, baseline_mxhp - 4), "Rattling applies -4 MxHP before journey injury, got %d from %d" % [level2_mxhp, baseline_mxhp])
	Party.reconcileHpToEffectiveMax()
	_check(int(walker.get("hp", 0)) == level2_mxhp, "current HP reconciles to the wagon-reduced effective MxHP")
	var fight_data: Dictionary = Party.getFightData("Walker Langley")
	var modifiers: Array = fight_data.get("eventStatModifiers", [])
	_check(EventModifierProjectorScript.totalFor(modifiers, "mxHp") == -4, "fight projection applies wagon -4 MxHP")
	_check(EventModifierProjectorScript.totalFor(modifiers, "sixShootin") == -4 and EventModifierProjectorScript.totalFor(modifiers, "highTailin") == -4 and EventModifierProjectorScript.totalFor(modifiers, "taffyin") == -4, "fight projection applies wagon -4 to the three core stats")
	_check(EventModifierProjectorScript.totalFor(modifiers, "style") == -6 and EventModifierProjectorScript.totalFor(modifiers, "sand") == -6, "fight projection applies wagon -6 Style/Sand")
	_check(EventModifierProjectorScript.totalFor(modifiers, "damage.lead.revolver") == 0 and EventModifierProjectorScript.totalFor(modifiers, "damage.explosive.gunpowder") == 0, "wagon effects never modify derived Lead or Explosive damage")
	var wagon_entries := modifiers.filter(func(entry): return str(entry.get("definition_id", "")) == "supply_wagon")
	_check(wagon_entries.size() == 6, "wagon contributes exactly its six canonical stat entries, got %d" % wagon_entries.size())

	var journal: Dictionary = Party.getCharacterJournalSnapshot()
	var mxhp_row := _row(journal, "mxHp")
	_check(not mxhp_row.is_empty() and int(mxhp_row.get("effective", 0)) == maxi(1, baseline_mxhp - 4), "Journal effective MxHP includes the wagon tier")
	var style_row := _row(journal, "stats.defense.style")
	_check(not style_row.is_empty() and int(style_row.get("effective", 0)) < int(style_row.get("base", 0)), "Journal Style reflects the wagon base-stage modifiers")
	_set_wagon_level(0)


func _test_tools_and_repair() -> void:
	print("\n--- Tools: one level per Tool, context restrictions, never automatic ---")
	_reset_on_trail()
	var catalog = ItemCatalogScript.new()
	Party.addItems([catalog.makeStackable("wagon_tools", 2)])
	var tool_id := _instance_id("wagon_tools")
	_set_wagon_level(2)
	var events := [0]
	var on_wagon = func(_level: int) -> void: events[0] += 1
	Supplies.wagonChanged.connect(on_wagon)
	var repair: Dictionary = Supplies.repairWithTool(tool_id)
	_check(bool(repair.get("ok", false)) and int(Supplies.wagonDamageLevel) == 1 and int(repair.get("fromLevel", -1)) == 2 and int(repair.get("toLevel", -1)) == 1, "one Tool repairs Rattling to Road-worn")
	_check(_quantity("wagon_tools") == 1 and events[0] == 1, "repair consumes exactly one Tool and emits one wagon change")
	var second: Dictionary = Supplies.repairWithTool(tool_id)
	_check(bool(second.get("ok", false)) and int(Supplies.wagonDamageLevel) == 0 and _quantity("wagon_tools") == 0, "the second Tool repairs Road-worn to Undamaged")
	var spent: Dictionary = Supplies.repairWithTool(tool_id)
	_check(!bool(spent.get("ok", true)) and str(spent.get("code", "")) == "no_tools", "repair without carried Tools is rejected")
	Supplies.wagonChanged.disconnect(on_wagon)

	_reset_on_trail()
	Party.addItems([catalog.makeStackable("wagon_tools", 1)])
	var undamaged_id := _instance_id("wagon_tools")
	var undamaged: Dictionary = Supplies.repairWithTool(undamaged_id)
	_check(!bool(undamaged.get("ok", true)) and str(undamaged.get("code", "")) == "not_damaged" and _quantity("wagon_tools") == 1, "Undamaged wagon refuses repair without consuming the Tool")

	_set_wagon_level(2)
	Locations.enterTown("Lazysprings")
	var off_trail: Dictionary = Supplies.repairWithTool(undamaged_id)
	_check(!bool(off_trail.get("ok", true)) and str(off_trail.get("code", "")) == "off_trail" and _quantity("wagon_tools") == 1, "Off-Trail repair is rejected without consuming the Tool")

	_reset_on_trail()
	Party.addItems([catalog.makeStackable("wagon_tools", 1)])
	_set_wagon_level(2)
	var active_tool_id := _instance_id("wagon_tools")
	var fake_manager = FakeSceneManager.new()
	fake_manager.name = "SceneManager"
	get_tree().root.add_child(fake_manager)
	var context_repair: Dictionary = Supplies.repairWithTool(active_tool_id)
	_check(!bool(context_repair.get("ok", true)) and str(context_repair.get("code", "")) == "shootout" and _quantity("wagon_tools") == 1, "repair is rejected in Shootout/other contexts without consuming the Tool")
	fake_manager.free()
	get_tree().paused = true
	var paused_repair: Dictionary = Supplies.repairWithTool(active_tool_id)
	get_tree().paused = false
	_check(bool(paused_repair.get("ok", false)) and int(Supplies.wagonDamageLevel) == 1 and _quantity("wagon_tools") == 0, "Journal pause does not block On-Trail repair in an allowed Location")

	_reset_on_trail()
	Party.addItems([catalog.makeStackable("wagon_tools", 2)])
	var auto_success: Dictionary = _find_success("kilter", "tools_auto")
	_check(bool(auto_success.get("ok", false)) and int(Supplies.wagonDamageLevel) == 1 and _quantity("wagon_tools") == 2, "Tools are never automatically consumed by Kilter triggers")
	var repaired_now: Dictionary = Supplies.repairWithTool(_instance_id("wagon_tools"))
	_check(bool(repaired_now.get("ok", false)) and int(Supplies.wagonDamageLevel) == 0 and _quantity("wagon_tools") == 1, "Tools remain available for deliberate repair after the trigger")


func _set_wagon_level(level: int) -> void:
	var state: Dictionary = Supplies.canonicalState(int(Locations.trailDepartureId))
	state["wagonDamageLevel"] = int(level)
	var result: Dictionary = Supplies.importState(state)
	_check(bool(result.get("success", false)), "wagon fixture import succeeds for level %d: %s" % [level, str(result)])
	Party.reconcileHpToEffectiveMax()


func _find_success(track: String, prefix: String) -> Dictionary:
	for index in range(1, 500):
		var trigger_id := "test:%s:%s:%d" % [track, prefix, index]
		var result: Dictionary = Supplies.consumeForTrigger(track, trigger_id)
		if bool(result.get("ok", false)) and bool(result.get("triggered", false)):
			result["triggerId"] = trigger_id
			return result
	return {}


func _find_miss(track: String, prefix: String) -> Dictionary:
	for index in range(1, 500):
		var trigger_id := "test:%s:%s:%d" % [track, prefix, index]
		var result: Dictionary = Supplies.consumeForTrigger(track, trigger_id)
		if bool(result.get("ok", false)) and !bool(result.get("triggered", true)):
			result["triggerId"] = trigger_id
			return result
	return {}


func _injury_snapshot() -> Dictionary:
	var result := {}
	for key in Party.party.keys():
		var member: Dictionary = Party.party[key]
		result[str(key)] = {
			"injury": int(member.get("injuryDamage", 0)),
			"hp": int(member.get("hp", 0)),
		}
	return result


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


func _row(journal: Dictionary, path: String) -> Dictionary:
	for memberValue in journal.get("members", []):
		if !(memberValue is Dictionary) or str(memberValue.get("key", "")) != "Walker Langley":
			continue
		for rowValue in memberValue.get("statRows", []):
			if rowValue is Dictionary and str(rowValue.get("path", "")) == path:
				return rowValue
	return {}


func _reset_on_trail() -> void:
	Locations.resetForNewGame()
	Supplies.resetForNewGame()
	Party.resetForNewGame()
	Party.inventory = []
	Party._nextInstanceNumber = 1
	for memberValue in Party.party.values():
		if memberValue is Dictionary:
			memberValue["beltReservations"] = []
	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	Supplies.trailDepartureId = int(Locations.trailDepartureId)


func _cleanup() -> void:
	var fake = get_tree().root.get_node_or_null("SceneManager")
	if fake != null and fake is FakeSceneManager:
		fake.queue_free()
	Locations.resetForNewGame()
	Supplies.resetForNewGame()
	Party.resetForNewGame()
