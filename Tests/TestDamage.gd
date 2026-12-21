extends SceneTree

## Headless validation for the damage pipeline (Docs/System Design/Shootout/Damage and Stats.md).
## Run with: godot --headless --script res://Tests/TestDamage.gd

const CylinderManagerScript = preload("res://Shootout/ShootoutCylinderManager.gd")
const ActionResolverScript = preload("res://Shootout/ShootoutActionResolver.gd")
const EffectManagerScript = preload("res://Shootout/ShootoutEffectManager.gd")

var failures = 0
var _owned_nodes: Array = []


class FakeActor:
	extends Node2D
	var actorName = ""
	var hp = 50
	var maxHp = 50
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
	var movesData = {}
	var damageNumbers = []
	func getActor(actorName):
		return actors.get(actorName, null)
	func spawnDamageNumber(label, color, _position):
		damageNumbers.append({ "label": str(label), "color": color })
	func getModifiedStat(actor, statName, baseValue):
		var value = rodeoManager.getStatModifier(actor, statName, baseValue)
		return effectManager.getStatModifier(actor.name, statName, value)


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


func attackDamage(attacker, target, quality: int) -> int:
	var hpBefore = target.hp
	resolver.applyHitDamage(target, resolver.calculateAttackDamage(attacker, target, quality), quality)
	return hpBefore - target.hp


func _run() -> void:
	print("--- Docs/Combat.md worked example ---")
	makeFight()
	var shooter = addActor("Shooter", "lead", "revolver", 0, { "style": 0, "sand": 0 })
	var target = addActor("Target", "lead", "revolver", 0, { "style": 4, "sand": 1 })
	setCylinder("Shooter", [2, 3, 1, 0])
	resolver.resolveAttack(shooter, target)   # first attack: Chamber 2 (Hit)
	_check(target.hp == 44, "first attack: 10 * 100%% - max(4, 1) = 6, got %d damage" % (50 - target.hp))
	resolver.resolveAttack(shooter, target)   # second attack: Chamber 3 (Critical)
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

	print("\n--- Explosive: class base, no defense interaction ---")
	cylinderManager.classesData = { "Dust Whisperer": { "name": "Dust Whisperer", "explosiveBase": 3 } }
	var whisperer = addActor("Whisperer", "explosive", "gunpowder", 1, {})
	whisperer.characterClass = "Dust Whisperer"
	_check(attackDamage(whisperer, tanky, 2) == 6, "explosive: 1 base + 2 stat + 3 class, defense ignored")

	print("\n--- Melee ---")
	var rat = addActor("Rat", "melee", "scratch", 2, {})
	_check(attackDamage(rat, tanky, 2) == 2, "melee uses weapon base damage, defense ignored")

	print("\n--- Attack abilities skip family rules ---")
	fake.movesData = { "Sharp": { "name": "Sharp", "category": "attack_ability", "baseAmount": 5, "scalingStat": "sixShootin", "statScaling": 0.25, "side": "enemy" } }
	setCylinder("Shooter", [2, 2])
	var hpBefore = styleTarget.hp
	resolver.resolveMove("Sharp", shooter, styleTarget)
	_check(hpBefore - styleTarget.hp == 5, "ability amount not reduced by defense: 5, got %d" % (hpBefore - styleTarget.hp))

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
