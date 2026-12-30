extends SceneTree

## Headless validation for the Effects system (Docs/System Design/Shootout/Effects.md).
## Run with: godot --headless --script res://Tests/TestEffects.gd

const EffectManagerScript = preload("res://Shootout/ShootoutEffectManager.gd")

var failures = 0
var _owned_nodes: Array = []


class FakeActor:
	extends Node2D
	var actorName = ""
	var hp = 30
	var mxHp = 30
	var baseFightMxHp = 30
	var stats = { "resistances": { "bleed": 0.0, "poison": 0.0 } }
	var characterClass = null


class FakeTurnManager:
	extends RefCounted
	var shootoutActors = {
		"player team": { "Tank": { "actorPosition": 1 }, "Weak": { "actorPosition": 2 } },
		"enemy team": { "Rat": { "actorPosition": 1 } }
	}
	func getActorPosition(actorName: String) -> int:
		for side in shootoutActors:
			if shootoutActors[side].has(actorName):
				return int(shootoutActors[side][actorName].actorPosition)
		return -1
	func setActorPosition(actorName: String, column: int) -> bool:
		column = clampi(column, 1, 4)
		for side in shootoutActors:
			if shootoutActors[side].has(actorName):
				if int(shootoutActors[side][actorName].actorPosition) == column:
					return false
				shootoutActors[side][actorName].actorPosition = column
				return true
		return false


class FakeCylinderManager:
	extends RefCounted
	var applied = []
	var classesData = {}
	func _init():
		applied = []
	func applyCylinderModifier(actorName, modifier):
		applied.append({ "actorName": actorName, "modifier": modifier })


class FakeShootout:
	extends Node2D
	var actors = {}
	var turnManager = FakeTurnManager.new()
	var cylinderManager = FakeCylinderManager.new()
	var damageNumbers = []
	var manager = null
	# Combat RNG seam: null keeps the global-RNG fallback paths hot.
	var combatRng = null
	func _init():
		actors = {}
		damageNumbers = []
	func getActor(actorName):
		return actors.get(actorName, null)
	func spawnDamageNumber(label, _color, _position):
		damageNumbers.append(str(label))
	func getEffectiveMxHp(actor) -> int:
		return maxi(1, int(actor.baseFightMxHp) + int(manager.getStatModifier(actor.name, "mxHp", 0)))
	func reconcileAllMxHp() -> void:
		for actor in actors.values():
			var previous = int(actor.mxHp)
			var effective = getEffectiveMxHp(actor)
			actor.mxHp = effective
			if int(actor.hp) >= previous or int(actor.hp) > effective:
				actor.hp = effective


func _init() -> void:
	call_deferred("_run")


func makeManager() -> Dictionary:
	var fake = FakeShootout.new()
	root.add_child(fake)
	_owned_nodes.append(fake)
	var manager = EffectManagerScript.new()
	manager.init(fake)
	fake.manager = manager
	manager.statsChanged.connect(fake.reconcileAllMxHp)
	for actorName in ["Tank", "Weak", "Rat"]:
		var actor = FakeActor.new()
		actor.name = actorName
		actor.actorName = actorName
		# Default Dictionary members are shared between class instances; duplicate first.
		actor.stats = actor.stats.duplicate(true)
		fake.actors[actorName] = actor
		_owned_nodes.append(actor)
	return { "fake": fake, "manager": manager }


func _run() -> void:
	print("--- Bleed: combined stacks, two stacks per damage ---")
	var ctx = makeManager()
	var fake = ctx.fake
	var manager = ctx.manager
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "bleed", "amount": 1 }, "Rat")
	manager.onTurnStart("Weak")
	_check(fake.actors["Weak"].hp == 30, "one bleed stack deals no damage")
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "bleed", "amount": 1 }, "Rat")
	manager.onTurnStart("Weak")
	_check(fake.actors["Weak"].hp == 29, "two bleed stacks deal one damage, got %d" % (30 - fake.actors["Weak"].hp))
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "bleed", "amount": 3 }, "Rat")
	manager.onTurnStart("Weak")
	_check(fake.actors["Weak"].hp == 27, "five bleed stacks deal floor(5/2) = 2 damage, got %d" % (29 - fake.actors["Weak"].hp))
	manager.cleanse("Weak", "bleed", 2)
	manager.onTurnStart("Weak")
	_check(fake.actors["Weak"].hp == 26, "cleansing two stacks leaves three, dealing one damage, got %d" % (27 - fake.actors["Weak"].hp))
	manager.cleanse("Weak", "bleed", 3)
	manager.onTurnStart("Weak")
	_check(fake.actors["Weak"].hp == 26, "cleansed bleed stops ticking")
	_check(manager.getEffects("Weak", "bleed").is_empty(), "cleansing every stack removes the effect")

	print("\n--- Bleed resistance and healing ---")
	ctx = makeManager()
	fake = ctx.fake
	manager = ctx.manager
	fake.actors["Weak"].stats.resistances.bleed = 0.5
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "bleed", "amount": 4 }, "Rat")
	manager.onTurnStart("Weak")
	_check(fake.actors["Weak"].hp == 29, "50%% bleed resistance halves the two damage to one, got %d" % (30 - fake.actors["Weak"].hp))
	manager.healActor("Weak", 5)
	_check(fake.actors["Weak"].hp == 30, "healing restores HP")
	manager.onTurnStart("Weak")
	_check(fake.actors["Weak"].hp == 30, "healing removed the bleed stacks through the cleanse path")
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "bleed", "amount": 5 }, "Rat")
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "bleed", "amount": 1 }, "Rat")
	manager.cleanse("Weak", "bleed", 1)
	_check(int(manager.getEffects("Weak", "bleed")[0].get("stacks", 0)) == 4, "cleanse removes from the largest stack entry")

	print("\n--- Bleed death during the tick ---")
	ctx = makeManager()
	fake = ctx.fake
	manager = ctx.manager
	fake.actors["Weak"].hp = 1
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "bleed", "amount": 2 }, "Rat")
	manager.onTurnStart("Weak")
	_check(fake.actors["Weak"].hp <= 0, "a bleed tick can drop the actor to zero for the death sweep")

	print("\n--- Poison: one pooled stack, round-up ticks, shared duration ---")
	ctx = makeManager()
	fake = ctx.fake
	manager = ctx.manager
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "poison", "amount": 3, "rounds": 3 }, "Rat")
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "poison", "amount": 2, "rounds": 2 }, "Rat")
	var pool = manager.getEffects("Weak", "poison")
	_check(pool.size() == 1 and int(pool[0].amount) == 5 and int(pool[0].roundsLeft) == 5, "Poison pools damage and additive duration into one stack")
	fake.actors["Weak"].stats["resistances"]["poison"] = 0.5
	manager.onRoundStart()
	_check(fake.actors["Weak"].hp == 27, "50%% resistance reduces total 5 and rounds 2.5 up to 3, got %d" % (30 - fake.actors["Weak"].hp))
	manager.onRoundEnd()
	pool = manager.getEffects("Weak", "poison")
	_check(int(pool[0].amount) == 3 and int(pool[0].roundsLeft) == 4, "round-end wear-off and rounds countdown preserve the pool")
	manager.cleanse("Weak", "poison", 1)
	pool = manager.getEffects("Weak", "poison")
	_check(pool.size() == 1 and int(pool[0].amount) == 1, "cleanse removes half rounded up, leaving one damage")
	manager.cleanse("Weak", "poison", 1)
	_check(manager.getEffects("Weak", "poison").is_empty(), "minimum-one cleanse removes the last damage")
	fake.actors["Weak"].stats["resistances"]["poison"] = 1.0
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "poison", "amount": 3, "rounds": 1 }, "Rat")
	var hpBefore = fake.actors["Weak"].hp
	manager.onRoundStart()
	_check(fake.actors["Weak"].hp == hpBefore, "100%% resistance yields zero round-start damage")
	manager.onRoundEnd()
	_check(manager.getEffects("Weak", "poison").is_empty(), "Poison still expires at its preserved rounds count")
	fake.actors["Weak"].stats["resistances"]["poison"] = 0.0

	print("\n--- Poison duration ---")
	ctx = makeManager()
	fake = ctx.fake
	manager = ctx.manager
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "poison", "amount": 3, "rounds": 1 }, "Rat")
	manager.onRoundStart()
	_check(fake.actors["Weak"].hp == 27, "timed poison ticks")
	manager.onRoundEnd()
	_check(manager.getEffects("Weak", "poison").is_empty(), "poison with rounds: 1 expires at round end")

	print("\n--- Mark: primes one Round, bonus damage consumes it ---")
	ctx = makeManager()
	fake = ctx.fake
	manager = ctx.manager
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "mark", "extraDamage": 4, "effects": [{ "op": "apply_effect", "effect": "bleed", "amount": 2 }] }, "Rat")
	_check(manager.applyIncomingModifiers(fake.actors["Weak"], 10.0, "lead") == 10.0, "priming mark does not trigger")
	manager.onRoundEnd()
	_check(manager.applyIncomingModifiers(fake.actors["Weak"], 10.0, "lead") == 14.0, "active mark adds its bonus damage")
	_check(manager.getEffects("Weak", "bleed").size() == 1, "mark applies its follow-up effects")
	_check(manager.getEffects("Weak", "mark").is_empty(), "triggering consumes the mark")
	_check(manager.applyIncomingModifiers(fake.actors["Weak"], 10.0, "lead") == 10.0, "consumed mark does not trigger again")

	print("\n--- Mark expiry ---")
	ctx = makeManager()
	fake = ctx.fake
	manager = ctx.manager
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "mark", "extraDamage": 4, "rounds": 1 }, "Rat")
	manager.onRoundEnd()
	_check(manager.getEffects("Weak", "mark").is_empty(), "untriggered mark expires after its rounds")
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "mark", "extraDamage": 4 }, "Rat")
	manager.cleanse("Weak", "mark", 1)
	_check(manager.getEffects("Weak", "mark").is_empty(), "marks can be cleansed")

	print("\n--- Damage type mark ---")
	ctx = makeManager()
	fake = ctx.fake
	manager = ctx.manager
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "damage_type_mark", "damageType": "lead", "extraDamage": 2 }, "Rat")
	_check(manager.applyIncomingModifiers(fake.actors["Weak"], 10.0, "lead") == 12.0, "matching damage type gets the bonus")
	_check(manager.applyIncomingModifiers(fake.actors["Weak"], 10.0, "explosive") == 10.0, "other damage types are unaffected")
	manager.onRoundEnd()
	_check(manager.getEffects("Weak", "damage_type_mark").is_empty(), "damage type marks last one Round")

	print("\n--- Piercing caps at the blocked amount ---")
	ctx = makeManager()
	fake = ctx.fake
	manager = ctx.manager
	manager.applyEffect("Tank", { "op": "apply_effect", "effect": "piercing", "damageType": "style", "amount": 10, "turns": 1 }, "Tank")
	_check(manager.applyOutgoingModifiers(fake.actors["Tank"], 6.0, 4.0, "style") == 10.0, "typed piercing reclaims only the blocked amount (4), got %f" % manager.applyOutgoingModifiers(fake.actors["Tank"], 6.0, 4.0, "style"))
	_check(manager.applyOutgoingModifiers(fake.actors["Tank"], 6.0, 4.0, "lead") == 6.0, "mismatched typed piercing does not enter another damage pool")
	_check(manager.applyOutgoingModifiers(fake.actors["Tank"], 6.0, 0.0, "style") == 6.0, "nothing blocked, nothing pierced")
	manager.applyEffect("Tank", { "op": "apply_effect", "effect": "decrease", "damageType": "style", "amount": 2, "turns": 2 }, "Rat")
	_check(manager.applyOutgoingModifiers(fake.actors["Tank"], 6.0, 0.0, "style") == 4.0, "matching typed damage decrease subtracts flat")
	_check(manager.applyOutgoingModifiers(fake.actors["Tank"], 6.0, 0.0, "explosive") == 6.0, "mismatched typed decrease does not apply")
	manager.onTurnEnd("Tank")
	_check(manager.getEffects("Tank", "piercing").is_empty(), "piercing expires after its turns")
	_check(manager.getEffects("Tank", "decrease").size() == 1, "typed decrease still has turns left")
	manager.onTurnEnd("Tank")
	_check(manager.getEffects("Tank", "decrease").is_empty(), "decrease expires too")

	print("\n--- Taunt redirect ---")
	ctx = makeManager()
	fake = ctx.fake
	manager = ctx.manager
	manager.applyEffect("Tank", { "op": "apply_effect", "effect": "taunt", "positions": [2], "rounds": 2 }, "Tank")
	_check(manager.redirectTaunt("enemy team", "Weak") == "Tank", "attack on a taunted position redirects to the caster")
	_check(manager.redirectTaunt("enemy team", "Tank") == "", "the caster is not redirected to themselves")
	_check(manager.redirectTaunt("player team", "Weak") == "", "friendly attacks are not redirected")
	_check(manager.redirectTaunt("enemy team", "Rat") == "", "attacks outside protected positions are not redirected")
	manager.onRoundEnd()
	manager.onRoundEnd()
	_check(manager.redirectTaunt("enemy team", "Weak") == "", "taunt expires after its Rounds")
	manager.applyEffect("Tank", { "op": "apply_effect", "effect": "taunt", "rounds": 2 }, "Tank")
	_check(manager.redirectTaunt("enemy team", "Weak") == "Tank", "taunt without positions protects current ally positions")

	# Decided Open Question 4: a target set redirects each protected position
	# separately, so the caster appears once per hit position.
	fake.turnManager.shootoutActors["player team"]["Weak2"] = { "actorPosition": 3 }
	var weakTwo = FakeActor.new()
	weakTwo.name = "Weak2"
	weakTwo.actorName = "Weak2"
	weakTwo.stats = weakTwo.stats.duplicate(true)
	fake.actors["Weak2"] = weakTwo
	_owned_nodes.append(weakTwo)
	manager.applyEffect("Tank", { "op": "apply_effect", "effect": "taunt", "positions": [2, 3], "rounds": 2 }, "Tank")
	var redirected = manager.redirectTauntSet("enemy team", ["Weak", "Weak2", "Rat"])
	_check(redirected == ["Tank", "Tank", "Rat"], "a multi-target set redirects once per protected position, got %s" % [redirected])
	_check(manager.redirectTauntSet("player team", ["Weak", "Weak2"]) == ["Weak", "Weak2"], "friendly sets are never redirected")

	print("\n--- Silence ---")
	ctx = makeManager()
	fake = ctx.fake
	manager = ctx.manager
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "silence", "turns": 2 }, "Rat")
	_check(manager.isSilenced("Weak"), "silenced actor is detected")
	_check(!manager.isSilenced("Tank"), "other actors are unaffected")
	manager.onTurnEnd("Weak")
	_check(manager.isSilenced("Weak"), "silence still active after one turn")
	manager.onTurnEnd("Weak")
	_check(!manager.isSilenced("Weak"), "silence expires after its turns")

	print("\n--- Flat stat modifiers stack and expire ---")
	ctx = makeManager()
	fake = ctx.fake
	manager = ctx.manager
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "stat_modifier", "stat": "highTailin", "amount": 2, "turns": 2 }, "Rat")
	_check(manager.getStatModifier("Weak", "highTailin", 6) == 8, "effect modifier adds to High Tailin")
	_check(manager.getStatModifier("Weak", "sixShootin", 3) == 3, "an unrelated stat is unaffected")
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "stat_modifier", "stat": "highTailin", "amount": 1, "turns": 3 }, "Rat")
	_check(manager.getStatModifier("Weak", "highTailin", 6) == 9, "stat modifiers stack")
	manager.onTurnEnd("Weak")
	manager.onTurnEnd("Weak")
	_check(manager.getStatModifier("Weak", "highTailin", 6) == 7, "the short-lived modifier expires, the longer one remains")
	manager.onTurnEnd("Weak")
	_check(manager.getStatModifier("Weak", "highTailin", 6) == 6, "all stat modifiers expire")
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "stat_modifier", "stat": "damageTakenReduction", "amount": 10 }, "Rat")
	_check(manager.getStatModifier("Weak", "highTailin", 6) == 6, "a percent path is rejected before it becomes a flat modifier")

	print("\n--- Phase 3: mxHp modifiers reconcile, cleanse and source-death cleanup ---")
	ctx = makeManager()
	fake = ctx.fake
	manager = ctx.manager
	var mxTarget = fake.actors["Tank"]
	manager.applyEffect("Tank", { "op": "apply_effect", "effect": "stat_modifier", "stat": "mxHp", "amount": 4, "turns": 2 }, "Buffer")
	_check(mxTarget.mxHp == 34 and mxTarget.hp == 34, "mxHp effect raises max and current HP at full health, got %d/%d" % [mxTarget.hp, mxTarget.mxHp])
	manager.applyEffect("Tank", { "op": "apply_effect", "effect": "stat_modifier", "stat": "mxHp", "amount": 2, "turns": 2 }, "Buffer")
	_check(mxTarget.mxHp == 36 and mxTarget.hp == 36, "mxHp modifiers stack")
	mxTarget.hp = 20
	manager.applyEffect("Tank", { "op": "apply_effect", "effect": "stat_modifier", "stat": "mxHp", "amount": -100, "turns": 2 }, "Buffer")
	_check(mxTarget.mxHp == 1 and mxTarget.hp == 1, "MxHP floors at 1 and current HP clamps to it")
	manager.cleanse("Tank", "stat_modifier", 9)
	_check(mxTarget.mxHp == 30 and mxTarget.hp == 30, "cleansing all mxHp modifiers restores base MxHP and full HP")
	manager.applyEffect("Tank", { "op": "apply_effect", "effect": "stat_modifier", "stat": "mxHp", "amount": 5 }, "Rat")
	_check(mxTarget.mxHp == 35, "source-owned mxHp modifier is active")
	manager.unregisterActor("Rat")
	_check(mxTarget.mxHp == 30 and mxTarget.hp == 30, "source death removes its mxHp modifier and reconciles")

	print("\n--- Positioning disruption (commit 22) ---")
	ctx = makeManager()
	fake = ctx.fake
	manager = ctx.manager
	fake.turnManager.shootoutActors["enemy team"]["Shovable"] = { "actorPosition": 2 }
	var shovable = FakeActor.new()
	shovable.name = "Shovable"
	shovable.actorName = "Shovable"
	fake.actors["Shovable"] = shovable
	_owned_nodes.append(shovable)
	var shoveBack := { "op": "disrupt_position", "direction": "backward", "amount": 1 }
	_check(manager.disruptDestination("Shovable", shoveBack) == 3, "the shove destination is one column back, got %d" % manager.disruptDestination("Shovable", shoveBack))
	manager.applyEffect("Shovable", shoveBack, "Rat")
	_check(fake.turnManager.getActorPosition("Shovable") == 3, "applying the effect moves the target, got %d" % fake.turnManager.getActorPosition("Shovable"))
	fake.turnManager.shootoutActors["enemy team"]["Shovable"].actorPosition = 4
	_check(manager.disruptDestination("Shovable", shoveBack) == -1, "the row's back edge has no destination")
	_check(!manager.disruptPosition("Shovable", shoveBack), "an edge shove does nothing")
	_check(fake.turnManager.getActorPosition("Shovable") == 4, "the edge shove leaves the column alone")
	manager.applyEffect("Tank", { "op": "apply_effect", "effect": "taunt", "positions": [4], "rounds": 2 }, "Tank")
	_check(manager.redirectTauntSet("enemy team", ["Shovable"]) == ["Tank"], "a shove aimed at a taunted position redirects to the taunter")
	fake.cylinderManager.classesData = { "Bottle Courage Bulldozer": { "positionImmune": true } }
	shovable.characterClass = "Bottle Courage Bulldozer"
	_check(manager.hasPositionImmunity(shovable), "the Bulldozer class is immune to disruption")
	_check(manager.disruptDestination("Shovable", shoveBack) == -1, "an immune target has no destination")
	fake.turnManager.shootoutActors["enemy team"].erase("Shovable")
	fake.actors.erase("Shovable")
	shovable.free()

	print("\n--- Taunt defensive buffs ---")
	ctx = makeManager()
	fake = ctx.fake
	manager = ctx.manager
	fake.actors["Tank"].hp = 20
	manager.applyEffect("Tank", { "op": "apply_effect", "effect": "taunt", "positions": [2], "rounds": 3, "damageTakenReduction": 50, "mxHpHealPerTurn": 3 }, "Tank")
	_check(manager.tauntDamageReduction("Tank") == 50 and manager.tauntHealPerTurn("Tank") == 3, "authored taunt defensive buffs are readable")
	manager.onTurnStart("Tank")
	_check(fake.actors["Tank"].hp == 23, "taunting heals MxHp at the caster's turn start")
	_check(manager.applyIncomingModifiers(fake.actors["Tank"], 10.0) == 5.0, "incoming damage is reduced while taunting")
	manager.onRoundEnd()
	manager.onRoundEnd()
	manager.onRoundEnd()
	_check(manager.getTaunt("Tank").is_empty(), "taunt buffs expire with the taunt")
	_check(manager.tauntDamageReduction("Tank") == 0 and manager.tauntHealPerTurn("Tank") == 0, "expired taunt grants no defensive buffs")

	print("\n--- Cylinder effect delegates to the cylinder manager ---")
	manager.applyEffect("Weak", { "op": "modify_cylinder", "chambers": [1], "amount": -1 }, "Rat")
	_check(fake.cylinderManager.applied.size() == 1 and fake.cylinderManager.applied[0].modifier.amount == -1, "modify_cylinder delegates")
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "cylinder", "chambers": "all", "amount": 1 }, "Rat")
	_check(fake.cylinderManager.applied.size() == 2, "apply_effect cylinder delegates too")

	print("\n--- Equipment affix support (commit 12) ---")
	ctx = makeManager()
	fake = ctx.fake
	manager = ctx.manager
	fake.actors["Weak"].stats["silenceImmunity"] = 1
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "silence", "turns": 2 }, "Rat")
	_check(!manager.isSilenced("Weak"), "silenceImmunity gear refuses the silence")
	fake.actors["Weak"].stats["silenceImmunity"] = 0
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "silence", "turns": 2 }, "Rat")
	_check(manager.isSilenced("Weak"), "without the gear the silence lands")

	fake.actors["Tank"].stats["damagePiercing"] = 3
	_check(manager.applyOutgoingModifiers(fake.actors["Tank"], 6.0, 2.0) == 8.0, "equipment piercing caps at the blocked amount, got %f" % manager.applyOutgoingModifiers(fake.actors["Tank"], 6.0, 2.0))
	_check(manager.applyOutgoingModifiers(fake.actors["Tank"], 6.0, 0.0) == 6.0, "equipment piercing without blocked damage reclaims nothing")
	fake.actors["Tank"].stats["damagePiercing"] = 0

	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "mark", "extraDamage": 3 }, "Rat")
	fake.actors["Tank"].stats["damageVsMarked"] = 4
	_check(manager.applyIncomingModifiers(fake.actors["Weak"], 10.0, "explosive", false, fake.actors["Tank"]) == 14.0, "damageVsMarked applies to a primed mark without consuming it")
	_check(manager.getEffects("Weak", "mark").size() == 1, "read-only incoming preview leaves the primed mark intact")
	manager.commitIncomingEffects(fake.actors["Weak"], "explosive", fake.actors["Tank"])
	_check(manager.getEffects("Weak", "mark").size() == 1, "primed mark is not consumed by a hit")
	fake.actors["Tank"].stats["damageVsMarked"] = 0
	manager.cleanse("Weak", "mark", 9)

	fake.actors["Tank"].stats["damageVsMarked"] = 4
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "damage_type_mark", "damageType": "lead", "extraDamage": 2 }, "Rat")
	_check(manager.applyIncomingModifiers(fake.actors["Weak"], 10.0, "lead", true, fake.actors["Tank"]) == 16.0, "damageVsMarked gear adds flat damage against a marked target")
	_check(manager.applyIncomingModifiers(fake.actors["Weak"], 10.0, "explosive", true, fake.actors["Tank"]) == 14.0, "unmatched type gets no type-mark bonus, but damageVsMarked applies to all marks")
	fake.actors["Tank"].stats["damageVsMarked"] = 0
	_check(manager.applyIncomingModifiers(fake.actors["Weak"], 10.0, "lead", true, fake.actors["Tank"]) == 12.0, "without the gear only the mark's own bonus applies")

	ctx = makeManager()
	fake = ctx.fake
	manager = ctx.manager
	fake.actors["Tank"].stats["damageTakenReduction"] = 30
	fake.actors["Tank"].stats["damageTakenReductionTaunting"] = 40
	_check(manager.applyIncomingModifiers(fake.actors["Tank"], 10.0) == 7.0, "equipment reduction applies without a taunt, the taunting-only share waits")
	manager.applyEffect("Tank", { "op": "apply_effect", "effect": "taunt", "positions": [2], "rounds": 2 }, "Tank")
	_check(is_equal_approx(manager.applyIncomingModifiers(fake.actors["Tank"], 10.0), 3.0), "taunting adds the equipment share to the authored reduction (70%)")
	fake.actors["Tank"].stats["damageTakenReduction"] = 60
	fake.actors["Tank"].stats["damageTakenReductionTaunting"] = 50
	_check(is_equal_approx(manager.applyIncomingModifiers(fake.actors["Tank"], 10.0), 1.0), "the combined reduction clamps at 90 percent")
	fake.actors["Tank"].hp = 20
	fake.actors["Tank"].stats["mxHpHealTauntingPerTurn"] = 2
	manager.onTurnStart("Tank")
	_check(fake.actors["Tank"].hp == 22, "mxHpHealTauntingPerTurn gear heals while taunting")
	manager.onRoundEnd()
	manager.onRoundEnd()
	_check(manager.getTaunt("Tank").is_empty(), "the taunt expires")
	_check(manager.applyIncomingModifiers(fake.actors["Tank"], 10.0) == 4.0, "expired taunt keeps only the always-on reduction")
	manager.onTurnStart("Tank")
	_check(fake.actors["Tank"].hp == 22, "expired taunt stops the taunting-only heal")

	print("\n--- Seeded random cleanses are reproducible (commit 13) ---")
	ctx = makeManager()
	fake = ctx.fake
	manager = ctx.manager
	fake.actors["Weak"].stats["silenceImmunity"] = 0
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "bleed", "amount": 1 }, "Rat")
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "poison", "amount": 1 }, "Rat")
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "mark", "extraDamage": 1 }, "Rat")
	fake.combatRng = RandomNumberGenerator.new()
	fake.combatRng.seed = 909
	var cleanseSequence = []
	for i in 3:
		manager.cleanse("Weak", "random", 1)
		cleanseSequence.append(str(manager.getEffects("Weak", "bleed").size()) + "/" + str(manager.getEffects("Weak", "poison").size()) + "/" + str(manager.getEffects("Weak", "mark").size()))
		manager.applyEffect("Weak", { "op": "apply_effect", "effect": "bleed", "amount": 1 }, "Rat")
		manager.applyEffect("Weak", { "op": "apply_effect", "effect": "poison", "amount": 1 }, "Rat")
		manager.applyEffect("Weak", { "op": "apply_effect", "effect": "mark", "extraDamage": 1 }, "Rat")
	manager.cleanse("Weak", "bleed", 99)
	manager.cleanse("Weak", "poison", 99)
	manager.cleanse("Weak", "mark", 99)
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "bleed", "amount": 1 }, "Rat")
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "poison", "amount": 1 }, "Rat")
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "mark", "extraDamage": 1 }, "Rat")
	fake.combatRng = RandomNumberGenerator.new()
	fake.combatRng.seed = 909
	var replaySequence = []
	for i in 3:
		manager.cleanse("Weak", "random", 1)
		replaySequence.append(str(manager.getEffects("Weak", "bleed").size()) + "/" + str(manager.getEffects("Weak", "poison").size()) + "/" + str(manager.getEffects("Weak", "mark").size()))
		manager.applyEffect("Weak", { "op": "apply_effect", "effect": "bleed", "amount": 1 }, "Rat")
		manager.applyEffect("Weak", { "op": "apply_effect", "effect": "poison", "amount": 1 }, "Rat")
		manager.applyEffect("Weak", { "op": "apply_effect", "effect": "mark", "extraDamage": 1 }, "Rat")
	_check(cleanseSequence == replaySequence, "the same seed replays the same random-cleanse sequence, got %s vs %s" % [cleanseSequence, replaySequence])

	print("\n--- Death cleanup ---")
	ctx = makeManager()
	fake = ctx.fake
	manager = ctx.manager
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "mark", "extraDamage": 4 }, "Rat")
	manager.applyEffect("Tank", { "op": "apply_effect", "effect": "taunt", "positions": [2], "rounds": 3 }, "Tank")
	manager.unregisterActor("Rat")
	_check(manager.getEffects("Weak", "mark").is_empty(), "marks sourced by the dead actor are removed")
	manager.unregisterActor("Tank")
	_check(manager.redirectTaunt("enemy team", "Weak") == "", "taunts whose caster died are removed")

	print("\n--- Production item and Move effect payloads (Phase C2) ---")
	ctx = makeManager()
	fake = ctx.fake
	manager = ctx.manager
	var productionPayloads := {}
	for payloadPath in [
		"res://Data/Shootout/Items/Laudanum.gd",
		"res://Data/Shootout/Items/SmellingSalts.gd",
		"res://Data/Shootout/Items/NettlePouch.gd",
		"res://Data/Shootout/Moves/KeepYourHead.gd",
		"res://Data/Shootout/Moves/SmokeOut.gd",
	]:
		var payloadHolder = load(payloadPath).new()
		productionPayloads[str(payloadHolder.data.name)] = payloadHolder.data.get("effects", [])
		payloadHolder.free()
	_check(!productionPayloads["Laudanum"].is_empty() and !productionPayloads["SmellingSalts"].is_empty() and !productionPayloads["NettlePouch"].is_empty() and !productionPayloads["Keep Your Head"].is_empty() and !productionPayloads["Smoke Out"].is_empty(), "every new content payload authors effect data")
	fake.actors["Weak"].hp = 20
	for effect in productionPayloads["Laudanum"]:
		manager.applyEffect("Weak", effect, "Weak")
	manager.onTurnStart("Weak")
	_check(fake.actors["Weak"].hp == 22, "Laudanum heals over time through the effect manager, got %d" % fake.actors["Weak"].hp)
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "bleed", "amount": 4 }, "Rat")
	manager.applyEffect("Weak", { "op": "apply_effect", "effect": "poison", "amount": 2, "rounds": 3 }, "Rat")
	for effect in productionPayloads["SmellingSalts"]:
		manager.applyEffect("Weak", effect, "Weak")
	_check(manager.getEffects("Weak", "bleed").is_empty() and manager.getEffects("Weak", "poison").is_empty(), "Smelling Salts clears both afflictions through the effect manager")
	for effect in productionPayloads["NettlePouch"]:
		manager.applyEffect("Weak", effect, "Weak")
	_check(!manager.getEffects("Weak", "poison").is_empty() and !manager.getEffects("Weak", "bleed").is_empty(), "Nettle Pouch applies poison and bleed through the effect manager")
	for effect in productionPayloads["Keep Your Head"]:
		manager.applyEffect("Weak", effect, "Weak")
	_check(manager.tauntDamageReduction("Weak") == 25 and manager.tauntHealPerTurn("Weak") == 1, "Keep Your Head taunt buffs are readable through the effect manager")
	for effect in productionPayloads["Smoke Out"]:
		manager.applyEffect("Weak", effect, "Rat")
	_check(manager.isSilenced("Weak"), "Smoke Out applies silence through the effect manager")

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
