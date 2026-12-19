extends Node

const MAX_GAMES := 5
const MAX_FRAMES := 60 * 60 * 4
const START_PARTY_MONEY := 100

var poker
var gamesPlayed := 0
var frames := 0
var totalMoney := 0
var failed := false

func _ready() -> void:
	Party.resetForNewGame()
	Party.money = START_PARTY_MONEY
	Poker.resetForNewGame()
	poker = load("res://Minigames/Poker/Poker.tscn").instantiate()
	add_child(poker)
	await get_tree().process_frame
	if not poker.players.has("player1") or int(poker.players["player1"].money) != Party.money:
		print("FLOW TEST FAIL: the table wallet is not seeded from Party money")
		failed = true
		get_tree().quit(1)
		return
	for playerName in poker.players:
		totalMoney += poker.players[playerName].money
	poker.startGame()

func _process(_delta: float) -> void:
	frames += 1
	if failed:
		return
	if frames > MAX_FRAMES:
		print("FLOW TEST STUCK: phase=%s turnState=%s currentPlayer=%s" % [poker.phase, poker.playersTurnState, poker.currentPlayer.name])
		get_tree().quit(1)
		return
	for playerName in poker.players:
		if poker.players[playerName].money < 0:
			print("FLOW TEST FAIL: negative money for %s: %d" % [playerName, poker.players[playerName].money])
			failed = true
			get_tree().quit(1)
			return
	if poker.showdownActive:
		if poker.boardResult.visible and not poker.boardResult.isAcknowledged():
			_finishGameAtShowdown()
		return
	if poker.gameActive:
		if poker.currentPlayer.name == "player1" and not poker.uIDisabled:
			var deficit: int = poker.table.highestBet - poker.table["player1"]
			if deficit > 0:
				poker.processPlayerTurn("player1", 3) # ACTION.CALLED
			else:
				poker.processPlayerTurn("player1", 1) # ACTION.PASSED

func _finishGameAtShowdown() -> void:
	gamesPlayed += 1
	var sum := 0
	for playerName in poker.players:
		sum += poker.players[playerName].money
	print("FLOW TEST game %d finished: money sum=%d (expected %d), players left=%s" % [gamesPlayed, sum, totalMoney, poker.players.keys()])
	if sum != totalMoney:
		print("FLOW TEST FAIL: money not conserved")
		failed = true
		get_tree().quit(1)
		return
	var expectedPartyWallet := int(poker.players["player1"].money) if poker.players.has("player1") else 0
	if int(Party.money) != expectedPartyWallet:
		print("FLOW TEST FAIL: Party money %d does not match the settled table wallet %d" % [int(Party.money), expectedPartyWallet])
		failed = true
		get_tree().quit(1)
		return
	if gamesPlayed >= MAX_GAMES:
		print("FLOW TEST DONE: %d games played, money conserved in all" % gamesPlayed)
		get_tree().quit(0)
		return
	var canContinue: bool = bool(poker.players.has("player1")) and int(poker.players["player1"].money) > 0
	for aiIdValue in Poker.AI_PLAYER_IDS:
		var aiId := str(aiIdValue)
		if poker.players.has(aiId) and int(poker.players[aiId].money) > 0:
			canContinue = true
	if not canContinue:
		print("FLOW TEST DONE: table busted after %d games (game over flow reached)" % gamesPlayed)
		get_tree().quit(0)
		return
	poker.acknowledgeShowdown("deal_again")
