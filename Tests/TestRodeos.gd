extends SceneTree

## Headless validation for the Rodeo system.
## Run with: godot --headless --script res://Tests/TestRodeos.gd

const RodeoManagerScript = preload("res://Shootout/ShootoutRodeoManager.gd")

const KNOWN_TRIGGERS = ["fight_start", "fight_end", "round_start", "round_end", "turn_start", "turn_end", "always"]
const KNOWN_OPS = ["modify_stat", "move_position", "heal", "modify_loot", "apply_effect", "cleanse_effect", "modify_cylinder", "set_hit_quality_floor", "prevent_effect", "refresh_items"]

var failures = 0
var _owned_nodes: Array = []


class FakeActor:
	extends Node2D
	var actorName = ""
	var rodeo = null
	var hp = 10
	var mxHp = 10
	var baseFightMxHp = 10
	var stats = { "highTailin": 6 }


class FakeTurnManager:
	extends RefCounted
	var shootoutActors = { "player team": {}, "enemy team": {} }
	var roundNumber = 1
	func getRoundNumber() -> int:
		return roundNumber


class FakeShootout:
	extends Node
	var turnManager = FakeTurnManager.new()
	var actors = {}
	var popups = []
	var manager = null
	func getActor(actorName):
		return actors.get(actorName, null)
	func getPositionForColumn(_actorSide, column):
		return Vector2(column * 10, 0)
	func spawnDamageNumber(label, _color, position):
		popups.append({ "label": label, "position": position })
	func getEffectiveMxHp(actor) -> int:
		var delta = 0
		for mod in manager.activeModifiers:
			if mod.targetName == actor.name and mod.stat == "mxHp":
				delta += int(mod.amount)
		return maxi(1, int(actor.baseFightMxHp) + delta)
	func reconcileAllMxHp() -> void:
		for actorName in actors:
			var actor = actors[actorName]
			var previous = int(actor.mxHp)
			var effective = getEffectiveMxHp(actor)
			actor.mxHp = effective
			if int(actor.hp) >= previous or int(actor.hp) > effective:
				actor.hp = effective


func _init() -> void:
	call_deferred("_run")


func makeManager(partyLevel := 1) -> RefCounted:
	var manager = RodeoManagerScript.new()
	var fake = FakeShootout.new()
	_owned_nodes.append(fake)
	manager.shootout = fake
	manager.rodeosData = loadRodeosData()
	manager.partyLevel = partyLevel
	fake.manager = manager
	manager.statsChanged.connect(fake.reconcileAllMxHp)
	return manager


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


func addActor(manager, actorName: String, rodeo, column: int, side := "player team") -> FakeActor:
	var actor = FakeActor.new()
	actor.name = actorName
	actor.actorName = actorName
	actor.rodeo = rodeo
	_owned_nodes.append(actor)
	manager.shootout.actors[actorName] = actor
	manager.shootout.turnManager.shootoutActors[side][actorName] = { "actorPosition": column }
	manager.registerActor(actor, side, column)
	return actor


func _run() -> void:
	print("--- Rodeo data files ---")
	var rodeosData = loadRodeosData()
	_check(rodeosData.size() == 7, "expected 7 rodeo data files, got %d" % rodeosData.size())
	for rodeoName in rodeosData:
		var data = rodeosData[rodeoName]
		_check(data.has("trigger") and data.trigger in KNOWN_TRIGGERS, "bad trigger: %s" % rodeoName)
		_check(data.has("effects") and data.effects is Array and !data.effects.is_empty(), "missing effects: %s" % rodeoName)
		for effect in data.get("effects", []):
			_check(effect.get("op", "") in KNOWN_OPS, "unknown op in %s: %s" % [rodeoName, effect.get("op", "")])

	print("\n--- Leaders Duck moves every other turn end ---")
	var manager = makeManager()
	var walker = addActor(manager, "Walker0", "leaders duck", 2)
	_check(manager.getRodeoDisplayName(walker) == "Leaders Duck", "rodeo display name wrong: %s" % manager.getRodeoDisplayName(walker))
	manager.trigger("turn_end", { "actor": walker })
	_check(manager.rodeos["Walker0"].column == 2, "Leaders Duck fired on first turn end")
	manager.trigger("turn_end", { "actor": walker })
	_check(manager.rodeos["Walker0"].column == 3, "Leaders Duck did not move Walker back on second turn end")
	_check(walker.position == Vector2(30, 0), "Walker node position not updated: %s" % walker.position)
	_check(manager.shootout.turnManager.shootoutActors["player team"]["Walker0"].actorPosition == 3, "turn manager position not updated")
	manager.trigger("turn_end", { "actor": walker })
	_check(manager.rodeos["Walker0"].column == 3, "Leaders Duck fired on odd turn end")

	print("\n--- everyOtherTurn Rodeo ignores other actors' turn ends ---")
	manager = makeManager()
	var friendlyWalker = addActor(manager, "Walker0", "leaders duck", 2)
	friendlyWalker.position = Vector2(0, 0)
	var enemyWalker = addActor(manager, "Walker1", "leaders duck", 2, "enemy team")
	enemyWalker.position = Vector2(100, 0)
	var thug = addActor(manager, "Thug0", null, 1, "enemy team")
	var rotation = [friendlyWalker, enemyWalker, thug]
	var popupTotal := 0
	for turn in range(9):
		var current = rotation[turn % 3]
		manager.trigger("turn_end", { "actor": current })
		var popupCount = manager.shootout.popups.size()
		if current == thug:
			_check(popupCount == 0, "a turn end without a Rodeo owner fired %d popup(s)" % popupCount)
		else:
			_check(popupCount <= 1, "turn end fired %d popup(s) for one Rodeo owner" % popupCount)
			if popupCount == 1:
				popupTotal += 1
				var ownerX = current.position.x - 4.0
				_check(abs(manager.shootout.popups[0].position.x - ownerX) < 0.5, "the Rodeo popup spawned on the acting owner, got x=%s" % manager.shootout.popups[0].position.x)
		manager.shootout.popups.clear()
	_check(popupTotal == 2, "each every-other-turn Rodeo advance produced one activation popup, got %d" % popupTotal)
	_check(manager.rodeos["Walker0"].column == 3, "friendly Leaders Duck did not advance on its every-other cadence, column %s" % manager.rodeos["Walker0"].column)
	_check(manager.rodeos["Walker1"].column == 3, "enemy Leaders Duck did not advance on its every-other cadence, column %s" % manager.rodeos["Walker1"].column)

	print("\n--- unregisterActor stops the Rodeo ---")
	manager.unregisterActor("Walker0")
	manager.trigger("turn_end", { "actor": walker })
	manager.trigger("turn_end", { "actor": walker })
	_check(manager.getRodeoDisplayName(walker) == "-", "display name should be '-' after unregister")
	_check(walker.position == Vector2(30, 0), "Rodeo kept firing after unregister")

	print("\n--- Happy Shot passive modifier gated by position ---")
	manager = makeManager()
	var aiyana = addActor(manager, "Aiyana0", "happy shot", 1)
	_check(manager.getStatModifier(aiyana, "highTailin", 6) == 8, "Happy Shot should add 2 in column 1")
	_check(manager.getStatModifier(aiyana, "sixShootin", 3) == 3, "Happy Shot should not touch other stats")
	manager.unregisterActor("Aiyana0")
	aiyana.rodeo = "happy shot"
	manager.registerActor(aiyana, "player team", 2)
	_check(manager.getStatModifier(aiyana, "highTailin", 6) == 6, "Happy Shot should not apply outside column 1")

	print("\n--- Level scaling ---")
	manager = makeManager(3)
	aiyana = addActor(manager, "Aiyana0", "happy shot", 1)
	_check(manager.getStatModifier(aiyana, "highTailin", 6) == 10, "Happy Shot at level 3 should add 2 + 2*(3-1)")

	print("\n--- Camaradería buffs the ally in front ---")
	manager = makeManager()
	addActor(manager, "Manuel0", "camaradería", 2)
	var allyFront = addActor(manager, "AllyFront", null, 1)
	var allyBehind = addActor(manager, "AllyBehind", null, 3)
	manager.trigger("fight_start")
	_check(allyFront.mxHp == 12 and allyFront.hp == 12, "ally in front should gain 2 mxHp and stay at full health, got %d/%d" % [allyFront.hp, allyFront.mxHp])
	_check(allyBehind.mxHp == 10 and allyBehind.hp == 10, "ally behind should not be buffed")
	_check(allyFront.baseFightMxHp == 10, "the fight-start MxHP base stays immutable")
	manager.trigger("fight_end", { "winningSide": "enemy team" })
	_check(allyFront.mxHp == 10 and allyFront.hp == 10, "mxHp buff should be reverted at fight end")

	print("\n--- MxHP Rodeos reject non-fight-start triggers ---")
	manager = makeManager()
	manager.rodeosData["Bad MxHp"] = {
		"name": "Bad MxHp", "trigger": "turn_start", "conditions": {},
		"effects": [{ "op": "modify_stat", "stat": "mxHp", "amount": 5 }],
	}
	var badMxActor = addActor(manager, "BadMx0", "Bad MxHp", 1)
	manager.trigger("turn_start", { "actor": badMxActor })
	_check(badMxActor.mxHp == 10 and badMxActor.hp == 10, "mid-fight MxHP Rodeos are rejected instead of mutating HP")

	print("\n--- Adjacent ally targeting ---")
	manager = makeManager()
	addActor(manager, "Owner", null, 2)
	addActor(manager, "Front", null, 1)
	addActor(manager, "Back", null, 3)
	addActor(manager, "Far", null, 4)
	var ownerEntry = { "side": "player team", "column": 2 }
	_check(manager.resolveTargets("adjacent_allies", "Owner", ownerEntry) == ["Front", "Back"], "adjacent_allies wrong")
	_check(manager.resolveTargets("ally_in_front", "Owner", ownerEntry) == ["Front"], "ally_in_front wrong")
	_check(manager.resolveTargets("ally_behind", "Owner", ownerEntry) == ["Back"], "ally_behind wrong")
	_check(manager.resolveTargets("self", "Owner", ownerEntry) == ["Owner"], "self wrong")

	print("\n--- Backpocket Check only pays out on a won fight ---")
	manager = makeManager()
	addActor(manager, "Gwyneth0", "backpocket check", 2)
	manager.trigger("fight_end", { "winningSide": "enemy team" })
	_check(manager.lootModifiers.money == 0, "Backpocket Check paid out on a loss")
	manager.trigger("fight_end", { "winningSide": "player team" })
	_check(manager.lootModifiers.money == 10, "Backpocket Check should add 10 money, got %d" % manager.lootModifiers.money)
	var loot = manager.consumeLootModifiers()
	_check(loot.amounts.money == 10, "consumeLootModifiers should return accumulated loot")
	_check(manager.lootModifiers.money == 0, "consumeLootModifiers should reset the accumulator")

	print("\n--- Iron Nerve hardens the boss once when wounded (commit 21) ---")
	manager = makeManager()
	var wyatt = addActor(manager, "Wyatt0", "iron nerve", 1, "enemy team")
	wyatt.baseFightMxHp = 26
	wyatt.mxHp = 26
	wyatt.hp = 26
	_check(manager.getRodeoDisplayName(wyatt) == "Iron Nerve", "Iron Nerve resolves, got %s" % manager.getRodeoDisplayName(wyatt))
	manager.trigger("turn_end", { "actor": wyatt })
	_check(manager.getStatModifier(wyatt, "sand", 3) == 3, "Iron Nerve must not fire while healthy")
	wyatt.hp = 15
	manager.trigger("turn_end", { "actor": wyatt })
	_check(manager.getStatModifier(wyatt, "sand", 3) == 5, "Iron Nerve adds 2 Sand when wounded, got %s" % manager.getStatModifier(wyatt, "sand", 3))
	_check(manager.getStatModifier(wyatt, "style", 3) == 3, "Iron Nerve only modifies Sand")
	manager.trigger("turn_end", { "actor": wyatt })
	_check(manager.getStatModifier(wyatt, "sand", 3) == 5, "Iron Nerve is once per fight, got %s" % manager.getStatModifier(wyatt, "sand", 3))
	manager.trigger("fight_end", { "winningSide": "player team" })
	_check(manager.getStatModifier(wyatt, "sand", 3) == 3, "Iron Nerve modifiers clear at fight end")

	print("\n--- Unknown rodeos and ops warn and skip ---")
	manager = makeManager()
	addActor(manager, "Nobody0", "not a rodeo", 2)
	_check(manager.rodeos.is_empty(), "unknown rodeo should not register")
	manager.rodeosData["Test Rodeo"] = {
		"name": "Test Rodeo",
		"trigger": "turn_end",
		"conditions": { "target": "self" },
		"effects": [{ "op": "bogus" }],
		"scaling": {}
	}
	var nobody = addActor(manager, "Nobody1", "test rodeo", 2)
	manager.trigger("turn_end", { "actor": nobody })
	_check(manager.rodeos.has("Nobody1"), "known rodeo with unknown op should still register")

	print("\n--- Round tracking ---")
	# The turn manager owns the round counter; the Rodeo manager only reads it.
	manager = makeManager()
	_check(manager.getRoundNumber() == 1, "rodeo round should default to the turn manager round (1)")
	manager.shootout.turnManager.roundNumber = 3
	_check(manager.getRoundNumber() == 3, "rodeo round should follow the turn manager counter")
	manager.trigger("round_end")
	_check(manager.getRoundNumber() == 3, "round_end trigger should no longer increment the round itself")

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

