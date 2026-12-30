extends SceneTree

## Headless Phase 3 Cigarette Cylinder layer validation: every Cigarette effect,
## quality floor composition, parity/index math, numeric clamp, special-Chamber
## safety, persisted Wild West rolls including zero, and separation from the
## ordinary replacement modifier.
## Run with: godot --headless --script res://Tests/TestSupplyCylinders.gd

const CylinderManagerScript = preload("res://Shootout/ShootoutCylinderManager.gd")


class FakeActor:
	extends Node
	var stats := { "cylinderPatterns": [] }
	var characterClass = null
	var characterMagazine = null
	var weapon := { "type": "lead", "weapon": "revolver", "definitionId": "test_revolver" }
	var supplyCylinderModifiers: Array = []
	var rodeo = null


class FakeRodeoManager:
	extends RefCounted
	var floor_value := 0

	func getHitQualityFloor(_actor) -> int:
		return floor_value


class FakeShootout:
	extends Node
	var classesData := {}
	var movesData := {}
	var rodeoManager = null
	var actors := {}

	func getActor(actorName: String):
		return actors.get(actorName, null)


var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_every_cigarette()
	_test_quality_floor_composition()
	_test_ordinary_modifier_separation()
	print("")
	if failures == 0:
		print("ALL CHECKS PASSED")
	else:
		print("%d CHECK(S) FAILED" % failures)
	quit(failures)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)


func _modifier(cylinder: Dictionary, rolls: Array = []) -> Dictionary:
	return {
		"sourceId": "supply_test",
		"definitionId": "test_cigarette",
		"cylinder": cylinder.duplicate(true),
		"cylinderResult": { "rolls": rolls.duplicate() } if !rolls.is_empty() else {},
	}


func _build(chambers: Array, modifiers: Array) -> Array:
	var weapon_magazine := chambers.duplicate()
	return CylinderManagerScript.buildCylinder(weapon_magazine, [], [], [], null, modifiers)


func _test_every_cigarette() -> void:
	print("--- Every Cigarette effect ---")
	var church_mod := [_modifier({ "kind": "quality_floor", "floor": 1, "numericOnly": true })]
	_check(_build([0, 0, 3], church_mod) == [0, 0, 3], "Church Goers keeps the base numerics; its floor is read at hit quality")
	var special_church := _build(["reload", 0, "jammed"], church_mod)
	_check(special_church == ["reload", 0, "jammed"], "Church Goers leaves Reload/Jammed untouched")

	var gold_mod := [_modifier({ "kind": "parity_shift", "parity": "even", "amount": 2, "numericOnly": true })]
	_check(_build([0, 0, 0], gold_mod) == [0, 2, 0], "Gold Rush adds +2 to even positions (2, 4, 6)")
	_check(_build([0, 0, 0, 0, 0, 0], gold_mod) == [0, 2, 0, 2, 0, 2], "Gold Rush hits even positions on a six-slot Cylinder")
	_check(_build([3, 3, 3], gold_mod) == [3, 3, 3], "Gold Rush clamps numeric Chambers to 3")
	_check(_build(["reload", 0, 0], gold_mod) == ["reload", 2, 0], "Gold Rush leaves special Chambers unchanged")

	var good_mod := [_modifier({ "kind": "parity_shift", "parity": "odd", "amount": 2, "numericOnly": true })]
	_check(_build([0, 0, 0], good_mod) == [2, 0, 2], "Good Samaritan adds +2 to odd positions (1, 3, 5)")
	_check(_build([0, 0, 0, 0, 0, 0], good_mod) == [2, 0, 2, 0, 2, 0], "Good Samaritan hits odd positions on a six-slot Cylinder")
	_check(_build([3, 3, 3], good_mod) == [3, 3, 3], "Good Samaritan clamps numeric Chambers to 3")
	_check(_build(["jammed", 0, 0], good_mod) == ["jammed", 0, 2], "Good Samaritan leaves special Chambers unchanged")

	_check(_build([0, 0, 0], gold_mod + good_mod) == [2, 2, 2], "Gold Rush and Good Samaritan stack independently across parities")

	var virginio_mod := [_modifier({
		"kind": "indexed_shift",
		"shifts": [{ "index": 1, "amount": 3 }, { "index": 2, "amount": -3 }],
		"numericOnly": true,
	})]
	_check(_build([0, 0, 0], virginio_mod + gold_mod) == [3, 0, 0], "Virginio then Gold Rush sums shifts and clamps once")
	_check(_build([0, 0, 0], gold_mod + virginio_mod) == [3, 0, 0], "Gold Rush then Virginio produces the same order-independent result")
	_check(_build([0, 0, 0], virginio_mod) == [3, 0, 0], "Virginio adds +3 to the first numeric Chamber and -3 to the second")
	_check(_build([1, 1, 1], virginio_mod) == [3, 0, 1], "Virginio clamps the first/+3 and second/-3 results to 0-3")
	_check(_build(["reload", 0, 0], virginio_mod) == ["reload", 3, 0], "Virginio shifts the first/second numeric Chambers around a leading Reload")
	_check(_build(["jammed", "reload", 1], virginio_mod) == ["jammed", "reload", 3], "Virginio leaves special Chambers untouched and shifts the remaining numeric Chamber")
	_check(_build([3, 3, 3], virginio_mod) == [3, 0, 3], "Virginio applies its negative shift inside the numeric clamp")

	var wild_mod := [_modifier({
		"kind": "numeric_roll", "min": 0, "max": 3,
		"independent": true, "persist": true, "numericOnly": true,
	}, [0, 3, 1])]
	_check(_build([2, 2, 2], wild_mod) == [0, 3, 1], "Wild West uses its saved independent per-Chamber rolls, including zero")
	_check(_build(["reload", 2, 2], wild_mod) == ["reload", 3, 1], "Wild West leaves special Chambers unchanged while applying numeric rolls")
	_check(_build([2, 2, 2], wild_mod) == [0, 3, 1], "Wild West rolls are never rerolled on repeated rebuilds")
	var wild_gold_mod := [_modifier({
		"kind": "numeric_roll", "min": 0, "max": 3,
		"independent": true, "persist": true, "numericOnly": true,
	}, [0, 0, 1])]
	_check(_build([2, 2, 2], wild_gold_mod + gold_mod) == _build([2, 2, 2], gold_mod + wild_gold_mod), "Wild West replacement and additive Cigarette shifts combine independently of layer order")


func _test_quality_floor_composition() -> void:
	print("\n--- Church Goers combined with Natural Gunslinger ---")
	var fake = FakeShootout.new()
	var rodeo = FakeRodeoManager.new()
	rodeo.floor_value = 2
	fake.rodeoManager = rodeo
	var manager = CylinderManagerScript.new()
	manager.shootout = fake
	manager.weaponMagazines = { "test_revolver": [0, 0, 3] }
	var actor = FakeActor.new()
	actor.name = "Smoker"
	actor.supplyCylinderModifiers = [_modifier({ "kind": "quality_floor", "floor": 1, "numericOnly": true })]
	fake.actors[actor.name] = actor
	manager.registerActor(actor)
	_check(manager.getHitQualityFloor("Smoker") == 2, "Church Goers floor 1 combines with Natural Gunslinger floor 2 via maximum")
	manager.cylinders["Smoker"].chamberIndex = 0
	_check(manager.hitQuality("Smoker") == 2, "highest floor raises a Miss Chamber to Hit")
	manager.cylinders["Smoker"].chamberIndex = 2
	_check(manager.hitQuality("Smoker") == 3, "a higher rolled Chamber is not lowered by the floor")
	var special_actor = FakeActor.new()
	special_actor.name = "SpecialSmoker"
	special_actor.supplyCylinderModifiers = [_modifier({ "kind": "quality_floor", "floor": 1, "numericOnly": true })]
	fake.actors[special_actor.name] = special_actor
	manager.weaponMagazines["test_revolver"] = ["reload", 0, "jammed"]
	manager.registerActor(special_actor)
	manager.cylinders["SpecialSmoker"].chamberIndex = 0
	_check(manager.hitQuality("SpecialSmoker") == "reload", "quality floor never overrides Reload")
	manager.cylinders["SpecialSmoker"].chamberIndex = 2
	_check(manager.hitQuality("SpecialSmoker") == "jammed", "quality floor never overrides Jammed")
	manager.cylinders["SpecialSmoker"].chamberIndex = 1
	_check(manager.hitQuality("SpecialSmoker") == 2, "numeric Chamber still receives the highest floor")
	rodeo.floor_value = 0
	_check(manager.getHitQualityFloor("Smoker") == 1, "Church Goers floor applies without Natural Gunslinger")
	fake.free()
	actor.free()
	special_actor.free()


func _test_ordinary_modifier_separation() -> void:
	print("\n--- Separate Supply layer survives ordinary modifier replacement ---")
	var fake = FakeShootout.new()
	var manager = CylinderManagerScript.new()
	manager.shootout = fake
	manager.weaponMagazines = { "test_revolver": [0, 0, 0] }
	var actor = FakeActor.new()
	actor.name = "LayerActor"
	actor.supplyCylinderModifiers = [_modifier({ "kind": "parity_shift", "parity": "even", "amount": 2, "numericOnly": true })]
	fake.actors[actor.name] = actor
	manager.registerActor(actor)
	_check(manager.getCylinder(actor.name) == [0, 2, 0], "Gold Rush layer starts applied")
	manager.applyCylinderModifier(actor.name, { "chambers": "all", "amount": 1 })
	_check(manager.getCylinder(actor.name) == [1, 3, 1], "ordinary modifier adds to base before the Supply layer")
	manager.applyCylinderModifier(actor.name, { "chambers": "all", "amount": 0 })
	_check(manager.getCylinder(actor.name) == [0, 2, 0], "replacing the ordinary modifier never erases the Supply layer")
	manager.clearCylinderModifier(actor.name)
	_check(manager.getCylinder(actor.name) == [0, 2, 0], "clearing the ordinary modifier never erases the Supply layer")

	var wild_actor = FakeActor.new()
	wild_actor.name = "WildLayerActor"
	wild_actor.supplyCylinderModifiers = [_modifier({
		"kind": "numeric_roll", "min": 0, "max": 3,
		"independent": true, "persist": true, "numericOnly": true,
	}, [0, 3, 1])]
	fake.actors[wild_actor.name] = wild_actor
	manager.registerActor(wild_actor)
	manager.applyCylinderModifier(wild_actor.name, { "chambers": "all", "amount": 2 })
	_check(manager.getCylinder(wild_actor.name) == [0, 3, 1], "ordinary modifier replacement cannot reroll or overwrite persisted Wild West rolls")
	manager.clearCylinderModifier(wild_actor.name)
	_check(manager.getCylinder(wild_actor.name) == [0, 3, 1], "cleared ordinary modifier keeps the same persisted Wild West rolls")
	fake.free()
	actor.free()
	wild_actor.free()
