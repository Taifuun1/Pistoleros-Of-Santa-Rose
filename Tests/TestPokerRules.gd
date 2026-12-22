extends Node

## Scene-run validation for D3 Poker table rules: positional blinds, clockwise
## rotation, progression hand cap and AI sweep reset.
## Run as TestPokerRules.tscn.

const PokerScene = preload("res://Minigames/Poker/Poker.tscn")

var failures := 0
var progressionStub


class ProgressionStub:
	extends Node

	var level := 1

	func getProgression() -> Dictionary:
		return { "level": level, "rarity": "common", "band": "early" }


func _ready() -> void:
	await _run()
	await _cleanup()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _run() -> void:
	await _testPositionalBlinds()
	await _testRotation()
	await _testHandCap()
	await _testAllInTurnProgression()
	_testAiSweepReset()


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)


func _newPokerScene() -> Node:
	Poker.resetForNewGame()
	var poker = PokerScene.instantiate()
	add_child(poker)
	await get_tree().process_frame
	return poker


func _testPositionalBlinds() -> void:
	print("\n--- Positional blinds ---")
	Poker.resetForNewGame()
	Poker.rotation = { "first_player": 0, "small_blind": 1, "big_blind": 2 }
	Party.resetForNewGame()
	Party.money = 100
	var poker = await _newPokerScene()
	for playerName in poker.players:
		poker.players[playerName].money = 100
	poker.buildTable()
	poker.setBlinds()
	_check(int(poker.table["player1"]) == 0 and int(poker.players["player1"].money) == 100, "the first player posts no blind")
	_check(int(poker.table["player2"]) == Poker.SMALL_BLIND and int(poker.players["player2"].money) == 100 - Poker.SMALL_BLIND, "the small blind seat posts 2")
	_check(int(poker.table["player3"]) == Poker.BIG_BLIND and int(poker.players["player3"].money) == 100 - Poker.BIG_BLIND, "the big blind seat posts 4")
	_check(int(poker.table["player4"]) == 0 and int(poker.players["player4"].money) == 100, "the remaining seat posts no blind")

	for playerName in poker.players:
		poker.players[playerName].money = 100
	poker.players["player2"].money = 1
	poker.players["player3"].money = 3
	poker.buildTable()
	poker.setBlinds()
	_check(int(poker.table["player2"]) == 1 and int(poker.players["player2"].money) == 0, "the small blind clamps to a one-chip stack")
	_check(int(poker.table["player3"]) == 3 and int(poker.players["player3"].money) == 0, "the big blind clamps to a three-chip stack")
	poker.queue_free()
	await get_tree().process_frame


func _testRotation() -> void:
	print("\n--- Clockwise rotation ---")
	Poker.resetForNewGame()
	var active := ["player1", "player2", "player3", "player4"]
	var resolved: Dictionary = Poker.resolveHandRotation(active)
	_check(str(resolved.get("first_player", "")) == "player1" and str(resolved.get("small_blind", "")) == "player2" and str(resolved.get("big_blind", "")) == "player3", "default rotation resolves to player1/player2/player3")
	Poker.advanceRotation(active)
	_check(Poker.rotation == { "first_player": 1, "small_blind": 2, "big_blind": 3 }, "a settled hand advances every rotation index clockwise")
	Poker.rotation = Poker.DEFAULT_ROTATION.duplicate(true)
	var skipped: Dictionary = Poker.resolveHandRotation(["player1", "player3", "player4"])
	_check(str(skipped.get("first_player", "")) == "player1" and str(skipped.get("small_blind", "")) == "player3" and str(skipped.get("big_blind", "")) == "player4", "resolved seats skip a busted seat clockwise")
	_check(Poker.orderedActiveIds(["player1", "player3", "player4"], "player3") == ["player3", "player4", "player1"], "turn order starts at the first seat and runs clockwise")
	Poker.resetForNewGame()
	Poker.rotation = { "first_player": 0, "small_blind": 1, "big_blind": 2 }
	Poker.advanceRotation(["player1", "player3", "player4"])
	_check(Poker.rotation == { "first_player": 2, "small_blind": 2, "big_blind": 3 }, "rotation advancement skips the busted seat")


func _testHandCap() -> void:
	print("\n--- Progression hand cap ---")
	progressionStub = ProgressionStub.new()
	add_child(progressionStub)
	Poker.progressionProvider = progressionStub
	progressionStub.level = 1
	_check(Poker.getProgressionLevel() == 1, "the injected progression level is read")
	_check(Poker.getHandCap(100) == 25, "level 1 caps a hand at 25")
	_check(Poker.getHandCap(10) == 10, "the wallet caps a short stack below the progression cap")
	progressionStub.level = 2
	_check(Poker.getHandCap(100) == 50, "level 2 caps a hand at 50")
	progressionStub.level = 1

	Poker.resetForNewGame()
	Party.resetForNewGame()
	Party.money = 100
	var poker = await _newPokerScene()
	for playerName in poker.players:
		poker.players[playerName].money = 100
	poker.buildTable()
	poker.handContributionCaps = { "player1": 25, "player2": 25, "player3": 25, "player4": 25 }
	poker.resetTurnState()
	poker.gameActive = true
	poker.handInProgress = true
	poker.handSettled = false
	poker.playerOrder = ["player1", "player2", "player3", "player4"]
	poker.currentPlayer = poker.players["player1"]
	poker.processPlayerTurn("player1", poker.ACTION.RAISED, 100)
	_check(int(poker.table["player1"]) == 25 and int(poker.players["player1"].money) == 75, "processPlayerTurn clamps a raise to the hand cap")
	poker.gameActive = false

	poker.players["player1"].money = 100
	poker.table = { "cards": [], "highestBet": 100, "player1": 0, "player2": 100, "player3": 0, "player4": 0 }
	poker.handContributionCaps = { "player1": 25, "player2": 25, "player3": 25, "player4": 25 }
	poker.resetTurnState()
	poker.gameActive = true
	poker.currentPlayer = poker.players["player1"]
	poker.processPlayerTurn("player1", poker.ACTION.CALLED)
	_check(int(poker.table["player1"]) == 25 and int(poker.players["player1"].money) == 75, "a call cannot exceed the remaining hand cap")
	poker.gameActive = false

	poker.table = { "cards": [], "highestBet": 0, "player1": 0, "player2": 0, "player3": 0, "player4": 0 }
	poker.players["player1"].money = 100
	poker.handContributionCaps = { "player1": 25 }
	poker.raiseLabel.text = "0"
	poker._on_add_to_bid_pressed(100)
	_check(int(poker.raiseLabel.text) == 25, "the raise controls clamp the selected raise to the hand cap")
	poker.queue_free()
	await get_tree().process_frame


func _testAllInTurnProgression() -> void:
	print("\n--- All-in seats do not repeat the solvent actor ---")
	Poker.resetForNewGame()
	Party.resetForNewGame()
	Party.money = 100
	var poker = await _newPokerScene()
	poker.set_process(false)
	poker.buildDeck()
	poker.buildTable()
	for playerName in poker.players:
		poker.hands[playerName] = [poker.deck.pop_back(), poker.deck.pop_back()]
	for _index in 3:
		poker.table.cards.append(poker.deck.pop_back())
	for playerName in poker.players:
		poker.table[playerName] = 25
	poker.table.highestBet = 25
	poker.players["player1"].money = 0
	poker.players["player2"].money = 0
	poker.players["player3"].money = 100
	poker.players["player4"].money = 0
	poker.handContributionCaps = { "player1": 25, "player2": 25, "player3": 25, "player4": 25 }
	poker.resetTurnState()
	poker.playerOrder = ["player1", "player2", "player3", "player4"]
	poker.currentPlayer = poker.players["player3"]
	poker.playerWalletBeforeHand = 100
	poker.handInProgress = true
	poker.handSettled = false
	poker.gameActive = true
	poker.phase = "betting"
	var player3Actions := []
	var showdownStarted := [false]
	poker.action_feedback_started.connect(func(playerName: String, actionName: String) -> void:
		if playerName == "player3":
			player3Actions.append(actionName))
	poker.showdown_started.connect(func() -> void: showdownStarted[0] = true)
	poker.processPlayerTurn("player3", poker.ACTION.PASSED)
	_check(not poker.shouldRoundContinue(), "all-in waiting seats cannot keep a betting round open")
	var frames := 0
	while not showdownStarted[0] and frames < 1200:
		await get_tree().process_frame
		frames += 1
	_check(showdownStarted[0], "the remaining board deals to showdown without another solvent-player action")
	_check(player3Actions == ["Pass"], "Player 3 passes once rather than being reselected repeatedly")
	_check(poker.table.cards.size() == 5, "the automatic all-in progression deals exactly the remaining board cards")
	poker.gameActive = false
	poker.queue_free()
	await get_tree().process_frame
	Poker.resetForNewGame()
	Party.resetForNewGame()


func _testAiSweepReset() -> void:
	print("\n--- AI sweep next-Town reset ---")
	Locations.resetForNewGame()
	Party.resetForNewGame()
	Party.money = 77
	Poker.resetForNewGame()
	Poker.commitSettledHand({ "player2": 0, "player3": 5, "player4": 0 }, ["player1", "player3"], "Lazysprings")
	_check(!Poker.ai_reset_pending, "a non-sweep loss does not schedule an AI reset")
	Poker.commitSettledHand({ "player2": 0, "player3": 0, "player4": 0 }, ["player1"], "Lazysprings")
	_check(Poker.ai_reset_pending and Poker.table_town_id == "Lazysprings", "a full AI sweep marks the pending reset with its table Town")
	Locations.enterTown("Snakeflats")
	_check(Poker.ai_reset_pending and int(Poker.players["player2"].money) == 0, "another Town does not consume the sweep reset")
	Locations.enterTown("Lazysprings")
	_check(!Poker.ai_reset_pending and Poker.table_town_id == "", "the next authored Town entry consumes the pending reset")
	_check(int(Poker.players["player2"].money) == Poker.DEFAULT_PLAYER_MONEY and int(Poker.players["player3"].money) == Poker.DEFAULT_PLAYER_MONEY and int(Poker.players["player4"].money) == Poker.DEFAULT_PLAYER_MONEY, "the authored AI roster and stacks are restored")
	_check(Poker.rotation == Poker.DEFAULT_ROTATION, "the AI reset restores the default dealer rotation")
	_check(int(Party.money) == 77, "resetting AI bankrolls never alters Party money")


func _cleanup() -> void:
	Poker.progressionProvider = null
	if progressionStub != null and is_instance_valid(progressionStub):
		progressionStub.free()
	Poker.resetForNewGame()
	Party.resetForNewGame()
	Locations.resetForNewGame()
	await get_tree().process_frame
	await get_tree().create_timer(0.1).timeout