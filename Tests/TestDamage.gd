extends SceneTree

## Headless validation for the damage pipeline (Docs/System Design/Shootout/Damage and Stats.md).
## Run with: godot --headless --script res://Tests/TestDamage.gd

const CylinderManagerScript = preload("res://Shootout/ShootoutCylinderManager.gd")
const ActionResolverScript = preload("res://Shootout/ShootoutActionResolver.gd")
const EffectManagerScript = preload("res://Shootout/ShootoutEffectManager.gd")
const StatCalculatorScript = preload("res://Globals/CharacterStatCalculator.gd")

var failures = 0
var _owned_nodes: Array = []


class FakeActor:
	extends Node2D
	var actorName = ""
	var hp = 50
	var mxHp = 50
	var baseFightMxHp = 50
	var stats = {
		"sixShootin": 3,
		"damage": {
			"lead": { "revolver": 10, "rifle": 10, "shotgun": 10 },
			"explosive": { "gunpowder": 2, "liquid": 2, "shrapnel": 2 },
			"lasso": 0
		},
		"defense": { "style": 0, "sand": 0 },
		"resistances": { "bleed": 0.0, "poison": 0.0 }
	}
	var weapon = { "type": "lead", "weapon": "revolver", "baseDamage": 0 }
	var characterClass = null
	var characterMagazine = null


class FakeRodeoManager:
	extends RefCounted
	# statName -> flat bonus
	var modifiers = {}
	func getStatModifier(_actor, statName, baseValue):
		return baseValue + modifiers.get(statName, 0)


class FakeEffectManager:
	extends RefCounted
	# statName -> flat bonus
	var modifiers = {}
	func getStatModifier(_actorName, statName, baseValue):
		return baseValue + modifiers.get(statName, 0)


class FakeShootout:
	extends Node2D
	var actors = {}
	var cylinderManager = null
	var rodeoManager = FakeRodeoManager.new()
	var effectManager = FakeEffectManager.new()
	var actionResolver = null
	var movesData = {}
	var damageNumbers = []
	func getActor(actorName):
		return actors.get(actorName, null)
	func spawnDamageNumber(label, color, _position):
		damageNumbers.append({ "label": str(label), "color": color })
	func getModifiedStat(actor, statName, baseValue):
		var value = rodeoManager.getStatModifier(actor, statName, baseValue)
		return effectManager.getStatModifier(actor.name, statName, value)
	func getEffectiveMxHp(actor) -> int:
		return maxi(1, int(actor.baseFightMxHp) + int(getModifiedStat(actor, "mxHp", 0)))
	func reconcileAllMxHp() -> void:
		for actor in actors.values():
			var previous = int(actor.mxHp)
			var effective = getEffectiveMxHp(actor)
			actor.mxHp = effective
			if int(actor.hp) >= previous or int(actor.hp) > effective:
				actor.hp = effective
	func _classDataForActor(actor):
		if cylinderManager == null:
			return {}
		var classes = cylinderManager.get("classesData")
		if !(classes is Dictionary):
			return {}
		var data = classes.get(actor.characterClass, {})
		return data if data is Dictionary else {}
	func getCombatStat(actor, statPath: String) -> int:
		var key = StatCalculatorScript.modifier_stat_path(statPath)
		var stats = actor.stats if actor != null and actor.stats is Dictionary else {}
		if key == "sixShootin" or key == "highTailin" or key == "taffyin":
			return maxi(1, int(getModifiedStat(actor, key, int(stats.get(key, -1)))))
		if key.begins_with("damage.lead."):
			var six = maxi(1, int(getModifiedStat(actor, "sixShootin", int(stats.get("sixShootin", -1)))))
			return maxi(0, int(getModifiedStat(actor, key, StatCalculatorScript.lead_value(six))))
		if key == "style":
			var taffyin = maxi(1, int(getModifiedStat(actor, "taffyin", int(stats.get("taffyin", -1)))))
			var defense = stats.get("defense", {})
			var actorStyle = int(defense.get("style", 0)) if defense is Dictionary else 0
			return int(getModifiedStat(actor, key, StatCalculatorScript.style_value(actorStyle, taffyin)))
		if key == "sand":
			var defense = stats.get("defense", {})
			var actorSand = int(defense.get("sand", 0)) if defense is Dictionary else 0
			return int(getModifiedStat(actor, key, StatCalculatorScript.sand_value(actorSand, _classDataForActor(actor))))
		if key.begins_with("damage.explosive."):
			var explosive = stats.get("damage", {}).get("explosive", {})
			var amount = int(explosive.get(key.get_slice(".", 2), -1)) if explosive is Dictionary else -1
			return maxi(0, int(getModifiedStat(actor, key, StatCalculatorScript.explosive_value(amount, _classDataForActor(actor)))))
		return int(getModifiedStat(actor, key, StatCalculatorScript.derived_stat_base(key, stats, _classDataForActor(actor))))


func _init() -> void:
	call_deferred("_run")


var fake
var resolver
var cylinderManager


func makeFight() -> void:
	fake = FakeShootout.new()
	root.add_child(fake)
	_owned_nodes.append(fake)
	resolver = ActionResolverScript.new()
	resolver.init(fake)
	fake.actionResolver = resolver
	fake.movesData["WeaponTest"] = { "name": "WeaponTest", "category": "attack_ability", "side": "enemy", "damageScaling": 1.0 }
	cylinderManager = CylinderManagerScript.new()
	cylinderManager.shootout = fake
	fake.cylinderManager = cylinderManager


func addActor(actorName: String, weaponType: String, weaponId: String, baseDamage: int, defense: Dictionary) -> FakeActor:
	var actor = FakeActor.new()
	actor.name = actorName
	actor.actorName = actorName
	actor.weapon = { "type": weaponType, "weapon": weaponId, "baseDamage": baseDamage }
	# Default Dictionary members are shared between class instances; duplicate first.
	actor.stats = actor.stats.duplicate(true)
	actor.stats.sixShootin = 20
	actor.stats.defense = defense
	_owned_nodes.append(actor)
	fake.actors[actorName] = actor
	return actor


func setCylinder(actorName: String, cylinder: Array, index: int = 0) -> void:
	cylinderManager.cylinders[actorName] = {
		"cylinder": cylinder,
		"chamberIndex": index,
		"characterMagazine": [], "classMagazine": [], "weaponMagazine": [], "modifier": null
	}


func attackDamage(attacker, target, quality: int, scaling := 1.0) -> int:
	var move = { "name": "WeaponTest", "category": "attack_ability", "side": "enemy", "damageScaling": scaling }
	return int(resolver.calculateMoveDamage(move, attacker, target, quality).damage)


func _run() -> void:
	print("--- Docs/Combat.md worked example ---")
	makeFight()
	var shooter = addActor("Shooter", "lead", "revolver", 0, { "style": 0, "sand": 0 })
	var target = addActor("Target", "lead", "revolver", 0, { "style": 4, "sand": 1 })
	setCylinder("Shooter", [2, 3, 1, 0])
	resolver.resolveMove("WeaponTest", shooter, target)
	_check(target.hp == 44, "first attack: 10 * 100%% - max(4, 1) = 6, got %d damage" % (50 - target.hp))
	resolver.resolveMove("WeaponTest", shooter, target)
	_check(target.hp == 33, "second attack: 10 * 150%% - 4 = 11, got %d damage" % (50 - target.hp))

	print("\n--- Weapon family rules ---")
	var styleTarget = addActor("StyleTarget", "lead", "revolver", 0, { "style": 8, "sand": 1 })
	var sandTarget = addActor("SandTarget", "lead", "revolver", 0, { "style": 1, "sand": 8 })
	var rifleman = addActor("Rifleman", "lead", "rifle", 0, {})
	var shotgunner = addActor("Shotgunner", "lead", "shotgun", 0, {})
	_check(attackDamage(rifleman, styleTarget, 2) == 17, "rifle vs high Style: 10 + 8 - 1 = 17")
	_check(attackDamage(rifleman, sandTarget, 2) == 3, "rifle vs high Sand: 10 + 1 - 8 = 3")
	_check(attackDamage(shotgunner, sandTarget, 2) == 17, "shotgun vs high Sand: 10 + 8 - 1 = 17")
	_check(attackDamage(shotgunner, styleTarget, 2) == 3, "shotgun vs high Style: 10 + 1 - 8 = 3")
	_check(attackDamage(shooter, styleTarget, 2) == 2, "revolver loses the higher value: 10 - 8 = 2")

	print("\n--- Lasso ignores stats ---")
	var weakRoper = addActor("WeakRoper", "lasso", "lasso", 6, {})
	weakRoper.stats.sixShootin = 0
	var strongRoper = addActor("StrongRoper", "lasso", "lasso", 6, {})
	strongRoper.stats.sixShootin = 99
	_check(attackDamage(weakRoper, styleTarget, 2) == 6, "lasso is weapon base damage only")
	_check(attackDamage(strongRoper, styleTarget, 2) == 6, "lasso damage identical regardless of stats")
	_check(attackDamage(weakRoper, styleTarget, 0) == 0, "lasso still rolls quality (Miss = 0)")

	print("\n--- Damage floor and quality ---")
	var tanky = addActor("Tanky", "lead", "revolver", 0, { "style": 20, "sand": 20 })
	_check(attackDamage(shooter, tanky, 2) == 0, "defense can't push damage below 0")
	_check(attackDamage(shooter, tanky, 3) == 0, "even a crit clamps at 0")

	print("\n--- Phase 4: Explosive uses the higher Style/Sand defense ---")
	cylinderManager.classesData = { "Dust Whisperer": { "name": "Dust Whisperer", "explosiveBase": 2 } }
	var whisperer = addActor("Whisperer", "explosive", "gunpowder", 1, {})
	whisperer.characterClass = "Dust Whisperer"
	var guardedExplosive = addActor("GuardedExplosive", "lead", "revolver", 0, { "style": 3, "sand": 1 })
	_check(attackDamage(whisperer, guardedExplosive, 2) == 2, "explosive: weapon 1 + stat 2 + class 2 - max(3,1) = 2, got %d" % attackDamage(whisperer, guardedExplosive, 2))
	_check(attackDamage(whisperer, tanky, 2) == 0, "Explosive defense floors damage instead of ignoring target defense")

	print("\n--- Phase 0: direct-enemy class Sand is not merged ---")
	cylinderManager.classesData["Class Sand Guard"] = { "name": "Class Sand Guard", "defense": { "sand": 5 } }
	var classGuard = addActor("ClassGuard", "lead", "revolver", 0, { "style": 1, "sand": 1 })
	classGuard.characterClass = "Class Sand Guard"
	_check(attackDamage(shooter, classGuard, 2) == 4, "class Sand applies once: 10 - max(1, 1 + 5) = 4, got %d" % (50 - classGuard.hp))

	print("\n--- Melee ---")
	var rat = addActor("Rat", "melee", "scratch", 2, {})
	_check(attackDamage(rat, tanky, 2) == 2, "melee uses weapon base damage, defense ignored")

	print("\n--- Attack abilities use the weapon pipeline ---")
	fake.movesData["Sharp"] = { "name": "Sharp", "category": "attack_ability", "side": "enemy", "damageScaling": 1.0 }
	setCylinder("Shooter", [2, 2])
	var hpBefore = styleTarget.hp
	resolver.resolveMove("Sharp", shooter, styleTarget)
	_check(hpBefore - styleTarget.hp == 2, "attack ability uses weapon family defense and Lead: 10 - 8 = 2, got %d" % (hpBefore - styleTarget.hp))
	var scaled = resolver.calculateMoveDamage({ "damageScaling": 0.5 }, shooter, styleTarget, 2)
	_check(int(scaled.damage) == 1 and is_equal_approx(float(scaled.afterFamilyDefense), 2.0) and is_equal_approx(float(scaled.afterDamageScaling), 1.0), "damageScaling multiplies after family defense")
	var no_scaling = resolver.calculateMoveDamage({}, shooter, styleTarget, 2)
	_check(int(no_scaling.damage) == 2, "missing damageScaling defaults to 1.0")

	print("\n--- Phase 1: Six Shootin' modifiers reach Lead resolution ---")
	var openTarget = addActor("OpenTarget", "lead", "revolver", 0, { "style": 0, "sand": 0 })
	fake.effectManager.modifiers["sixShootin"] = 5
	_check(attackDamage(shooter, openTarget, 2) == 12, "Six Shootin' 20 + 5 derives Lead 12 and resolves 12 damage")
	fake.effectManager.modifiers["damage.lead.revolver"] = -20
	_check(attackDamage(shooter, openTarget, 2) == 0, "direct Lead modifiers apply after derivation and floor at 0")
	fake.effectManager.modifiers.clear()

	print("\n--- Rodeo stat modifiers feed the pipeline ---")
	fake.rodeoManager.modifiers["damage.lead.revolver"] = 2
	_check(attackDamage(shooter, target, 2) == 8, "modified stat: (10 + 2) - 4 = 8")

	print("\n--- Effect stat modifiers stack after Rodeo ---")
	fake.effectManager.modifiers["damage.lead.revolver"] = 3
	_check(attackDamage(shooter, target, 2) == 11, "Rodeo then effect modifiers: (10 + 2 + 3) - 4 = 11")
	fake.effectManager.modifiers["style"] = 2
	var defenseRead = attackDamage(shooter, styleTarget, 2)
	_check(defenseRead == 5, "target defense also reads the shared pipeline: (10+2+3) - max(8+2,1) = 5, got %d" % defenseRead)
	fake.effectManager.modifiers.erase("style")

	print("\n--- Equipment affixes ride the shared combat hooks (commit 12) ---")
	makeFight()
	var realEffects = EffectManagerScript.new()
	realEffects.init(fake)
	fake.effectManager = realEffects
	realEffects.statsChanged.connect(fake.reconcileAllMxHp)
	var piercer = addActor("Piercer", "lead", "revolver", 0, { "style": 0, "sand": 0 })
	var markedTarget = addActor("Marked", "lead", "revolver", 0, { "style": 0, "sand": 8 })
	piercer.stats["damagePiercing"] = 5
	piercer.stats["damageVsMarked"] = 6
	# Revolver family rule loses the higher of Style/Sand: (10) - 8 = 2 damage,
	# so only 8 was blocked and the equipment piercing caps at those 8.
	_check(attackDamage(piercer, markedTarget, 2) == 7, "equipment piercing reclaims only the blocked amount: 2 + 5 = 7, got %d" % attackDamage(piercer, markedTarget, 2))
	piercer.stats["damagePiercing"] = 20
	_check(attackDamage(piercer, markedTarget, 2) == 10, "piercing beyond the blocked amount clamps at it: 2 + 8 = 10, got %d" % attackDamage(piercer, markedTarget, 2))
	piercer.stats["damagePiercing"] = 0
	realEffects.applyEffect("Marked", { "op": "apply_effect", "effect": "mark", "extraDamage": 0 }, "Piercer")
	realEffects.onRoundEnd()
	_check(attackDamage(piercer, markedTarget, 2) == 8, "an active mark lets damageVsMarked gear add flat damage: 2 + 6 = 8, got %d" % attackDamage(piercer, markedTarget, 2))
	realEffects.cleanse("Marked", "mark", 1)
	_check(attackDamage(piercer, markedTarget, 2) == 2, "without the mark the vs-marked gear adds nothing")

	print("\n--- Phase 3: MxHP modifiers reconcile max and current HP ---")
	var hpTarget = addActor("HpTarget", "lead", "revolver", 0, {})
	realEffects.applyEffect("HpTarget", { "op": "apply_effect", "effect": "stat_modifier", "stat": "mxHp", "amount": 5, "turns": 2 }, "Buffer")
	_check(hpTarget.mxHp == 55 and hpTarget.hp == 55, "positive mxHp modifier raises max and full current HP")
	realEffects.applyEffect("HpTarget", { "op": "apply_effect", "effect": "stat_modifier", "stat": "mxHp", "amount": 3, "turns": 2 }, "Buffer")
	_check(hpTarget.mxHp == 58 and hpTarget.hp == 58, "stacked mxHp modifiers add")
	realEffects.onTurnEnd("HpTarget")
	_check(hpTarget.mxHp == 58, "unexpired mxHp modifiers stay active")
	realEffects.onTurnEnd("HpTarget")
	_check(hpTarget.mxHp == 50 and hpTarget.hp == 50, "expired mxHp modifiers reconcile back to base")
	realEffects.applyEffect("HpTarget", { "op": "apply_effect", "effect": "stat_modifier", "stat": "mxHp", "amount": -10 }, "Buffer")
	_check(hpTarget.mxHp == 40 and hpTarget.hp == 40, "negative mxHp reduces max and full HP")
	realEffects.applyEffect("HpTarget", { "op": "apply_effect", "effect": "stat_modifier", "stat": "mxHp", "amount": -100 }, "Buffer")
	_check(hpTarget.mxHp == 1 and hpTarget.hp == 1, "effective MxHP floors at one")
	realEffects.cleanse("HpTarget", "stat_modifier", 9)
	_check(hpTarget.mxHp == 50 and hpTarget.hp == 50, "cleanse removes mxHp modifiers and restores base")
	_check(hpTarget.baseFightMxHp == 50, "the fight-start MxHP base never changes")

	_free_owned_nodes()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	quit(failures)


func _free_owned_nodes() -> void:
	for node in _owned_nodes:
		if is_instance_valid(node):
			node.free()
	_owned_nodes.clear()


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("CHECK FAILED: ", message)
