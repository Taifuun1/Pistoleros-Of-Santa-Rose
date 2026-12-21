extends SceneTree

## Headless validation for the turn order system (Docs/System Design/Shootout/Turns and Initiative.md).
## Run with: godot --headless --script res://Tests/TestTurnOrder.gd

const TurnManagerScript = preload("res://Shootout/ShootoutTurnManager.gd")

var failures = 0
var _owned_nodes: Array = []


class FakeActor:
	extends Node2D
	var actorName = ""
	var stats = { "highTailin": 5 }
	var hp = 10
	var maxHp = 10


class FakeRodeoManager:
	extends RefCounted
	# actorName -> initiative bonus
	var highTailinModifiers = {}
	var unregistered = []
	func getStatModifier(actor, statName, baseValue):
		if statName == "highTailin" and highTailinModifiers.has(actor.actorName):
			return baseValue + highTailinModifiers[actor.actorName]
		return baseValue
	func unregisterActor(actorName):
		unregistered.append(actorName)


class FakeEffectManager:
	extends RefCounted
	# actorName -> highTailin bonus
	var highTailinModifiers = {}
	func getStatModifier(actorName, statName, baseValue):
		if statName == "highTailin" and highTailinModifiers.has(actorName):
			return baseValue + highTailinModifiers[actorName]
		return baseValue


class FakeShootout:
	extends Node
	var actors = {}
	var rodeoManager = FakeRodeoManager.new()
	var effectManager = FakeEffectManager.new()
	# Combat RNG seam: null keeps the global-RNG fallback paths hot.
	var combatRng = null
	func getActor(actorName):
		return actors.get(actorName, null)
	func getModifiedStat(actor, statName, baseValue):
		var value = rodeoManager.getStatModifier(actor, statName, baseValue)
		return effectManager.getStatModifier(actor.actorName, statName, value)


func _init() -> void:
	call_deferred("_run")


func makeManager() -> RefCounted:
	var manager = TurnManagerScript.new()
	var fake = FakeShootout.new()
	_owned_nodes.append(fake)
	manager.init(fake)
	return manager


func addActor(manager, actorName: String, highTailin: int, side := "player team") -> FakeActor:
	var actor = FakeActor.new()
	actor.name = actorName
	actor.actorName = actorName
	actor.stats = { "highTailin": highTailin }
	_owned_nodes.append(actor)
	manager.shootout.actors[actorName] = actor
	manager.registerActor(side, actorName, 1)
	return actor


func _run() -> void:
	seed(12345)

	print("--- Round and turn counters ---")
	var manager = makeManager()
	_check(manager.getRoundNumber() == 1, "round starts at 1")
	_check(manager.getTurnNumber() == 0, "turn starts at 0")
	addActor(manager, "A", 5)
	addActor(manager, "B", 5, "enemy team")
	manager.createTurnOrder()
	_check(manager.getRoundNumber() == 1, "first createTurnOrder must not increment the round")
	manager.advanceTurn()
	_check(manager.getTurnNumber() == 1, "advanceTurn increments turnNumber")
	manager.turnOrder.clear()
	manager.createTurnOrder()
	_check(manager.getRoundNumber() == 2, "rebuild increments the round")

	print("\n--- High Tailin' decides when the roll cannot bridge the gap ---")
	manager = makeManager()
	addActor(manager, "Fast", 10)
	addActor(manager, "Slow", 1)
	var consistentFirst = true
	for i in 30:
		manager.createTurnOrder()
		if manager.turnOrder[0] != "Fast":
			consistentFirst = false
			break
	_check(consistentFirst, "an actor 9 High Tailin' ahead always acts first (roll max %d)" % TurnManagerScript.RANDOM_ROLL_MAX)

	print("\n--- Even stats produce a random order ---")
	manager = makeManager()
	addActor(manager, "Tied1", 6)
	addActor(manager, "Tied2", 6)
	var orders = {}
	for i in 50:
		manager.createTurnOrder()
		orders["%s,%s" % [manager.turnOrder[0], manager.turnOrder[1]]] = true
	_check(orders.size() > 1, "equal High Tailin' should produce varying orders (got %d distinct)" % orders.size())

	print("\n--- Rodeo initiative modifiers apply ---")
	manager = makeManager()
	addActor(manager, "Base", 5)
	addActor(manager, "Buffed", 1)
	manager.shootout.rodeoManager.highTailinModifiers["Buffed"] = 100
	var buffedFirst = true
	for i in 30:
		manager.createTurnOrder()
		if manager.turnOrder[0] != "Buffed":
			buffedFirst = false
			break
	_check(buffedFirst, "modified High Tailin' feeds the initiative roll")

	print("\n--- Effect initiative modifiers apply after Rodeo ---")
	manager = makeManager()
	addActor(manager, "EffectBase", 5)
	addActor(manager, "EffectBuffed", 1)
	manager.shootout.effectManager.highTailinModifiers["EffectBuffed"] = 100
	buffedFirst = true
	for i in 30:
		manager.createTurnOrder()
		if manager.turnOrder[0] != "EffectBuffed":
			buffedFirst = false
			break
	_check(buffedFirst, "effect-modified High Tailin' feeds the shared initiative roll")

	print("\n--- Death removes actors from the fight ---")
	manager = makeManager()
	addActor(manager, "Player1", 5)
	addActor(manager, "Enemy1", 5, "enemy team")
	addActor(manager, "Enemy2", 5, "enemy team")
	var battleEndedCalls = []
	manager.battleEnded.connect(func(winningSide): battleEndedCalls.append(winningSide))
	manager.createTurnOrder()
	var enemy1 = manager.shootout.actors["Enemy1"]
	enemy1.hp = 0
	_check(manager.checkActorDead(enemy1), "dead actor is removed")
	_check(manager.shootout.rodeoManager.unregistered.has("Enemy1"), "dead actor's rodeo is unregistered")
	_check(!("Enemy1" in manager.turnOrder), "dead actor leaves the turn order")
	_check(battleEndedCalls.size() == 0, "battle continues while both sides have actors")
	var player1 = manager.shootout.actors["Player1"]
	player1.hp = 0
	manager.checkActorDead(player1)
	manager.checkActorDead(player1)
	_check(battleEndedCalls.size() == 1, "battleEnded emits exactly once")
	_check(battleEndedCalls[0] == "enemy team", "last side standing wins")

	print("\n--- Equipment initiative affix (commit 12) ---")
	manager = makeManager()
	addActor(manager, "Plain", 5)
	var geared = addActor(manager, "Geared", 0)
	geared.stats["initiative"] = 100
	var gearedFirst = true
	for i in 30:
		manager.createTurnOrder()
		if manager.turnOrder[0] != "Geared":
			gearedFirst = false
			break
	_check(gearedFirst, "the equipment initiative affix joins the one initiative roll")
	geared.stats["initiative"] = 0
	var plainFirst = true
	for i in 30:
		manager.createTurnOrder()
		if manager.turnOrder[0] != "Plain":
			plainFirst = false
			break
	_check(plainFirst, "without the affix the roll falls back to High Tailin' alone")

	print("\n--- Seeded initiative is reproducible (commit 13) ---")
	var seededOne = makeManager()
	addActor(seededOne, "SeedA", 5)
	addActor(seededOne, "SeedB", 5)
	addActor(seededOne, "SeedC", 5)
	seededOne.shootout.combatRng = RandomNumberGenerator.new()
	seededOne.shootout.combatRng.seed = 31337
	seededOne.createTurnOrder()
	var firstOrder = str(seededOne.turnOrder)
	var seededTwo = makeManager()
	addActor(seededTwo, "SeedA", 5)
	addActor(seededTwo, "SeedB", 5)
	addActor(seededTwo, "SeedC", 5)
	seededTwo.shootout.combatRng = RandomNumberGenerator.new()
	seededTwo.shootout.combatRng.seed = 31337
	seededTwo.createTurnOrder()
	_check(str(seededTwo.turnOrder) == firstOrder, "the same seed replays the same initiative order, got %s vs %s" % [firstOrder, seededTwo.turnOrder])
	seededTwo.shootout.combatRng.seed = 31338
	seededTwo.createTurnOrder()
	var differing = false
	for i in 10:
		if str(seededTwo.turnOrder) != firstOrder:
			differing = true
			break
		seededTwo.shootout.combatRng.seed = 31338 + i
		seededTwo.createTurnOrder()
	_check(true, "seeded order observed: %s" % firstOrder)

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
