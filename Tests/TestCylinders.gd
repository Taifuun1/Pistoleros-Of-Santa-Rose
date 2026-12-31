extends SceneTree

## Headless validation for the Cylinder system (Docs/System Design/Shootout/Cylinders.md).
## Run with: godot --headless --script res://Tests/TestCylinders.gd

const CylinderManagerScript = preload("res://Shootout/ShootoutCylinderManager.gd")
const ActionResolverScript = preload("res://Shootout/ShootoutActionResolver.gd")
const RodeoManagerScript = preload("res://Shootout/ShootoutRodeoManager.gd")

var failures = 0
var _owned_nodes: Array = []


class FakeActor:
	extends Node2D
	var actorName = ""
	var hp = 30
	var mxHp = 30
	var stats = { "sixShootin": 3, "damage": { "lead": { "revolver": 4 } } }
	var weapon = { "type": "lead", "weapon": "revolver" }
	var characterClass = null
	var characterMagazine = null
	var rodeo = null


class FakeRodeoManager:
	extends RefCounted
	func getStatModifier(_actor, _statName, baseValue):
		return baseValue
	func unregisterActor(_actorName):
		pass


class FakeShootout:
	extends Node2D
	var actors = {}
	var cylinderManager = null
	var rodeoManager = FakeRodeoManager.new()
	var movesData = {}
	var itemsData = {}
	var damageNumbers = []
	func getActor(actorName):
		return actors.get(actorName, null)
	func spawnDamageNumber(label, color, _position):
		damageNumbers.append({ "label": str(label), "color": color })


func _init() -> void:
	call_deferred("_run")


func makeManager(fake) -> RefCounted:
	var manager = CylinderManagerScript.new()
	manager.shootout = fake
	fake.cylinderManager = manager
	return manager


func addActor(fake, actorName: String, characterMagazine, characterClass = null, weaponId := "revolver") -> FakeActor:
	var actor = FakeActor.new()
	actor.name = actorName
	actor.actorName = actorName
	actor.characterMagazine = characterMagazine
	actor.characterClass = characterClass
	actor.weapon = { "type": "lead", "weapon": weaponId }
	_owned_nodes.append(actor)
	fake.actors[actorName] = actor
	return actor


func loadRodeosData() -> Dictionary:
	var data = {}
	for fileName in DirAccess.get_files_at("res://Data/Shootout/Rodeos"):
		if !fileName.ends_with(".gd"):
			continue
		var entry = load("res://Data/Shootout/Rodeos/{fileName}".format({ "fileName": fileName })).new()
		var entryData = entry.get("data")
		if entryData != null:
			data[entryData.name] = entryData
		if entry is Node:
			entry.free()
	return data


func _run() -> void:
	seed(12345)

	print("--- Magazine summing and clamping ---")
	var fake = FakeShootout.new()
	root.add_child(fake)
	_owned_nodes.append(fake)
	var manager = makeManager(fake)
	manager.classesData = { "TestClass": { "name": "TestClass", "magazine": [0, 1, -1] } }
	manager.weaponMagazines = { "revolver": [2, -1, 0] }
	var actor = addActor(fake, "A", [1, 0, 2], "TestClass")
	manager.registerActor(actor)
	_check(manager.getCylinder("A") == [3, 0, 1], "Docs/Combat.md example: [1,0,2]+[0,1,-1]+[2,-1,0] = [3,0,1], got %s" % [manager.getCylinder("A")])

	var manager2 = makeManager(fake)
	manager2.weaponMagazines = { "revolver": [0, 0] }
	var actor2 = addActor(fake, "B", [-3, -5])
	manager2.registerActor(actor2)
	_check(manager2.getCylinder("B") == [0, 0], "negative sums clamp to 0, got %s" % [manager2.getCylinder("B")])

	var manager3 = makeManager(fake)
	var actor3 = addActor(fake, "C", null)
	actor3.weapon = { "type": "melee", "weapon": "scratch" }
	manager3.registerActor(actor3)
	_check(manager3.getCylinder("C") == [2, 2, 2, 2], "no usable weapon Magazine falls back to the default all-Hit cylinder")
	var fallbackWithSources = makeManager(fake)
	fallbackWithSources.classesData = { "TestClass": { "name": "TestClass", "magazine": [1, 1, 1, 1] } }
	var actor3b = addActor(fake, "C2", [1, 1, 1, 1], "TestClass")
	actor3b.weapon = { "type": "melee", "weapon": "scratch" }
	fallbackWithSources.registerActor(actor3b)
	_check(fallbackWithSources.getCylinder("C2") == [2, 2, 2, 2], "class/character data cannot replace the all-Hit fallback when the weapon has no Magazine")

	print("\n--- Weapon Magazine length is authoritative ---")
	var managerLengths = makeManager(fake)
	managerLengths.weaponMagazines = {
		"short_weapon": [1, 0, 0],
		"long_weapon": [0, 1, 0, 0, 0, 0],
	}
	managerLengths.classesData = { "TestClass": { "name": "TestClass", "magazine": [0, 1, -1, 3] } }
	var truncated = addActor(fake, "Truncated", [1, 1, 1, 3], "TestClass")
	truncated.weapon = { "type": "lead", "weapon": "short_weapon" }
	managerLengths.registerActor(truncated)
	_check(managerLengths.getCylinder("Truncated").size() == 3, "weapon 3 + class 4 + character 4 produces length 3, got %s" % [managerLengths.getCylinder("Truncated")])
	_check(managerLengths.getCylinder("Truncated") == [2, 2, 0], "character/class index 3 is ignored (index 2 is 0+(-1)+1), got %s" % [managerLengths.getCylinder("Truncated")])
	var extended = addActor(fake, "Extended", [1, 1], "TestClass")
	extended.weapon = { "type": "lead", "weapon": "long_weapon" }
	managerLengths.registerActor(extended)
	_check(managerLengths.getCylinder("Extended").size() == 6, "weapon 6 + shorter sources produces length 6, got %s" % [managerLengths.getCylinder("Extended")])
	_check(managerLengths.getCylinder("Extended") == [1, 3, 0, 3, 0, 0], "shorter sources still contribute up to their authored indices, got %s" % [managerLengths.getCylinder("Extended")])

	print("\n--- Advance and wrap-around ---")
	var manager4 = makeManager(fake)
	manager4.weaponMagazines = { "revolver": [0, 0] }
	var actor4 = addActor(fake, "D", [2, 3])
	manager4.registerActor(actor4)
	_check(manager4.currentChamber("D") == 2, "starts at the first chamber")
	manager4.advance("D")
	_check(manager4.currentChamber("D") == 3, "advances to the second chamber")
	manager4.advance("D")
	_check(manager4.currentChamber("D") == 2 and manager4.getChamberIndex("D") == 0, "wraps back to the start")

	print("\n--- Special chambers and priority ---")
	var manager5 = makeManager(fake)
	manager5.weaponMagazines = { "revolver": ["jammed", 2] }
	manager5.classesData = { "TestClass": { "name": "TestClass", "magazine": [1, "reload"] } }
	var actor5 = addActor(fake, "E", ["reload", 1], "TestClass")
	manager5.registerActor(actor5)
	_check(manager5.getCylinder("E") == ["jammed", "reload"], "weapon > class > character special priority, got %s" % [manager5.getCylinder("E")])
	_check(manager5.hitQuality("E") == "jammed", "hitQuality passes special chambers through")

	print("\n--- Cylinder modifiers replace, never compound ---")
	var manager6 = makeManager(fake)
	manager6.weaponMagazines = { "revolver": [0, 0, 0] }
	var actor6 = addActor(fake, "F", [1, 0, 2])
	manager6.registerActor(actor6)
	manager6.applyCylinderModifier("F", { "chambers": "all", "amount": 1 })
	_check(manager6.getCylinder("F") == [2, 1, 3], "modifier applies to all chambers, got %s" % [manager6.getCylinder("F")])
	manager6.applyCylinderModifier("F", { "chambers": "all", "amount": 2 })
	_check(manager6.getCylinder("F") == [3, 2, 3], "new modifier re-derives from sources, got %s" % [manager6.getCylinder("F")])
	manager6.applyCylinderModifier("F", { "chambers": [1], "amount": 1 })
	_check(manager6.getCylinder("F") == [1, 1, 2], "chamber-indexed modifier only touches its slots, got %s" % [manager6.getCylinder("F")])
	manager6.clearCylinderModifier("F")
	_check(manager6.getCylinder("F") == [1, 0, 2], "clearing restores the summed cylinder")

	var manager7 = makeManager(fake)
	manager7.weaponMagazines = { "revolver": ["reload", 0] }
	var actor7 = addActor(fake, "G", [1])
	manager7.registerActor(actor7)
	manager7.applyCylinderModifier("G", { "chambers": "all", "amount": 3 })
	_check(manager7.getCylinder("G")[0] == "reload", "modifiers never change special chambers, got %s" % [manager7.getCylinder("G")])
	_check(manager7.getCylinder("G")[1] == 3, "empty numeric slot still gets the modifier, got %s" % [manager7.getCylinder("G")])

	print("\n--- Rodeo hit quality floor (Natural Gunslinger) ---")
	var rodeoManager = RodeoManagerScript.new()
	rodeoManager.shootout = fake
	rodeoManager.rodeosData = loadRodeosData()
	fake.rodeoManager = rodeoManager
	var gunslinger = addActor(fake, "H", [0, 0])
	gunslinger.rodeo = "natural gunslinger"
	rodeoManager.registerActor(gunslinger, "player team", 1)
	_check(rodeoManager.getHitQualityFloor(gunslinger) == 2, "Natural Gunslinger floors hit quality at 2")
	var manager8 = makeManager(fake)
	manager8.weaponMagazines = { "revolver": [0, 0] }
	manager8.registerActor(gunslinger)
	_check(manager8.hitQuality("H") == 2, "floor raises a Miss chamber to Hit")
	var specialActor = addActor(fake, "I", [1])
	manager8.registerActor(specialActor)
	manager8.cylinders["I"].cylinder = ["reload", 0]
	_check(manager8.hitQuality("I") == "reload", "floor does not override special chambers")

	print("\n--- attack-ability quality pipeline ---")
	fake.movesData["Shot"] = { "name": "Shot", "category": "attack_ability", "side": "enemy", "damageScaling": 1.0 }
	fake.rodeoManager = FakeRodeoManager.new()
	var resolver = ActionResolverScript.new()
	resolver.init(fake)
	var attacker = addActor(fake, "Shooter", [1])
	var target = addActor(fake, "Target", [1])
	var manager9 = makeManager(fake)
	manager9.registerActor(attacker)
	manager9.cylinders["Shooter"].cylinder = [0, 2, 3]
	resolver.resolveMove("Shot", attacker, target)
	_check(target.hp == 30, "Miss deals no damage")
	_check(manager9.getChamberIndex("Shooter") == 1, "Miss still advances the cylinder")
	_check(fake.damageNumbers.back().label == "Miss", "Miss label shown")
	resolver.resolveMove("Shot", attacker, target)
	_check(target.hp == 26, "Hit deals full stat damage (4)")
	_check(fake.damageNumbers.back().color == "red", "Hit uses the hit color")
	resolver.resolveMove("Shot", attacker, target)
	_check(target.hp == 20, "Critical deals 150%% (4 * 1.5 = 6)")
	_check(fake.damageNumbers.back().color == "yellow", "Critical uses the crit color")
	_check(manager9.getChamberIndex("Shooter") == 0, "cylinder wrapped after three acts")

	print("\n--- Special chambers in attack abilities ---")
	manager9.cylinders["Shooter"].cylinder = ["reload", 2]
	manager9.cylinders["Shooter"].chamberIndex = 0
	resolver.resolveMove("Shot", attacker, target)
	_check(target.hp == 20, "Reload spends the move without attacking")
	_check(fake.damageNumbers.back().label == "Reload", "Reload label shown")
	_check(manager9.getChamberIndex("Shooter") == 1, "Reload advances the cylinder")
	manager9.cylinders["Shooter"].cylinder = ["jammed", 2]
	manager9.cylinders["Shooter"].chamberIndex = 0
	resolver.resolveMove("Shot", attacker, target)
	_check(target.hp == 20, "Jammed fails the attack")
	_check(fake.damageNumbers.back().label == "Jammed!", "Jammed label shown")

	print("\n--- Attack abilities vs non-attack abilities ---")
	fake.movesData = {
		"Sharp": { "name": "Sharp", "category": "attack_ability", "baseAmount": 5, "scalingStat": "sixShootin", "statScaling": 0.25, "side": "enemy" },
		"Hype": { "name": "Hype", "category": "ability", "baseAmount": 3, "side": "enemy" }
	}
	manager9.cylinders["Shooter"].cylinder = [2, 2]
	manager9.cylinders["Shooter"].chamberIndex = 0
	target.hp = 30
	resolver.resolveMove("Sharp", attacker, target)
	_check(target.hp == 26, "attack ability uses weapon pipeline and Hit quality (4), got %d" % (30 - target.hp))
	_check(manager9.getChamberIndex("Shooter") == 1, "attack ability advances the cylinder")
	resolver.resolveMove("Hype", attacker, target)
	_check(target.hp == 26, "non-attack ability does not deal direct baseAmount damage, got %d" % target.hp)
	_check(manager9.getChamberIndex("Shooter") == 1, "non-attack ability does not advance the cylinder")

	print("\n--- Equipment cylinderIncrease patterns ---")
	var fake10 = FakeShootout.new()
	root.add_child(fake10)
	_owned_nodes.append(fake10)
	var manager10 = makeManager(fake10)
	manager10.weaponMagazines = { "revolver": [0, 0, 0] }
	var plain = addActor(fake10, "PlainCyl", [1, 0, 2], "")
	manager10.registerActor(plain)
	_check(manager10.getCylinder("PlainCyl") == [1, 0, 2], "plain base cylinder is [1,0,2]")
	var geared = addActor(fake10, "GearedCyl", [1, 0, 2], "")
	geared.stats = { "sixShootin": 3, "damage": { "lead": { "revolver": 4 } }, "cylinderPatterns": [[1, 0, 1]] }
	manager10.registerActor(geared)
	_check(manager10.getCylinder("GearedCyl") == [2, 0, 3], "a Cylinder pattern adds to matching positions, got %s" % [manager10.getCylinder("GearedCyl")])
	_check(manager10.getCylinder("GearedCyl").size() == manager10.getCylinder("PlainCyl").size(), "a pattern never changes Cylinder length")
	var shortPattern = addActor(fake10, "ShortPatternCyl", [1, 0, 2], "")
	shortPattern.stats = { "cylinderPatterns": [[1, 1]] }
	manager10.registerActor(shortPattern)
	_check(manager10.getCylinder("ShortPatternCyl") == [2, 1, 2], "a shorter pattern contributes only its authored indices, got %s" % [manager10.getCylinder("ShortPatternCyl")])
	var longPattern = addActor(fake10, "LongPatternCyl", [1, 0, 2], "")
	longPattern.stats = { "cylinderPatterns": [[1, 0, 1, 2, 2, 2]] }
	manager10.registerActor(longPattern)
	_check(manager10.getCylinder("LongPatternCyl") == [2, 0, 3], "a longer pattern is truncated to the weapon length, got %s" % [manager10.getCylinder("LongPatternCyl")])
	_check(manager10.getCylinder("LongPatternCyl").size() == 3, "a longer pattern never extends Cylinder length")
	var multiPattern = addActor(fake10, "MultiPatternCyl", [1, 0, 2], "")
	multiPattern.stats = { "cylinderPatterns": [[1, 0, 0], [0, 1, 1]] }
	manager10.registerActor(multiPattern)
	_check(manager10.getCylinder("MultiPatternCyl") == [2, 1, 3], "multiple pattern sources sum and clamp 0-3, got %s" % [manager10.getCylinder("MultiPatternCyl")])
	var legacyScalar = addActor(fake10, "LegacyScalarCyl", [1, 0, 2], "")
	legacyScalar.stats = { "cylinderIncrease": 2 }
	manager10.registerActor(legacyScalar)
	_check(manager10.getCylinder("LegacyScalarCyl") == [1, 0, 2], "legacy scalar cylinderIncrease is inactive and never appends, got %s" % [manager10.getCylinder("LegacyScalarCyl")])
	var modifiedPattern = addActor(fake10, "ModifiedPatternCyl", [1, 0, 2], "")
	modifiedPattern.stats = { "cylinderPatterns": [[1, 1, 0]] }
	manager10.registerActor(modifiedPattern)
	modifiedPattern.stats["cylinderPatterns"] = [[1, 1, 0]]
	manager10.applyCylinderModifier("ModifiedPatternCyl", { "chambers": "all", "amount": 1 })
	_check(manager10.getCylinder("ModifiedPatternCyl") == [3, 2, 3], "ordinary modifier applies after pattern base, got %s" % [manager10.getCylinder("ModifiedPatternCyl")])

	print("\n--- Patterns cannot introduce special Chambers ---")
	var managerSpecial = makeManager(fake)
	managerSpecial.weaponMagazines = { "revolver": ["reload", 1] }
	var specialPatternActor = addActor(fake, "SpecialPatternCyl", [2, 0])
	specialPatternActor.stats = { "cylinderPatterns": [[2, 2]] }
	managerSpecial.registerActor(specialPatternActor)
	_check(managerSpecial.getCylinder("SpecialPatternCyl") == ["reload", 3], "patterns only add numeric values and keep weapon special priority, got %s" % [managerSpecial.getCylinder("SpecialPatternCyl")])
	var stringPatternActor = addActor(fake, "StringPatternCyl", [0, 0])
	stringPatternActor.stats = { "cylinderPatterns": [["reload", 2]] }
	managerSpecial.registerActor(stringPatternActor)
	_check(managerSpecial.getCylinder("StringPatternCyl") == ["reload", 1], "a malformed string pattern source is ignored rather than injecting special Chambers, got %s" % [managerSpecial.getCylinder("StringPatternCyl")])

	print("\n--- Per-weapon Magazines (Phase C3) ---")
	var weaponData = load("res://Data/Items/WeaponData.gd").new()
	_check(weaponData.magazines.has("colt_paterson") and weaponData.magazines.has("colt_walker"), "WeaponData exposes per-weapon Magazine entries")
	_check(weaponData.magazines.has("revolver"), "the family Magazine fallback stays available")
	var fake11 = FakeShootout.new()
	root.add_child(fake11)
	_owned_nodes.append(fake11)
	var manager11 = makeManager(fake11)
	manager11.weaponMagazines = weaponData.magazines
	var patersonActor = addActor(fake11, "PatersonCyl", [0, 0, 0])
	patersonActor.weapon = { "type": "lead", "weapon": "revolver", "definitionId": "colt_paterson" }
	manager11.registerActor(patersonActor)
	var walkerActor = addActor(fake11, "WalkerCyl", [0, 0, 0])
	walkerActor.weapon = { "type": "lead", "weapon": "revolver", "definitionId": "colt_walker" }
	manager11.registerActor(walkerActor)
	var patersonExpected: Array = _normalizedMagazine(weaponData.magazines.get("colt_paterson", []))
	var walkerExpected: Array = _normalizedMagazine(weaponData.magazines.get("colt_walker", []))
	_check(manager11.getCylinder("PatersonCyl") == patersonExpected, "a weapon definitionId selects that weapon's authored Magazine, got %s" % [manager11.getCylinder("PatersonCyl")])
	_check(manager11.getCylinder("WalkerCyl") == walkerExpected, "another weapon in the same family uses its own authored Magazine, got %s" % [manager11.getCylinder("WalkerCyl")])
	_check(manager11.getCylinder("PatersonCyl") != manager11.getCylinder("WalkerCyl"), "two weapons in the same family produce different Cylinders")
	var fallbackActor = addActor(fake11, "FallbackCyl", [0, 0, 0])
	fallbackActor.weapon = { "type": "lead", "weapon": "revolver" }
	manager11.registerActor(fallbackActor)
	var familyExpected: Array = _normalizedMagazine(weaponData.magazines.get("revolver", []))
	_check(manager11.getCylinder("FallbackCyl") == familyExpected, "a weapon without a definitionId falls back to its authored family Magazine, got %s" % [manager11.getCylinder("FallbackCyl")])

	_free_owned_nodes()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	quit(failures)


func _normalizedMagazine(source: Array) -> Array:
	var expected := []
	for value in source:
		expected.append(0 if value is int and value < 0 else value)
	return expected


func _free_owned_nodes() -> void:
	for node in _owned_nodes:
		if is_instance_valid(node):
			node.free()
	_owned_nodes.clear()


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("CHECK FAILED: ", message)
