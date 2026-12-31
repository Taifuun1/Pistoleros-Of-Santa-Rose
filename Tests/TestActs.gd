extends SceneTree

## Headless validation for moves, items and ducks (Docs/System Design/Shootout/Moves Items and Ducks.md).
## Run with: godot --headless --script res://Tests/TestActs.gd

const BaseActorScript = preload("res://Actors/BaseActor.gd")
const ActionResolverScript = preload("res://Shootout/ShootoutActionResolver.gd")
const EffectManagerScript = preload("res://Shootout/ShootoutEffectManager.gd")
const TurnManagerScript = preload("res://Shootout/ShootoutTurnManager.gd")
const TargetingManagerScript = preload("res://Shootout/ShootoutTargetingManager.gd")
const StatCalculatorScript = preload("res://Globals/CharacterStatCalculator.gd")

var failures = 0
var _owned_nodes: Array = []


class FakeActor:
	extends Node2D
	var actorName = ""
	var hp = 30
	var mxHp = 50
	var stats = { "sixShootin": 3, "damage": { "lead": { "revolver": 4 } } }
	var weapon = { "type": "lead", "weapon": "revolver", "baseDamage": 0 }
	var moves = []
	var items = []
	var beltReservations = []
	var characterClass = null
	var characterMagazine = null


class FakeShootout:
	extends Node2D
	var actors = {}
	var turnManager = null
	var effectManager = null
	var movesData = {}
	var itemsData = {}
	var cylinderManager = null
	var damageNumbers = []
	func _init():
		actors = {}
		damageNumbers = []
	func getActor(actorName):
		return actors.get(actorName, null)
	func getPositionForColumn(_actorSide, column):
		return Vector2(column * 10, 0)
	func spawnDamageNumber(label, _color, _position):
		damageNumbers.append(str(label))
	func getModifiedStat(actor, statName, baseValue):
		return effectManager.getStatModifier(actor.name, statName, baseValue)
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
		var stats = actor.stats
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


class FakeCylinder:
	extends RefCounted
	var quality
	var advances = 0
	var modifiers = []
	func _init(qualityValue):
		quality = qualityValue
	func hitQuality(_actorName):
		return quality
	func advance(_actorName):
		advances += 1
	func applyCylinderModifier(actorName, modifier):
		modifiers.append({ "actor": actorName, "modifier": modifier.duplicate(true) })


class FakeClassRegistry:
	extends RefCounted
	var classesData = {}


func _init() -> void:
	call_deferred("_run")


func makeFight() -> Dictionary:
	var fake = FakeShootout.new()
	root.add_child(fake)
	_owned_nodes.append(fake)
	var turnManager = TurnManagerScript.new()
	turnManager.init(fake)
	fake.turnManager = turnManager
	var effectManager = EffectManagerScript.new()
	effectManager.init(fake)
	fake.effectManager = effectManager
	var resolver = ActionResolverScript.new()
	resolver.init(fake)
	var targeting = TargetingManagerScript.new()
	targeting.init(turnManager)
	return { "fake": fake, "turnManager": turnManager, "effectManager": effectManager, "resolver": resolver, "targeting": targeting }


func addActor(ctx: Dictionary, actorName: String, side: String, column: int) -> FakeActor:
	var actor = FakeActor.new()
	actor.name = actorName
	actor.actorName = actorName
	actor.stats = actor.stats.duplicate(true)
	actor.moves = []
	actor.items = []
	_owned_nodes.append(actor)
	ctx.fake.actors[actorName] = actor
	ctx.turnManager.registerActor(side, actorName, column)
	return actor


func _run() -> void:
	print("\n--- Production multi-target data ---")
	var multiHealHolder = load("res://Data/Shootout/Items/MultiHeal.gd").new()
	var multiHealData = multiHealHolder.data
	_check(str(multiHealData.get("positions", {}).get("type", "")) == "multi", "Doctor's Kit production data is a multi-target item")
	_check(multiHealData.get("positions", {}).get("targets", {}).get("columns", []) == [1, 2, 3, 4], "Doctor's Kit authors every ally column")
	multiHealHolder.free()

	print("--- Loadout limits: move cap and belt space ---")
	var actorData = {
		"actorName": "Test", "hp": 10, "walkingSpeed": 1, "runningSpeed": 1,
		"stats": { "sixShootin": 1, "highTailin": 1, "taffyin": 1, "damage": { "lead": {}, "explosive": {} } },
		"rodeo": null,
		"weapon": { "type": "lead", "weapon": "revolver", "baseDamage": 2 },
		"moves": ["A", "B", "C", "D", "E"],
		"items": ["X", "Y", "Z"]
	}
	var loadoutActor = BaseActorScript.new()
	loadoutActor.init(actorData)
	loadoutActor.applyLoadoutLimits(1)
	_check(loadoutActor.moves.size() == 4, "4-move cap truncates, got %d" % loadoutActor.moves.size())
	_check(loadoutActor.items.size() == 1, "belt space caps items, got %d" % loadoutActor.items.size())
	_check(loadoutActor.moves == ["A", "B", "C", "D"], "first moves are kept")
	var permissive = BaseActorScript.new()
	permissive.init(actorData)
	permissive.applyLoadoutLimits(-1)
	_check(permissive.items.size() == 3, "belt space -1 means no belt limit")
	var withBelt = actorData.duplicate(true)
	withBelt["beltSpace"] = 2
	var beltActor = BaseActorScript.new()
	beltActor.init(withBelt)
	_check(beltActor.beltSpace == 2, "actor data carries computed belt space")
	beltActor.applyLoadoutLimits(beltActor.beltSpace)
	_check(beltActor.items.size() == 2, "actor belt space caps its own loadout")
	loadoutActor.free()
	permissive.free()
	beltActor.free()

	print("\n--- Item use consumes one instance ---")
	var ctx = makeFight()
	ctx.fake.itemsData = { "Paregoric": { "name": "Paregoric", "side": "player", "baseAmount": 5 } }
	var user = addActor(ctx, "User", "player team", 1)
	var target = addActor(ctx, "Target", "player team", 2)
	user.items = ["Paregoric", "Paregoric"]
	ctx.resolver.resolveItem("Paregoric", user, target)
	_check(user.items.size() == 1, "item consumed on use")
	_check(target.hp == 35, "item healed 5, got %d" % target.hp)
	ctx.resolver.resolveItem("Not An Item", user, target)
	_check(user.items.size() == 1, "unknown items are not consumed")
	ctx.resolver.resolveItem("Paregoric", user, target)
	_check(user.items.is_empty(), "second use empties the belt")

	print("\n--- Healing removes bleed stacks ---")
	ctx = makeFight()
	ctx.fake.itemsData = { "Paregoric": { "name": "Paregoric", "side": "player", "baseAmount": 5 } }
	var healer = addActor(ctx, "Healer", "player team", 1)
	var wounded = addActor(ctx, "Wounded", "player team", 2)
	wounded.hp = 20
	ctx.effectManager.applyEffect("Wounded", { "op": "apply_effect", "effect": "bleed", "amount": 4 }, "Healer")
	healer.items = ["Paregoric"]
	ctx.resolver.resolveItem("Paregoric", healer, wounded)
	_check(wounded.hp == 25, "item healing restores its amount, got %d" % wounded.hp)
	_check(ctx.effectManager.getEffects("Wounded", "bleed").is_empty(), "healing removed the bleed stacks through cleanse")

	print("\n--- Miss applies no on-hit effects ---")
	ctx = makeFight()
	ctx.fake.movesData = {
		"Bleeding Shot": { "name": "Bleeding Shot", "category": "attack_ability", "side": "enemy",
			"baseAmount": 4, "effects": [{ "op": "apply_effect", "effect": "bleed", "amount": 2 }] }
	}
	ctx.fake.cylinderManager = FakeCylinder.new(0)
	var shooter = addActor(ctx, "Shooter", "enemy team", 1)
	var victim = addActor(ctx, "Victim", "player team", 2)
	var hpBefore = victim.hp
	ctx.resolver.resolveMove("Bleeding Shot", shooter, victim)
	_check(victim.hp == hpBefore, "a Miss deals no damage")
	_check(ctx.effectManager.getEffects("Victim", "bleed").is_empty(), "a Miss applies no on-hit effects")

	print("\n--- A hit applies the attack ability's on-hit effects ---")
	ctx = makeFight()
	ctx.fake.movesData = {
		"Bleeding Shot": { "name": "Bleeding Shot", "category": "attack_ability", "side": "enemy",
			"baseAmount": 4, "effects": [{ "op": "apply_effect", "effect": "bleed", "amount": 2 }] }
	}
	ctx.fake.cylinderManager = FakeCylinder.new(2)
	var bleeder = addActor(ctx, "Bleeder", "enemy team", 1)
	var slashed = addActor(ctx, "Slashed", "player team", 2)
	ctx.resolver.resolveMove("Bleeding Shot", bleeder, slashed)
	_check(slashed.hp == 29, "an attack ability uses the equipped weapon pipeline, got %d" % slashed.hp)
	_check(!ctx.effectManager.getEffects("Slashed", "bleed").is_empty(), "a hit applies the attack ability's on-hit effect")

	print("\n--- Gunslinger production Moves are executable ---")
	ctx = makeFight()
	var gunslingerMoves := {}
	for moveFile in ["FanTheHammer", "GrazingShot", "DeadEye", "ShakeItOff"]:
		var moveHolder = load("res://Data/Shootout/Moves/%s.gd" % moveFile).new()
		gunslingerMoves[str(moveHolder.data.name)] = moveHolder.data
		moveHolder.free()
	ctx.fake.movesData = gunslingerMoves
	ctx.fake.cylinderManager = FakeCylinder.new(2)
	var gunslinger = addActor(ctx, "Gunslinger", "player team", 1)
	var outlaw = addActor(ctx, "Outlaw", "enemy team", 2)
	ctx.resolver.resolveMove("Fan the Hammer", gunslinger, outlaw)
	_check(outlaw.hp < 30, "Fan the Hammer routes through the weapon pipeline and reduces target HP")
	_check(ctx.fake.cylinderManager.modifiers.size() == 1 and str(ctx.fake.cylinderManager.modifiers[0].actor) == "Gunslinger", "Fan the Hammer loads the shooter's own Cylinder, got %s" % [ctx.fake.cylinderManager.modifiers])
	var grazingHpBefore: int = int(outlaw.hp)
	ctx.resolver.resolveMove("Grazing Shot", gunslinger, outlaw)
	_check(outlaw.hp < grazingHpBefore and !ctx.effectManager.getEffects("Outlaw", "bleed").is_empty(), "Grazing Shot hits through the weapon pipeline and applies its authored bleed")
	ctx.resolver.resolveMove("Dead Eye", gunslinger, gunslinger)
	_check(ctx.effectManager.getStatModifier("Gunslinger", "damage.lead.revolver", 4) > 0, "Dead Eye applies its authored shooter damage modifier")
	ctx.effectManager.applyEffect("Gunslinger", { "op": "apply_effect", "effect": "bleed", "amount": 2 }, "Outlaw")
	ctx.resolver.resolveMove("Shake It Off", gunslinger, gunslinger)
	_check(ctx.effectManager.getEffects("Gunslinger", "bleed").is_empty(), "Shake It Off stops the shooter's bleeding")

	print("\n--- Phase C2: Pistolero Draw and animal Claw are executable ---")
	ctx = makeFight()
	var phaseCMoves := {}
	for moveFile in ["Draw", "Claw"]:
		var moveHolder = load("res://Data/Shootout/Moves/%s.gd" % moveFile).new()
		phaseCMoves[str(moveHolder.data.name)] = moveHolder.data
		moveHolder.free()
	_check(phaseCMoves.has("Draw") and str(phaseCMoves["Draw"].get("category", "")) == "attack_ability", "Draw is an authored attack ability")
	_check(phaseCMoves.has("Claw") and str(phaseCMoves["Claw"].get("category", "")) == "attack_ability", "Claw is the authored animal attack ability")
	ctx.fake.movesData = phaseCMoves
	ctx.fake.cylinderManager = FakeCylinder.new(2)
	var enemyPistolero = addActor(ctx, "EnemyPistolero", "enemy team", 1)
	enemyPistolero.stats = { "sixShootin": 4, "damage": { "lead": { "revolver": 1 } } }
	var partyTarget = addActor(ctx, "PartyTarget", "player team", 2)
	var partyTargetHpBefore: int = int(partyTarget.hp)
	ctx.resolver.resolveMove("Draw", enemyPistolero, partyTarget)
	_check(partyTarget.hp < partyTargetHpBefore, "Draw routes through the weapon pipeline")
	var wildcat = addActor(ctx, "Wildcat", "enemy team", 2)
	wildcat.weapon = { "type": "melee", "weapon": "scratch", "baseDamage": 2 }
	wildcat.stats = { "sixShootin": 1, "defense": {}, "damage": {} }
	var clawTarget = addActor(ctx, "ClawTarget", "player team", 3)
	var clawHpBefore: int = int(clawTarget.hp)
	ctx.resolver.resolveMove("Claw", wildcat, clawTarget)
	_check(clawTarget.hp == clawHpBefore - int(wildcat.weapon.baseDamage), "Claw uses the melee weapon's base damage as its delta, got %d" % clawTarget.hp)

	print("\n--- Phase C2: production Items carry executable effect content ---")
	ctx = makeFight()
	var productionItems := {}
	for itemFile in ["Laudanum", "SmellingSalts", "NettlePouch"]:
		var itemHolder = load("res://Data/Shootout/Items/%s.gd" % itemFile).new()
		productionItems[str(itemHolder.data.name)] = itemHolder.data
		itemHolder.free()
	_check(productionItems.size() == 3 and !productionItems["Laudanum"].get("effects", []).is_empty(), "the three production consumables load with effect lists")
	ctx.fake.itemsData = productionItems
	var herbalist = addActor(ctx, "Herbalist", "player team", 1)
	var patient = addActor(ctx, "Patient", "player team", 2)
	patient.hp = 20
	herbalist.items = ["Laudanum"]
	ctx.resolver.resolveItem("Laudanum", herbalist, patient)
	_check(herbalist.items.is_empty(), "Laudanum consumes one belt use")
	_check(!ctx.effectManager.getEffects("Patient", "heal_over_time").is_empty(), "Laudanum applies its authored heal-over-time effect to the chosen ally")
	ctx.effectManager.onTurnStart("Patient")
	_check(patient.hp > 20, "Laudanum's applied heal-over-time resolves at turn start")

	ctx = makeFight()
	ctx.fake.itemsData = productionItems
	var saltUser = addActor(ctx, "SaltUser", "player team", 1)
	var poisoned = addActor(ctx, "Poisoned", "player team", 2)
	poisoned.hp = 20
	ctx.effectManager.applyEffect("Poisoned", { "op": "apply_effect", "effect": "bleed", "amount": 4 }, "Enemy")
	ctx.effectManager.applyEffect("Poisoned", { "op": "apply_effect", "effect": "poison", "amount": 2, "rounds": 3 }, "Enemy")
	saltUser.items = ["SmellingSalts"]
	ctx.resolver.resolveItem("SmellingSalts", saltUser, poisoned)
	_check(ctx.effectManager.getEffects("Poisoned", "bleed").is_empty() and ctx.effectManager.getEffects("Poisoned", "poison").is_empty(), "Smelling Salts clears bleeding and poison")
	_check(saltUser.items.is_empty(), "Smelling Salts consumes one belt use")

	ctx = makeFight()
	ctx.fake.itemsData = productionItems
	var nettler = addActor(ctx, "Nettler", "player team", 1)
	var nettleVictim = addActor(ctx, "NettleVictim", "enemy team", 2)
	nettler.items = ["NettlePouch"]
	ctx.resolver.resolveItem("NettlePouch", nettler, nettleVictim)
	_check(!ctx.effectManager.getEffects("NettleVictim", "poison").is_empty() and !ctx.effectManager.getEffects("NettleVictim", "bleed").is_empty(), "Nettle Pouch poisons and bleeds the enemy")
	_check(nettler.items.is_empty(), "Nettle Pouch consumes one belt use")

	print("\n--- Phase C2: equipment-granted Moves are executable ---")
	ctx = makeFight()
	var productionMoves := {}
	for moveFile in ["KeepYourHead", "SmokeOut"]:
		var moveHolder = load("res://Data/Shootout/Moves/%s.gd" % moveFile).new()
		productionMoves[str(moveHolder.data.name)] = moveHolder.data
		moveHolder.free()
	_check(productionMoves.has("Keep Your Head") and productionMoves.has("Smoke Out"), "the production equipment Moves load by name")
	ctx.fake.movesData = productionMoves
	ctx.fake.cylinderManager = FakeCylinder.new(2)
	var digger = addActor(ctx, "Digger", "player team", 1)
	digger.hp = 20
	ctx.resolver.resolveMove("Keep Your Head", digger, digger)
	var taunts = ctx.effectManager.getEffects("Digger", "taunt")
	_check(!taunts.is_empty(), "Keep Your Head applies its authored taunt to self")
	var reduced = ctx.effectManager.applyIncomingModifiers(digger, 10.0)
	_check(reduced < 10.0, "Keep Your Head reduces incoming damage while taunting, got %s" % str(reduced))
	var hpBeforeTick: int = int(digger.hp)
	ctx.effectManager.onTurnStart("Digger")
	_check(digger.hp > hpBeforeTick, "Keep Your Head's applied heal resolves at turn start")
	ctx = makeFight()
	ctx.fake.movesData = productionMoves
	ctx.fake.cylinderManager = FakeCylinder.new(2)
	var smoker = addActor(ctx, "Smoker", "player team", 1)
	var silenced = addActor(ctx, "Silenced", "enemy team", 2)
	ctx.resolver.resolveMove("Smoke Out", smoker, silenced)
	_check(ctx.effectManager.isSilenced("Silenced"), "Smoke Out silences the target")

	print("\n--- Ducks are buffs: no damage, effects only ---")
	ctx = makeFight()
	ctx.fake.movesData = {
		"Duck Down": { "name": "Duck Down", "category": "duck", "side": "player",
			"positions": { "type": "single", "targets": { "columns": [1, 2, 3, 4] } },
			"effects": [{ "op": "apply_effect", "effect": "heal", "amount": 2 }] }
	}
	var ducker = addActor(ctx, "Ducker", "player team", 1)
	var ally = addActor(ctx, "Ally", "player team", 2)
	ctx.resolver.resolveMove("Duck Down", ducker, ally)
	_check(ally.hp == 32, "duck deals no damage and applies its heal effect, got %d" % ally.hp)
	_check(ctx.targeting.isValidTarget({ "type": "Moves", "name": "Duck Down" }, "Ally", "Ducker"), "duck targets allies")
	var enemy = addActor(ctx, "Enemy", "enemy team", 1)
	_check(!ctx.targeting.isValidTarget({ "type": "Moves", "name": "Duck Down" }, "Enemy", "Ducker"), "duck cannot target enemies")

	print("\n--- Heal over time ticks at turn start ---")
	ctx = makeFight()
	var hotTarget = addActor(ctx, "Hot", "player team", 1)
	hotTarget.hp = 20
	ctx.effectManager.applyEffect("Hot", { "op": "apply_effect", "effect": "heal_over_time", "amount": 2, "turns": 2 })
	ctx.effectManager.onTurnStart("Hot")
	_check(hotTarget.hp == 22, "first heal tick")
	ctx.effectManager.onTurnStart("Hot")
	_check(hotTarget.hp == 24, "second heal tick")
	ctx.effectManager.onTurnStart("Hot")
	_check(hotTarget.hp == 24, "heal expires after its turns")

	print("\n--- Usable move filtering: column and silence ---")
	ctx = makeFight()
	ctx.fake.movesData = {
		"Long Shot": { "name": "Long Shot", "category": "ability", "positions": { "actorUser": [3, 4], "targets": { "columns": [1] } } },
		"Sharp": { "name": "Sharp", "category": "attack_ability", "positions": { "actorUser": [1, 2], "targets": { "columns": [1] } } },
		"Duck Down": { "name": "Duck Down", "category": "duck", "positions": { "targets": { "columns": [1] } } }
	}
	var mover = addActor(ctx, "Mover", "player team", 1)
	var usable = ctx.targeting.usableMoves(["Long Shot", "Sharp", "Duck Down"], "Mover", false, ctx.fake.movesData)
	_check(usable == ["Sharp", "Duck Down"], "out-of-column moves filtered, got %s" % [usable])
	usable = ctx.targeting.usableMoves(["Long Shot", "Sharp", "Duck Down"], "Mover", true, ctx.fake.movesData)
	_check(usable == ["Duck Down"], "silence blocks abilities but not ducks, got %s" % [usable])
	ctx.turnManager.setActorPosition("Mover", 3)
	usable = ctx.targeting.usableMoves(["Long Shot", "Sharp", "Duck Down"], "Mover", false, ctx.fake.movesData)
	_check(usable == ["Long Shot", "Duck Down"], "column filter follows repositioning, got %s" % [usable])

	print("\n--- Multi-target acts charge one cost and apply per target ---")
	ctx = makeFight()
	ctx.fake.itemsData = { "multiHeal": {
		"name": "multiHeal", "side": "player", "baseAmount": 5,
		"positions": { "type": "multi", "targets": { "columns": [1, 2, 3, 4] } }
	} }
	var multiHealer = addActor(ctx, "Healer", "player team", 1)
	multiHealer.items = ["multiHeal"]
	multiHealer.beltReservations = [{ "instanceId": "heal_stack", "combatId": "multiHeal", "quantity": 2 }]
	var allyA = addActor(ctx, "AllyA", "player team", 2)
	allyA.hp = 20
	var allyB = addActor(ctx, "AllyB", "player team", 3)
	allyB.hp = 30
	ctx.resolver.resolveItemTargets("multiHeal", multiHealer, [multiHealer, allyA, allyB])
	_check(multiHealer.hp == 35 and allyA.hp == 25 and allyB.hp == 35, "one multi-heal heals every target")
	_check(multiHealer.items.is_empty() and multiHealer.beltReservations[0].quantity == 1, "a multi-target item consumes exactly one belt use")

	ctx = makeFight()
	ctx.fake.itemsData = { "multiHeal": { "name": "multiHeal", "side": "player", "baseAmount": 5,
		"positions": { "type": "multi", "targets": { "columns": [1, 2, 3, 4] } } } }
	var spareHealer = addActor(ctx, "SpareHealer", "player team", 1)
	spareHealer.items = ["multiHeal"]
	spareHealer.beltReservations = [{ "instanceId": "heal_stack", "combatId": "multiHeal", "quantity": 1 }]
	var deadAlly = addActor(ctx, "DeadAlly", "player team", 2)
	deadAlly.hp = 0
	ctx.resolver.resolveItemTargets("multiHeal", spareHealer, [deadAlly])
	_check(spareHealer.items.size() == 1 and spareHealer.beltReservations[0].quantity == 1, "a dead-only target set consumes nothing")

	ctx = makeFight()
	ctx.fake.movesData = { "Sweep": { "name": "Sweep", "category": "attack_ability", "baseAmount": 3, "side": "enemy" } }
	var sweeper = addActor(ctx, "Sweeper", "enemy team", 1)
	sweeper.weapon = { "type": "lead", "weapon": "revolver", "baseDamage": 2 }
	var sweepA = addActor(ctx, "SweepA", "player team", 1)
	var sweepB = addActor(ctx, "SweepB", "player team", 2)
	ctx.fake.cylinderManager = FakeCylinder.new(2)
	ctx.resolver.resolveMoveTargets("Sweep", sweeper, [sweepA, sweepB])
	_check(sweepA.hp == 27 and sweepB.hp == 27, "a multi attack ability hits every target")
	_check(ctx.fake.cylinderManager.advances == 1, "a multi-target attack ability advances the Cylinder once")

	ctx = makeFight()
	ctx.fake.movesData = { "Sweep": { "name": "Sweep", "category": "attack_ability", "baseAmount": 3, "side": "enemy" } }
	var duplicatingSweeper = addActor(ctx, "DuplicatingSweeper", "enemy team", 1)
	duplicatingSweeper.weapon = { "type": "lead", "weapon": "revolver", "baseDamage": 2 }
	var fragile = addActor(ctx, "Fragile", "player team", 1)
	fragile.hp = 7
	ctx.fake.cylinderManager = FakeCylinder.new(2)
	ctx.resolver.resolveMoveTargets("Sweep", duplicatingSweeper, [fragile, fragile])
	_check(fragile.hp == 1, "a target that appears twice takes both resolved hits (taunt-per-position rule)")

	print("\n--- Phase 4: explosive belt items and Cowboy Lasso ---")
	ctx = makeFight()
	var itemPaths = ["GunpowderStick", "LiquidSkullBottle", "ShrapnelKaboom"]
	for itemPath in itemPaths:
		var holder = load("res://Data/Shootout/Items/%s.gd" % itemPath).new()
		ctx.fake.itemsData[holder.data.name] = holder.data.duplicate(true)
		holder.free()
	var cowboyHolder = load("res://Data/Shootout/Moves/Lasso.gd").new()
	ctx.fake.movesData["Lasso"] = cowboyHolder.data.duplicate(true)
	cowboyHolder.free()
	var bomber = addActor(ctx, "Bomber", "player team", 1)
	bomber.items = ["GunpowderStick", "LiquidSkullBottle", "ShrapnelKaboom"]
	var blastTarget = addActor(ctx, "BlastTarget", "enemy team", 1)
	blastTarget.stats.defense = { "style": 2, "sand": 0 }
	var secondTarget = addActor(ctx, "SecondTarget", "enemy team", 2)
	secondTarget.stats.defense = { "style": 0, "sand": 0 }
	var blastTargetHp = blastTarget.hp
	ctx.resolver.resolveItemTargets("GunpowderStick", bomber, [blastTarget, secondTarget])
	_check(blastTarget.hp == blastTargetHp - 4, "Gunpowder: 4 + Explosive 0 - 2 defense + 2 built-in piercing = 4, got %d" % (blastTargetHp - blastTarget.hp))
	_check(secondTarget.hp == 26, "Gunpowder damages every enemy without Cylinder quality")
	var liquidTarget = addActor(ctx, "LiquidTarget", "enemy team", 1)
	var liquidHp = liquidTarget.hp
	ctx.resolver.resolveItemTargets("LiquidSkullBottle", bomber, [liquidTarget])
	_check(liquidTarget.hp == liquidHp and ctx.effectManager.getEffects("LiquidTarget", "poison").size() == 1, "Liquid Skull deals no direct damage and applies Poison")
	var shrapnelTarget = addActor(ctx, "ShrapnelTarget", "enemy team", 4)
	var shrapnelHp = shrapnelTarget.hp
	ctx.resolver.resolveItemTargets("ShrapnelKaboom", bomber, [shrapnelTarget])
	_check(shrapnelTarget.hp == shrapnelHp and ctx.effectManager.getEffects("ShrapnelTarget", "bleed").size() == 1, "Shrapnel Kaboom deals no direct damage and applies Bleed")
	var lassoUser = addActor(ctx, "LassoUser", "player team", 4)
	lassoUser.weapon = { "type": "lasso", "weapon": "lasso", "baseDamage": 3 }
	lassoUser.stats.sixShootin = 99
	var lassoTarget = addActor(ctx, "LassoSnare", "enemy team", 3)
	lassoTarget.stats.defense = { "style": 20, "sand": 20 }
	var lassoHp = lassoTarget.hp
	ctx.resolver.resolveMove("Lasso", lassoUser, lassoTarget)
	_check(lassoTarget.hp == lassoHp - 3, "Cowboy Lasso hits the first three columns for fixed weapon base 3 and ignores Style/Sand, got %d" % (lassoHp - lassoTarget.hp))

	print("\n--- Positioning disruption (commit 22) ---")
	var lassoHolder = load("res://Data/Shootout/Moves/LassoYank.gd").new()
	var lassoData: Dictionary = lassoHolder.data
	lassoHolder.free()
	var chargeHolder = load("res://Data/Shootout/Moves/ShoulderCharge.gd").new()
	var chargeData: Dictionary = chargeHolder.data
	chargeHolder.free()
	_check(lassoData.get("positions", {}).get("targets", {}).get("columns", []) == [1, 2], "Lasso Yank disrupts the first two enemy positions")
	_check(lassoData.get("positions", {}).get("actorUser", []) == [2, 3], "Lasso Yank works from the Line Rider's columns")
	_check(chargeData.get("positions", {}).get("targets", {}).get("columns", []) == [2, 3], "Shoulder Charge disrupts the second and third enemy positions")
	_check(chargeData.get("positions", {}).get("actorUser", []) == [1], "Shoulder Charge works from the Bulldozer's front column")

	ctx = makeFight()
	ctx.fake.movesData = { "Lasso Yank": lassoData, "Shoulder Charge": chargeData }
	var rider = addActor(ctx, "Rider", "player team", 2)
	var frontline = addActor(ctx, "Frontline", "enemy team", 1)
	var second = addActor(ctx, "Second", "enemy team", 2)
	ctx.resolver.resolveMove("Lasso Yank", rider, frontline)
	_check(ctx.turnManager.getActorPosition("Frontline") == 2, "the shoved target leaves its firing column, got %d" % ctx.turnManager.getActorPosition("Frontline"))
	_check(ctx.turnManager.getActorPosition("Second") == 1, "the squeeze move pushes the displaced ally forward, got %d" % ctx.turnManager.getActorPosition("Second"))
	_check(frontline.position == Vector2(20, 0) and second.position == Vector2(10, 0), "both displaced fighters moved on screen")
	_check(frontline.hp == 30 and rider.hp == 30, "disruption deals no damage")

	ctx = makeFight()
	var pusher = addActor(ctx, "Pusher", "player team", 2)
	var edgeBack = addActor(ctx, "EdgeBack", "enemy team", 4)
	var edgeFront = addActor(ctx, "EdgeFront", "enemy team", 1)
	var shoveBack := { "op": "disrupt_position", "direction": "backward", "amount": 1 }
	var shoveForward := { "op": "disrupt_position", "direction": "forward", "amount": 1 }
	_check(ctx.effectManager.disruptDestination("EdgeBack", shoveBack) == -1, "a shove past the back edge has no destination")
	_check(ctx.effectManager.disruptDestination("EdgeFront", shoveForward) == -1, "a shove past the front edge has no destination")
	_check(!ctx.effectManager.disruptPosition("EdgeBack", shoveBack), "a shove past the back edge does nothing")
	_check(!ctx.effectManager.disruptPosition("EdgeFront", shoveForward), "a shove past the front edge does nothing")
	_check(ctx.turnManager.getActorPosition("EdgeBack") == 4 and ctx.turnManager.getActorPosition("EdgeFront") == 1, "edge shoves leave the row untouched")
	ctx.effectManager.applyEffect("EdgeBack", shoveForward, pusher.name)
	_check(ctx.turnManager.getActorPosition("EdgeBack") == 3, "a forward shove moves the target toward the front, got %d" % ctx.turnManager.getActorPosition("EdgeBack"))

	ctx = makeFight()
	var strongPusher = addActor(ctx, "StrongPusher", "player team", 2)
	var deepTarget = addActor(ctx, "DeepTarget", "enemy team", 1)
	addActor(ctx, "MiddleA", "enemy team", 2)
	addActor(ctx, "MiddleB", "enemy team", 3)
	ctx.effectManager.applyEffect("DeepTarget", { "op": "disrupt_position", "direction": "backward", "amount": 2 }, strongPusher.name)
	_check(ctx.turnManager.getActorPosition("DeepTarget") == 3, "a two-column shove moves the target two positions, got %d" % ctx.turnManager.getActorPosition("DeepTarget"))
	_check(ctx.turnManager.getActorPosition("MiddleA") == 1 and ctx.turnManager.getActorPosition("MiddleB") == 2, "the displaced chain fills the vacated span (squeeze), got %d/%d" % [ctx.turnManager.getActorPosition("MiddleA"), ctx.turnManager.getActorPosition("MiddleB")])

	ctx = makeFight()
	ctx.fake.cylinderManager = FakeClassRegistry.new()
	ctx.fake.cylinderManager.classesData = { "Bottle Courage Bulldozer": { "name": "Bottle Courage Bulldozer", "positionImmune": true } }
	var linebacker = addActor(ctx, "Linebacker", "enemy team", 1)
	linebacker.characterClass = "Bottle Courage Bulldozer"
	var shover = addActor(ctx, "Shover", "player team", 2)
	_check(ctx.effectManager.hasPositionImmunity(linebacker), "the Bulldozer class refuses disruption")
	_check(ctx.effectManager.disruptDestination("Linebacker", shoveBack) == -1, "an immune target has no disruption destination")
	ctx.effectManager.applyEffect("Linebacker", shoveBack, shover.name)
	_check(ctx.turnManager.getActorPosition("Linebacker") == 1, "an immune target stays in its column")

	ctx = makeFight()
	ctx.fake.movesData = { "Lasso Yank": lassoData }
	var yankingRider = addActor(ctx, "YankingRider", "player team", 2)
	var guarded = addActor(ctx, "Guarded", "enemy team", 1)
	var taunter = addActor(ctx, "Taunter", "enemy team", 3)
	ctx.effectManager.applyEffect("Taunter", { "op": "apply_effect", "effect": "taunt", "positions": [1], "rounds": 2 }, "Taunter")
	_check(ctx.effectManager.redirectTauntSet("player team", ["Guarded"]) == ["Taunter"], "a shove aimed at a taunted position redirects to the taunter")
	ctx.resolver.resolveMove("Lasso Yank", yankingRider, taunter)
	_check(ctx.turnManager.getActorPosition("Guarded") == 1, "the protected fighter keeps its column")
	_check(ctx.turnManager.getActorPosition("Taunter") == 4, "the taunter takes the shove instead, got %d" % ctx.turnManager.getActorPosition("Taunter"))

	guarded.hp = 0
	_check(ctx.effectManager.disruptDestination("Guarded", shoveBack) == -1, "a dead target has no disruption destination")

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
