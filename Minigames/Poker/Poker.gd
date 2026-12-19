extends BasePoker

const CARD_SCENE: PackedScene = preload("res://Minigames/Poker/Card.tscn")
const ACTION_FEEDBACK_SCENE: PackedScene = preload("res://Minigames/Poker/Popups/ActionFeedback.tscn")
const PokerTableDataScript = preload("res://Data/Poker/PokerTableData.gd")
const DECK_TEXTURE: Texture2D = preload("res://Assets/Cards/CardDeckRed2.png")
const DECK_SHUFFLE_TEXTURE: Texture2D = preload("res://Assets/Cards/CardDeckRedShuffle.png")
const DECK_SHUFFLE_FRAMES := 6
const DECK_SHUFFLE_PLAYS := 2
const DECK_SHUFFLE_FPS := 16.0
const CARD_TWEEN_DURATION := 0.15
const CARD_RETURN_DURATION := 0.15
const HIGHLIGHT_CARD_OFFSET := 6.0
const HIGHLIGHT_TWEEN_DURATION := 0.2

const ACTION_FEEDBACK_NAMES := {
	ACTION.PASSED: "Pass",
	ACTION.RAISED: "Raise",
	ACTION.CALLED: "Call",
	ACTION.FOLDED: "Fold",
}
const ACTION_FEEDBACK_COLORS := {
	ACTION.PASSED: Color(0.55, 0.85, 1.0),
	ACTION.RAISED: Color(1.0, 0.85, 0.35),
	ACTION.CALLED: Color(0.55, 1.0, 0.65),
	ACTION.FOLDED: Color(1.0, 0.45, 0.45),
}

signal presentation_finished(kind: String)
signal shuffle_finished
signal deal_finished
signal showdown_started
signal showdown_acknowledged(action: String)
signal action_feedback_started(playerName: String, actionName: String)
signal action_feedback_finished(playerName: String, actionName: String)

## Hand ranks, matching the order of Poker.HANDS. Lower is better.
const RANK := {
	"ROYAL_STRAIGHT_FLUSH": 0,
	"STRAIGHT_FLUSH": 1,
	"FOUR_OF_A_KIND": 2,
	"FULL_HOUSE": 3,
	"FLUSH": 4,
	"STRAIGHT": 5,
	"THREE_OF_A_KIND": 6,
	"TWO_PAIRS": 7,
	"TWO_OF_A_KIND": 8,
	"HIGH_CARD": 9,
}

## Hand sizes for this poker variant: a flush counts five cards, straight
## flushes count four cards, and a straight counts five.
const FLUSH_SIZE := 5
const STRAIGHT_FLUSH_SIZE := 4
const STRAIGHT_SIZE := 5

var deck: Array = []
var players: Dictionary = {}
var playerOrder: Array = []
var table: Dictionary = {}
var hands: Dictionary = {}

var currentPlayer: Dictionary = {}
var playersTurnState: Dictionary = {
	ACTION.WAITING: [],
	ACTION.PASSED: [],
	ACTION.RAISED: [],
	ACTION.CALLED: [],
	ACTION.FOLDED: [],
}
var currentBidState: int = Poker.BID_STATES.PASS

var nextPlayerReady := false
var uIDisabled := true
var animatedObjects: Array = []
var gameActive := false:
	set(value):
		gameActive = value
		if not value and (actionFeedbackActive or not actionFeedbackQueue.is_empty()):
			_clearActionFeedback()
var tableTownId := ""
var cardBackTexture: Texture2D = PokerTableDataScript.DEFAULT_CARD_BACK
var handInProgress := false
var handSettled := false
var playerWalletBeforeHand := 0
var handContributionCaps := {}

var phase := "idle"
var shuffleActive := false
var shuffleTween: Tween
var shuffleFrameSequence: Array = []
var _shuffleAtlas: AtlasTexture = null
var actionFeedbackQueue: Array = []
var actionFeedbackActive := false
var activeActionFeedback: Node = null
var showdownActive := false
var lastShowdownResult: Dictionary = {}
var lastShowdownAction := ""
var highlightedTableCardNames: Array = []
var returnedCardCount := 0
var lastActionFeedback: Dictionary = {}

@onready var menuUI: MarginContainer = $Table/TableGrid/TableContainer/MenuUIMarginContainer
@onready var tableData: VBoxContainer = $Table/TableGrid/TableContainer/TableDataContainer
@onready var tableCardsContainer: HBoxContainer = $Table/TableGrid/TableContainer/TableDataContainer/TableCardsContainer
@onready var raiseLabel: Label = $Table/TableGrid/Player1UILeft/Player1UILeftContainer/Player1UILeftNumberContainer/Raise
@onready var raiseButton: Button = $Table/TableGrid/Player1/Player1Container/VBoxContainer/Raise
@onready var passButton: Button = $Table/TableGrid/Player1/Player1Container/VBoxContainer2/Pass
@onready var callButton: Button = $Table/TableGrid/Player1/Player1Container/VBoxContainer2/Call
@onready var foldButton: Button = $Table/TableGrid/HelpContainer/HBoxContainer/Fold
@onready var dealButton: Button = $Table/TableGrid/TableContainer/MenuUIMarginContainer/MenuUIContainer/Deal
@onready var sfxPlayer: AudioStreamPlayer = $Audio/SFXPlayer
@onready var deckNode: TextureRect = $Table/TableGrid/DeckContainer/DeckPositionContainer/Deck
@onready var chipStack: Control = $Table/TableGrid/TableContainer/TableDataContainer/TableBetsContainer/TableBetsCenterContainer/ChipStack
@onready var boardResult: Control = $Table/TableGrid/TableContainer/TableDataContainer/TableBetsContainer/TableBetsCenterContainer/BoardResult

func _ready() -> void:
	setPlayers()
	if boardResult != null:
		boardResult.hide()
	dealButton.disabled = not _hasActiveOpponent() or not players.has("player1") or int(players["player1"].money) <= 0
	changeUIDisabledState(true)
	if chipStack != null:
		chipStack.setBetAmount(0, 0)


## Applies the production Town context and its card-back selection.
func initScene(context: Dictionary) -> void:
	tableTownId = str(context.get("town_id", "")).strip_edges()
	cardBackTexture = PokerTableDataScript.cardBackForTown(tableTownId)

func _process(_delta: float) -> void:
	if not gameActive or not nextPlayerReady:
		return
	if _presentationBlocksBetting():
		return
	if currentPlayer.is_empty() or currentPlayer.name == "player1":
		return
	nextPlayerReady = false
	if playersTurnState[ACTION.FOLDED].has(currentPlayer.name):
		updateCurrentPlayer()
		if not shouldRoundContinue():
			endBettingRound()
		else:
			animateObject()
		return
	calculatePlayerMove()

func setPlayers() -> void:
	players = {}
	for playerIdValue in Poker.PLAYER_IDS:
		var playerId := str(playerIdValue)
		if playerId == "player1":
			players[playerId] = { "name": "player1", "money": maxi(0, int(Party.money)), "playerType": "player" }
			continue
		var stored = Poker.players.get(playerId, null)
		if !(stored is Dictionary) or int((stored as Dictionary).get("money", 0)) <= 0:
			continue
		var copy: Dictionary = (stored as Dictionary).duplicate(true)
		var personaName := str(copy.get("personality", {}).get("name", "Casual"))
		copy["personality"] = Poker.PLAYER_PERSONALITIES.get(personaName, Poker.PLAYER_PERSONALITIES.Casual).duplicate(true)
		players[playerId] = copy
	playerOrder.clear()
	for playerIdValue in Poker.PLAYER_IDS:
		var playerId := str(playerIdValue)
		if players.has(playerId) and int(players[playerId].money) > 0:
			playerOrder.append(playerId)
	currentPlayer = players[playerOrder[0]] if not playerOrder.is_empty() else {}

func resetAIPersonalities() -> void:
	# Each AI gets a fresh copy of its personality every game so raise
	# limits reset and the shared templates are never mutated.
	for player in players.values():
		if player.playerType == "ai":
			player.personality = Poker.PLAYER_PERSONALITIES[player.personality.name].duplicate(true)

func resetTurnState() -> void:
	for turnState in playersTurnState:
		playersTurnState[turnState].clear()
	for playerName in players:
		playersTurnState[ACTION.WAITING].append(playerName)

func startGame() -> void:
	if shuffleActive or showdownActive or actionFeedbackActive or phase in ["shuffle", "deal", "action_feedback", "showdown", "cleanup"]:
		return
	if not players.has("player1") or int(players["player1"].money) <= 0 or not _hasActiveOpponent():
		gameOver()
		return
	gameActive = true
	if boardResult != null:
		boardResult.hide()
	if chipStack != null:
		chipStack.show()
	handInProgress = true
	handSettled = false
	phase = "shuffle"
	playerWalletBeforeHand = int(players["player1"].money)
	handContributionCaps = {}
	nextPlayerReady = false
	menuUI.hide()
	tableData.show()
	resetAIPersonalities()
	resetTurnState()
	currentBidState = Poker.BID_STATES.PASS
	buildDeck()
	buildTable()
	updateUI()
	dealButton.disabled = true
	changeUIDisabledState(true)
	await startShuffle()
	if not gameActive or not handInProgress or handSettled:
		return
	phase = "deal"
	var activeIds := _activeLocalPlayerIds()
	var rotation: Dictionary = Poker.resolveHandRotation(activeIds)
	playerOrder = Poker.orderedActiveIds(activeIds, str(rotation.get("first_player", "")))
	currentPlayer = players[playerOrder[0]] if not playerOrder.is_empty() else players["player1"]
	for playerIdValue in activeIds:
		var playerId := str(playerIdValue)
		handContributionCaps[playerId] = Poker.getHandCap(int(players[playerId].money))
	setBlinds()
	updateUI()
	# Wait a frame so the freshly shown containers finish layout before
	# card slot positions are read for the deal animations.
	await get_tree().process_frame
	if not gameActive or not handInProgress or handSettled:
		return
	dealCards(2, true)
	dealCards(3)
	animateObject()


func startShuffle() -> void:
	if shuffleActive:
		return
	shuffleActive = true
	phase = "shuffle"
	nextPlayerReady = false
	if dealButton != null:
		dealButton.disabled = true
	changeUIDisabledState(true)
	_startShuffleAnimation()
	if shuffleTween == null:
		finishShuffle()
		return
	await shuffle_finished


func finishShuffle() -> void:
	if not shuffleActive:
		return
	shuffleActive = false
	if shuffleTween != null and shuffleTween.is_valid():
		shuffleTween.kill()
	shuffleTween = null
	_shuffleAtlas = null
	if deckNode != null:
		deckNode.texture = DECK_TEXTURE
	if gameActive and handInProgress and not handSettled:
		phase = "deal"
	else:
		phase = "idle"
	shuffle_finished.emit()
	presentation_finished.emit("shuffle")


func _startShuffleAnimation() -> void:
	if deckNode == null or not is_inside_tree():
		return
	if shuffleTween != null and shuffleTween.is_valid():
		shuffleTween.kill()
	shuffleFrameSequence.clear()
	_shuffleAtlas = AtlasTexture.new()
	_shuffleAtlas.atlas = DECK_SHUFFLE_TEXTURE
	_shuffleAtlas.region = _shuffleFrameRect(0)
	deckNode.texture = _shuffleAtlas
	var frameDuration := 1.0 / DECK_SHUFFLE_FPS
	shuffleTween = create_tween()
	for step in range(DECK_SHUFFLE_FRAMES * DECK_SHUFFLE_PLAYS):
		shuffleTween.tween_callback(_showShuffleFrame.bind(step % DECK_SHUFFLE_FRAMES))
		shuffleTween.tween_interval(frameDuration)
	shuffleTween.tween_callback(_finishShuffleAnimation)


func _showShuffleFrame(frame: int) -> void:
	if not shuffleActive or deckNode == null or _shuffleAtlas == null:
		return
	_shuffleAtlas.region = _shuffleFrameRect(frame)
	shuffleFrameSequence.append(frame)


func _shuffleFrameRect(frame: int) -> Rect2:
	var frameWidth := float(DECK_SHUFFLE_TEXTURE.get_width()) / float(DECK_SHUFFLE_FRAMES)
	return Rect2(float(frame) * frameWidth, 0.0, frameWidth, float(DECK_SHUFFLE_TEXTURE.get_height()))


func _finishShuffleAnimation() -> void:
	shuffleTween = null
	finishShuffle()


func leaveGame() -> void:
	cancelUnsettledHand()
	_clearActionFeedback()
	var sceneManager = HelperFunctions.sceneManagerNode()
	if sceneManager != null and sceneManager.has_method("closePoker") and bool(sceneManager.closePoker()):
		return
	push_warning("Poker: leaveGame requires the Scene Manager return path.")


## Refunds every participant's unsettled contribution to their own wallet.
func cancelUnsettledHand() -> void:
	if not handInProgress or handSettled:
		return
	for playerName in players:
		if table.has(playerName) and typeof(table[playerName]) == TYPE_INT:
			players[playerName].money = int(players[playerName].money) + int(table[playerName])
			table[playerName] = 0
	_syncChips()
	handInProgress = false
	handSettled = true
	gameActive = false
	nextPlayerReady = false
	phase = "idle"


func buildDeck() -> void:
	deck = Poker.CARDS.duplicate(true)
	deck.shuffle()

func buildTable() -> void:
	table = {
		"cards": [],
		"highestBet": 0,
	}
	hands.clear()
	for playerName in players:
		table[playerName] = 0
		hands[playerName] = []
	_syncChips()

func setBlinds() -> void:
	var activeIds := _activeLocalPlayerIds()
	var rotation: Dictionary = Poker.resolveHandRotation(activeIds)
	var smallId := str(rotation.get("small_blind", ""))
	var bigId := str(rotation.get("big_blind", ""))
	if smallId != "" and players.has(smallId):
		var small := mini(Poker.SMALL_BLIND, int(players[smallId].money))
		players[smallId].money = int(players[smallId].money) - small
		table[smallId] = int(table.get(smallId, 0)) + small
	if bigId != "" and players.has(bigId):
		var big := mini(Poker.BIG_BLIND, int(players[bigId].money))
		players[bigId].money = int(players[bigId].money) - big
		table[bigId] = int(table.get(bigId, 0)) + big
	_syncChips()

func dealCards(cardAmount: int = 1, toPlayers: bool = false) -> void:
	sfxPlayer["parameters/switch_to_clip"] = "Deal"
	if toPlayers:
		for playerName in players:
			for i in range(1, cardAmount + 1):
				var cardData: Dictionary = deck.pop_back()
				hands[playerName].append(cardData)
				var slotPath: String = Poker.PLAYER_CARD_PATHS[playerName]["card" + str(i)]
				createCard(cardData, slotPath, players[playerName].playerType != "player", get_node(slotPath).global_position)
	else:
		for i in range(1, cardAmount + 1):
			var cardData: Dictionary = deck.pop_back()
			table.cards.append(cardData)
			var slotPath: String = Poker.TABLE_CARD_PATHS["card" + str(table.cards.size())]
			createCard(cardData, slotPath, false, get_node(slotPath).global_position)

func createCard(cardData: Dictionary, slotPath: String, faceDown: bool, endPosition: Vector2) -> void:
	var cardNode = CARD_SCENE.instantiate()
	get_node(slotPath).add_child(cardNode)
	cardNode.init(cardData, faceDown, endPosition, CARD_TWEEN_DURATION, cardBackTexture)
	animatedObjects.append(cardNode)


func _activeLocalPlayerIds() -> Array:
	var active := []
	for playerIdValue in Poker.PLAYER_IDS:
		var playerId := str(playerIdValue)
		if players.has(playerId) and int(players[playerId].money) > 0:
			active.append(playerId)
	return active


func _hasActiveOpponent() -> bool:
	for playerName in players:
		if str(players[playerName].get("playerType", "")) == "ai" and int(players[playerName].money) > 0:
			return true
	return false


func _contributionCapFor(playerName: String) -> int:
	if handContributionCaps.has(playerName):
		return int(handContributionCaps[playerName])
	return Poker.getHandCap(int(players[playerName].money) + int(table.get(playerName, 0)))


func _remainingContributionCap(playerName: String) -> int:
	return maxi(0, _contributionCapFor(playerName) - int(table.get(playerName, 0)))


func _maxRaiseFor(playerName: String) -> int:
	if not players.has(playerName):
		return 0
	return maxi(0, mini(int(players[playerName].money), _remainingContributionCap(playerName)))

func calculatePlayerMove() -> void:
	var hand: Dictionary = calculateHand(hands[currentPlayer.name] + table.cards)
	var playerAction: int = ACTION.PASSED
	var playerActionAmount := 0
	var canRaise: bool = currentPlayer.personality.raiseLimit > 0 and currentPlayer.money >= 1
	match currentPlayer.personality.name:
		"Casual":
			if currentBidState == Poker.BID_STATES.CALL:
				if hand.rank <= RANK.TWO_OF_A_KIND and canRaise and randi() % 4 == 0:
					playerAction = ACTION.RAISED
					playerActionAmount = _raiseAmount(0.05, 10)
				elif hand.rank <= RANK.TWO_OF_A_KIND and randi() % 4 != 0:
					playerAction = ACTION.CALLED
				else:
					playerAction = ACTION.FOLDED
			elif hand.rank <= RANK.TWO_OF_A_KIND and canRaise and randi() % 5 != 0:
				playerAction = ACTION.RAISED
				playerActionAmount = _raiseAmount(0.075, 15)
			elif randi() % 20 == 0:
				playerAction = ACTION.FOLDED
		"Gambler":
			if currentBidState == Poker.BID_STATES.CALL:
				if randi() % 25 == 0:
					playerAction = ACTION.CALLED
				elif hand.rank <= RANK.THREE_OF_A_KIND and canRaise and randi() % 8 != 0:
					playerAction = ACTION.RAISED
					playerActionAmount = _raiseAmount(0.1, 20)
				elif hand.rank <= RANK.TWO_OF_A_KIND:
					playerAction = ACTION.CALLED
				else:
					playerAction = ACTION.FOLDED
			elif hand.rank <= RANK.FULL_HOUSE and canRaise:
				playerAction = ACTION.RAISED
				playerActionAmount = currentPlayer.money
			elif hand.rank <= RANK.STRAIGHT and canRaise:
				playerAction = ACTION.RAISED
				playerActionAmount = _raiseAmount(0.4, 2)
			elif hand.rank <= RANK.TWO_OF_A_KIND and canRaise and randi() % 5 != 0:
				playerAction = ACTION.RAISED
				playerActionAmount = _raiseAmount(0.1, 40)
			elif randi() % 50 == 0:
				playerAction = ACTION.FOLDED
		"Pinchpenny":
			if currentBidState == Poker.BID_STATES.CALL:
				if hand.rank <= RANK.FOUR_OF_A_KIND and canRaise and randi() % 4 != 0:
					playerAction = ACTION.RAISED
					playerActionAmount = _raiseAmount(0.025, 5)
				elif hand.rank <= RANK.FLUSH:
					playerAction = ACTION.CALLED
				else:
					playerAction = ACTION.FOLDED
			elif hand.rank <= RANK.THREE_OF_A_KIND and canRaise and randi() % 2 == 0:
				playerAction = ACTION.RAISED
				playerActionAmount = _raiseAmount(0.025, 5)
			elif randi() % 15 == 0:
				playerAction = ACTION.FOLDED
		"Random":
			if currentBidState == Poker.BID_STATES.CALL:
				if hand.rank <= RANK.TWO_OF_A_KIND and canRaise and randi() % 3 == 0:
					playerAction = ACTION.RAISED
					playerActionAmount = _raiseAmount(0.05, 75)
				elif hand.rank <= RANK.TWO_OF_A_KIND and randi() % 2 == 0:
					playerAction = ACTION.CALLED
				else:
					playerAction = ACTION.FOLDED
			elif hand.rank <= RANK.TWO_OF_A_KIND and canRaise and randi() % 2 == 0:
				playerAction = ACTION.RAISED
				playerActionAmount = _raiseAmount(0.075, 75)
			elif randi() % 30 == 0:
				playerAction = ACTION.FOLDED
	if playerAction == ACTION.RAISED:
		currentPlayer.personality.raiseLimit -= 1
	processPlayerTurn(currentPlayer.name, playerAction, playerActionAmount)

## Bet sizing shared by all personalities: base percentage of the player's
## money plus a random extra percentage, at least 1, everything when broke.
func _raiseAmount(baseFraction: float, randomPercent: int) -> int:
	if currentPlayer.money <= 2:
		return currentPlayer.money
	var amount: float = currentPlayer.money * baseFraction
	amount += currentPlayer.money * (randi() % randomPercent / 100.0)
	return maxi(int(amount), 1)

func processPlayerTurn(playerName: String, playerAction: int, playerActionAmount: int = 0) -> void:
	if not gameActive or currentPlayer.is_empty() or playerName != currentPlayer.name:
		return
	if _presentationBlocksBetting():
		return
	if not players.has(playerName) or not table.has(playerName):
		return
	if playerAction == ACTION.PASSED and table.highestBet > table[playerName]:
		# Illegal: facing a bet, the player must call, raise, or fold.
		return
	var actionAmount := playerActionAmount
	if playerAction == ACTION.RAISED:
		if playerName == "player1" and actionAmount <= 0:
			actionAmount = int(raiseLabel.text)
		actionAmount = mini(maxi(0, actionAmount), _maxRaiseFor(playerName))
	if playerName == "player1":
		changeUIDisabledState(true)
		nextPlayerReady = false
	var effectiveAction: int = playPlayerTurn(playerName, playerAction, actionAmount)
	_queueActionFeedback(playerName, effectiveAction)
	animateObject()

func playPlayerTurn(playerName: String, playerAction: int, playerActionAmount: int) -> int:
	var effectiveAction := playerAction
	if effectiveAction == ACTION.RAISED:
		var raiseAmount := maxi(0, mini(playerActionAmount, mini(int(players[playerName].money), _remainingContributionCap(playerName))))
		if table[playerName] + raiseAmount <= table.highestBet:
			# Not enough to raise above the current highest bet (for example
			# an all-in below it): treat the action as a call instead.
			effectiveAction = ACTION.CALLED
		else:
			table[playerName] = int(table[playerName]) + raiseAmount
			table.highestBet = maxi(table.highestBet, int(table[playerName]))
			players[playerName].money = int(players[playerName].money) - raiseAmount
			currentBidState = Poker.BID_STATES.CALL
			# A raise reopens the betting: everyone still in the hand must act again.
			for otherPlayerName in players:
				if otherPlayerName != playerName and not playersTurnState[ACTION.FOLDED].has(otherPlayerName):
					setPlayerTurnState(otherPlayerName, ACTION.WAITING)
			sfxPlayer["parameters/switch_to_clip"] = "Raise"
			sfxPlayer.play()
	if effectiveAction == ACTION.CALLED and table.highestBet <= table[playerName]:
		# Nothing to call: the action is equivalent to a pass.
		effectiveAction = ACTION.PASSED
	if effectiveAction == ACTION.CALLED:
		var callAmount: int = clampi(table.highestBet - int(table[playerName]), 0, mini(int(players[playerName].money), _remainingContributionCap(playerName)))
		table[playerName] = int(table[playerName]) + callAmount
		players[playerName].money = int(players[playerName].money) - callAmount
	if playerName != "player1":
		updateBidState(playerName, int(table[playerName]), players[playerName].playerType)
		updateMoneyState(playerName, int(players[playerName].money), players[playerName].playerType)
	updateUI()
	_syncChips()
	setPlayerTurnState(playerName, effectiveAction)
	updateCurrentPlayer()
	return effectiveAction


func actionNameFor(playerAction: int) -> String:
	return str(ACTION_FEEDBACK_NAMES.get(playerAction, ""))

func actionColorFor(playerAction: int) -> Color:
	return ACTION_FEEDBACK_COLORS.get(playerAction, Color.WHITE)

func seatPositionFor(playerName: String) -> Vector2:
	var seat := get_node_or_null("Table/TableGrid/" + _playerNodeName(playerName))
	if seat is Control:
		var seatRect: Rect2 = (seat as Control).get_global_rect()
		return seatRect.position + seatRect.size * 0.5
	if deckNode != null:
		return deckNode.global_position
	return Vector2.ZERO

func _presentationBlocksBetting() -> bool:
	return shuffleActive or showdownActive or actionFeedbackActive or phase in ["shuffle", "deal", "action_feedback", "showdown", "cleanup"]

func _queueActionFeedback(playerName: String, playerAction: int) -> void:
	if not ACTION_FEEDBACK_NAMES.has(playerAction):
		return
	actionFeedbackQueue.append({
		"player": playerName,
		"action": playerAction,
		"action_name": str(ACTION_FEEDBACK_NAMES[playerAction]),
		"color": ACTION_FEEDBACK_COLORS[playerAction],
	})
	actionFeedbackActive = true
	phase = "action_feedback"
	nextPlayerReady = false
	if playerName == "player1":
		changeUIDisabledState(true)

func _startNextActionFeedback() -> void:
	if activeActionFeedback != null or actionFeedbackQueue.is_empty() or not is_inside_tree():
		return
	var entry: Dictionary = actionFeedbackQueue.pop_front()
	var feedback = ACTION_FEEDBACK_SCENE.instantiate()
	feedback.name = "ActionFeedback"
	add_child(feedback)
	activeActionFeedback = feedback
	var actionName := str(entry.get("action_name", ""))
	feedback.finished.connect(_on_action_feedback_finished.bind(feedback, entry), CONNECT_ONE_SHOT)
	feedback.showAction(actionName, entry.get("color", Color.WHITE), seatPositionFor(str(entry.get("player", ""))))
	action_feedback_started.emit(str(entry.get("player", "")), actionName)

func _on_action_feedback_finished(feedback: Node, entry: Dictionary) -> void:
	if is_instance_valid(feedback) and activeActionFeedback == feedback:
		activeActionFeedback = null
	lastActionFeedback = {
		"player": str(entry.get("player", "")),
		"action": int(entry.get("action", ACTION.WAITING)),
		"action_name": str(entry.get("action_name", "")),
		"color": entry.get("color", Color.WHITE),
	}
	actionFeedbackActive = false
	if phase == "action_feedback":
		phase = "betting"
	action_feedback_finished.emit(str(entry.get("player", "")), str(entry.get("action_name", "")))
	presentation_finished.emit("action")
	if not gameActive or handSettled or showdownActive:
		return
	if not actionFeedbackQueue.is_empty():
		actionFeedbackActive = true
		phase = "action_feedback"
		_startNextActionFeedback()
		return
	if not shouldRoundContinue():
		endBettingRound()
		return
	animateObject()

func _clearActionFeedback() -> void:
	actionFeedbackQueue.clear()
	actionFeedbackActive = false
	if activeActionFeedback != null and is_instance_valid(activeActionFeedback):
		activeActionFeedback.queue_free()
	activeActionFeedback = null
	if phase == "action_feedback":
		phase = "betting" if gameActive else "idle"

func setPlayerTurnState(playerName: String, turnState: int) -> void:
	removePlayerFromTurnState(playerName)
	playersTurnState[turnState].append(playerName)

func removePlayerFromTurnState(playerName: String) -> void:
	for turnState in playersTurnState:
		playersTurnState[turnState].erase(playerName)

func updateCurrentPlayer() -> void:
	if playerOrder.is_empty():
		return
	var startPosition := playerOrder.find(currentPlayer.name)
	if startPosition < 0:
		startPosition = 0
	for offset in range(1, playerOrder.size() + 1):
		var candidateName := str(playerOrder[(startPosition + offset) % playerOrder.size()])
		if not players.has(candidateName):
			continue
		if playersTurnState[ACTION.FOLDED].has(candidateName):
			continue
		if int(players[candidateName].money) <= 0:
			continue
		currentPlayer = players[candidateName]
		return
	var firstId := str(playerOrder[startPosition])
	currentPlayer = players[firstId] if players.has(firstId) else currentPlayer

func shouldRoundContinue() -> bool:
	var folded: Array = playersTurnState[ACTION.FOLDED]
	if folded.size() == players.size() - 1:
		return false
	var solventLivePlayers := []
	for playerName in players:
		if not folded.has(playerName) and int(players[playerName].money) > 0:
			solventLivePlayers.append(playerName)
	for playerName in playersTurnState[ACTION.WAITING]:
		if not solventLivePlayers.has(playerName):
			continue
		if solventLivePlayers.size() > 1 or int(table.get(playerName, 0)) < int(table.get("highestBet", 0)):
			return true
	return false

func endBettingRound() -> void:
	if playersTurnState[ACTION.FOLDED].size() == players.size() - 1:
		endRound()
		return
	if table.cards.size() < 5:
		phase = "deal"
		dealCards(1)
		for playerName in players:
			if not playersTurnState[ACTION.FOLDED].has(playerName):
				setPlayerTurnState(playerName, ACTION.WAITING)
		currentBidState = Poker.BID_STATES.PASS
		animateObject()
		return
	endRound()

func endRound() -> void:
	if phase == "showdown" or phase == "cleanup" or showdownActive or handSettled:
		return
	nextPlayerReady = false
	animatedObjects.clear()
	phase = "showdown"
	showdownActive = true
	if dealButton != null:
		dealButton.disabled = true
	if players.has("player1"):
		changeUIDisabledState(true)
	var winners: Array = calculateWinner()
	var pot: int = _tablePot()
	var handNames := {}
	var selectedCards := []
	for winnerIdValue in winners:
		var winnerId := str(winnerIdValue)
		if not hands.has(winnerId):
			continue
		var evaluated: Dictionary = calculateHand(hands[winnerId] + table.cards)
		var handName := str(evaluated.get("hand", ""))
		handNames[winnerId] = handName
		for cardData in evaluated.get("cards", []):
			if cardData is Dictionary and not selectedCards.has(cardData):
				selectedCards.append(cardData)
	var primaryWinner := ""
	if winners.has("player1"):
		primaryWinner = "player1"
	elif not winners.is_empty():
		primaryWinner = str(winners[0])
	var winnerHandName := str(handNames.get(primaryWinner, ""))
	var preWinnerTotal := int(players[primaryWinner].money) if players.has(primaryWinner) else 0
	revealCards()
	var shares: Dictionary = dealWinnings(winners)
	var primaryShare := int(shares.get(primaryWinner, 0))
	settleHand()
	currentBidState = Poker.BID_STATES.PASS
	var losers := []
	for playerName in players:
		if not winners.has(playerName):
			losers.append(playerName)
	var winnerLabels := []
	for winnerIdValue in winners:
		var winnerId := str(winnerIdValue)
		var winnerHand := str(handNames.get(winnerId, ""))
		var label := _displayName(winnerId)
		if not winnerHand.is_empty():
			label += " (%s)" % winnerHand
		winnerLabels.append(label)
	var resultText := "No winner"
	if winnerLabels.size() == 1:
		resultText = str(winnerLabels[0])
	elif winnerLabels.size() > 1:
		resultText = "%d-way tie" % winnerLabels.size()
		if not winnerHandName.is_empty():
			resultText += ": " + winnerHandName
	var result := {
		"winners": winners.duplicate(),
		"winner_name": primaryWinner,
		"hand_name": winnerHandName,
		"losers": losers,
		"winner_total_start": preWinnerTotal,
		"winner_total_end": preWinnerTotal + primaryShare,
		"winnings": primaryShare,
		"pot": pot,
		"result_text": resultText,
		"cards": selectedCards.duplicate(),
		"shares": shares.duplicate(),
	}
	lastShowdownResult = result
	_highlightWinningCards(winners)
	await _awaitRevealAnimations()
	if not is_inside_tree():
		return
	await _awaitHighlightAnimations()
	if not is_inside_tree():
		return
	chipStack.hide()
	boardResult.winnerMoneyLabel = _moneyLabelFor(primaryWinner)
	boardResult.showResult(result)
	showdown_started.emit()
	presentation_finished.emit("showdown")
	var action: String = await boardResult.acknowledged
	lastShowdownAction = action
	showdown_acknowledged.emit(action)
	showdownActive = false
	if boardResult != null:
		boardResult.hide()
	phase = "cleanup"
	await _returnCardsToDeck()
	resetCardHighlights()
	resetUI()
	if chipStack != null:
		chipStack.show()
	updatePlayers()
	presentation_finished.emit("cleanup")
	gameActive = false
	if action == "leave":
		phase = "idle"
		leaveGame()
		return
	if not players.has("player1"):
		phase = "idle"
		gameOver()
		return
	if action == "deal_again" and _hasActiveOpponent() and int(players["player1"].money) > 0:
		phase = "idle"
		updateUI()
		startGame()
		return
	phase = "idle"
	updateUI()
	menuUI.show()
	tableData.hide()
	dealButton.disabled = not _hasActiveOpponent() or int(players.get("player1", {}).get("money", 0)) <= 0


func acknowledgeShowdown(action: String = "deal_again") -> void:
	if boardResult != null and boardResult.has_method("acknowledge"):
		boardResult.acknowledge(action)


func _tablePot() -> int:
	var pot := 0
	for key in table:
		if key in ["cards", "highestBet"]:
			continue
		if typeof(table[key]) == TYPE_INT:
			pot += int(table[key])
	return pot


func totalPot() -> int:
	return _tablePot()


func _winningsShares(winners: Array) -> Dictionary:
	var shares := {}
	if winners.is_empty():
		return shares
	var pot := _tablePot()
	var share := int(floor(float(pot) / float(winners.size())))
	var remainder := pot - share * winners.size()
	for index in range(winners.size()):
		shares[winners[index]] = share + (1 if index < remainder else 0)
	return shares


func _displayName(playerId: String) -> String:
	if playerId.begins_with("player") and playerId.substr(6).is_valid_int():
		return "Player " + playerId.substr(6)
	return playerId.capitalize()


func _syncChips() -> void:
	if chipStack == null or table.is_empty():
		return
	var playerContribution := int(table.get("player1", 0)) if typeof(table.get("player1", 0)) == TYPE_INT else 0
	chipStack.setBetAmount(playerContribution, _tablePot())


func _highlightWinningCards(winners: Array) -> void:
	resetCardHighlights()
	for winnerIdValue in winners:
		var winnerId := str(winnerIdValue)
		if not hands.has(winnerId):
			continue
		var evaluated: Dictionary = calculateHand(hands[winnerId] + table.cards)
		for cardData in evaluated.get("cards", []):
			if not (cardData is Dictionary):
				continue
			var cardName := str(cardData.get("name", ""))
			for slotPath in Poker.TABLE_CARD_PATHS.values():
				var slot = get_node_or_null(slotPath)
				if slot == null:
					continue
				for cardNode in slot.get_children():
					if not (cardNode is TextureRect):
						continue
					if str(cardNode.card.get("name", "")) == cardName:
						_highlightCardNode(cardNode)
						if not highlightedTableCardNames.has(cardName):
							highlightedTableCardNames.append(cardName)


func _highlightCardNode(cardNode: Control) -> void:
	if cardNode == null:
		return
	if cardNode.has_meta("highlight_tween"):
		var oldTween = cardNode.get_meta("highlight_tween")
		if oldTween is Tween and oldTween.is_valid():
			oldTween.kill()
	if not cardNode.has_meta("highlight_base_position"):
		cardNode.set_meta("highlight_base_position", cardNode.position)
	cardNode.set_meta("highlighted", true)
	var basePosition: Vector2 = cardNode.get_meta("highlight_base_position")
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_QUAD)
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(cardNode, "position", basePosition + Vector2(0, HIGHLIGHT_CARD_OFFSET), HIGHLIGHT_TWEEN_DURATION)
	cardNode.set_meta("highlight_tween", tween)


func resetCardHighlights() -> void:
	highlightedTableCardNames.clear()
	for cardNode in _allCardNodes():
		if cardNode.has_meta("highlight_tween"):
			var tween = cardNode.get_meta("highlight_tween")
			if tween is Tween and tween.is_valid():
				tween.kill()
		if cardNode.has_meta("highlight_base_position"):
			cardNode.position = cardNode.get_meta("highlight_base_position")
		cardNode.remove_meta("highlight_tween")
		cardNode.remove_meta("highlight_base_position")
		cardNode.set_meta("highlighted", false)


## Applies the settled Party delta and persists AI stacks/rotation exactly once.
func settleHand() -> Dictionary:
	if handSettled or not handInProgress:
		return { "success": false, "reason": "already_settled", "delta": 0, "money": Party.money }
	handSettled = true
	handInProgress = false
	var afterWallet := int(players.get("player1", {}).get("money", 0))
	var delta := afterWallet - playerWalletBeforeHand
	var transfer: Dictionary = Party.transferMoney(delta)
	var aiFunds := {}
	for aiIdValue in Poker.AI_PLAYER_IDS:
		var aiId := str(aiIdValue)
		aiFunds[aiId] = int(players[aiId].money) if players.has(aiId) else 0
	Poker.commitSettledHand(aiFunds, _activeLocalPlayerIds(), tableTownId)
	return { "success": true, "reason": "", "delta": int(transfer.get("delta", 0)), "money": Party.money }


func _awaitRevealAnimations() -> void:
	while true:
		var active := false
		for paths in Poker.PLAYER_CARD_PATHS.values():
			for slotPath in paths.values():
				var slot = get_node_or_null(slotPath)
				if slot == null:
					continue
				for cardNode in slot.get_children():
					if cardNode.has_method("isRevealAnimating") and bool(cardNode.isRevealAnimating()):
						active = true
		if not active:
			break
		await get_tree().process_frame


func _awaitHighlightAnimations() -> void:
	while true:
		var active := false
		for cardNode in _allCardNodes():
			if cardNode.has_meta("highlight_tween"):
				var tween = cardNode.get_meta("highlight_tween")
				if tween is Tween and tween.is_valid() and tween.is_running():
					active = true
		if not active:
			break
		await get_tree().process_frame


func _allCardNodes() -> Array:
	var cardNodes := []
	for paths in Poker.PLAYER_CARD_PATHS.values():
		for slotPath in paths.values():
			var slot = get_node_or_null(slotPath)
			if slot == null:
				continue
			for child in slot.get_children():
				if child is Control:
					cardNodes.append(child)
	for slotPath in Poker.TABLE_CARD_PATHS.values():
		var slot = get_node_or_null(slotPath)
		if slot == null:
			continue
		for child in slot.get_children():
			if child is Control:
				cardNodes.append(child)
	return cardNodes


func _returnCardsToDeck() -> void:
	var cardNodes := _allCardNodes()
	returnedCardCount = cardNodes.size()
	animatedObjects.clear()
	if cardNodes.is_empty() or deckNode == null or not is_inside_tree():
		_clearAllCards()
		return
	var tween := create_tween()
	tween.set_parallel(true)
	tween.set_trans(Tween.TRANS_QUAD)
	tween.set_ease(Tween.EASE_IN)
	for cardNode in cardNodes:
		if is_instance_valid(cardNode):
			tween.tween_property(cardNode, "global_position", deckNode.global_position, CARD_RETURN_DURATION)
			tween.tween_property(cardNode, "scale", Vector2(0.4, 0.4), CARD_RETURN_DURATION)
	await tween.finished
	_clearAllCards()


func _clearAllCards() -> void:
	for paths in Poker.PLAYER_CARD_PATHS.values():
		for slotPath in paths.values():
			_clearCardSlot(str(slotPath))
	for slotPath in Poker.TABLE_CARD_PATHS.values():
		_clearCardSlot(str(slotPath))


func _clearCardSlot(slotPath: String) -> void:
	var slot = get_node_or_null(slotPath)
	if slot == null:
		return
	for child in slot.get_children():
		slot.remove_child(child)
		child.queue_free()


func gameOver() -> void:
	if players.has("player1"):
		players["player1"].money = maxi(0, int(players["player1"].money))
	dealButton.disabled = true
	menuUI.show()
	tableData.hide()

func calculateWinner() -> Array:
	if playersTurnState[ACTION.FOLDED].size() == players.size() - 1:
		for turnState in playersTurnState:
			if turnState == ACTION.FOLDED:
				continue
			if not playersTurnState[turnState].is_empty():
				return [playersTurnState[turnState][0]]
	return calculateWinningHands()

func calculateWinningHands() -> Array:
	var winners: Array = []
	var bestScore: Array = []
	for playerName in players:
		if playersTurnState[ACTION.FOLDED].has(playerName):
			continue
		var hand: Dictionary = calculateHand(hands[playerName] + table.cards)
		var score: Array = [hand.rank]
		score.append_array(hand.tiebreak)
		if winners.is_empty() or compareHands(score, bestScore) < 0:
			bestScore = score
			winners = [playerName]
		elif compareHands(score, bestScore) == 0:
			winners.append(playerName)
	return winners

## Compares two hand scores of [rank, tiebreak1, tiebreak2,...].
## Returns a negative number when a wins, positive when b wins, 0 on a tie.
func compareHands(a: Array, b: Array) -> int:
	if a[0] != b[0]:
		return a[0] - b[0]
	for i in range(1, mini(a.size(), b.size())):
		if a[i] != b[i]:
			return b[i] - a[i]
	return 0

func calculateHand(cards: Array) -> Dictionary:
	var amountCounts := {}
	var suitedAmounts := {}
	for cardData in cards:
		amountCounts[cardData.amount] = amountCounts.get(cardData.amount, 0) + 1
		if not suitedAmounts.has(cardData.suit):
			suitedAmounts[cardData.suit] = []
		suitedAmounts[cardData.suit].append(cardData.amount)

	var amountsDesc: Array = amountCounts.keys()
	amountsDesc.sort()
	amountsDesc.reverse()
	for suit in suitedAmounts:
		suitedAmounts[suit].sort()
		suitedAmounts[suit].reverse()

	# Amounts grouped by how many times they appear, each group high to low.
	var amountsByCount := {}
	for amount in amountsDesc:
		var count: int = amountCounts[amount]
		if not amountsByCount.has(count):
			amountsByCount[count] = []
		amountsByCount[count].append(amount)

	var flushSuit := -1
	var straightFlushSuit := -1
	for suit in suitedAmounts:
		if straightFlushSuit == -1 and suitedAmounts[suit].size() >= STRAIGHT_FLUSH_SIZE:
			straightFlushSuit = suit
		if flushSuit == -1 and suitedAmounts[suit].size() >= FLUSH_SIZE:
			flushSuit = suit

	if straightFlushSuit != -1:
		var suited: Array = suitedAmounts[straightFlushSuit]
		if suited.has(10) and suited.has(11) and suited.has(12) and suited.has(13):
			return _makeHand(
				RANK.ROYAL_STRAIGHT_FLUSH,
				[13],
				_cardsForSuitAmounts(cards, straightFlushSuit, [10, 11, 12, 13])
			)
		var straightFlushHigh := findStraightHigh(suited, STRAIGHT_FLUSH_SIZE)
		if straightFlushHigh != -1:
			return _makeHand(
				RANK.STRAIGHT_FLUSH,
				[straightFlushHigh],
				_cardsForStraight(cards, STRAIGHT_FLUSH_SIZE, straightFlushHigh, straightFlushSuit)
			)
	if amountsByCount.has(4):
		var fourAmount: int = amountsByCount[4][0]
		var fourKickers := _highestExcept(amountsDesc, [fourAmount], 1)
		var fourSelected := _cardsForAmount(cards, fourAmount, 4)
		return _makeHand(RANK.FOUR_OF_A_KIND, [fourAmount] + fourKickers, fourSelected)
	if amountsByCount.has(3):
		var threeAmount: int = amountsByCount[3][0]
		var pairAmount := -1
		if amountsByCount[3].size() > 1:
			pairAmount = amountsByCount[3][1]
		if amountsByCount.has(2):
			pairAmount = maxi(pairAmount, amountsByCount[2][0])
		if pairAmount != -1:
			var fullHouseSelected := _cardsForAmount(cards, threeAmount, 3)
			fullHouseSelected.append_array(_cardsForAmount(cards, pairAmount, 2))
			return _makeHand(RANK.FULL_HOUSE, [threeAmount, pairAmount], fullHouseSelected)
	if flushSuit != -1:
		var flushAmounts: Array = suitedAmounts[flushSuit].slice(0, FLUSH_SIZE)
		return _makeHand(
			RANK.FLUSH,
			flushAmounts,
			_cardsForSuitAmounts(cards, flushSuit, flushAmounts)
		)
	var straightHigh := findStraightHigh(amountsDesc, STRAIGHT_SIZE)
	if straightHigh != -1:
		return _makeHand(
			RANK.STRAIGHT,
			[straightHigh],
			_cardsForStraight(cards, STRAIGHT_SIZE, straightHigh)
		)
	if amountsByCount.has(3):
		var threeAmount: int = amountsByCount[3][0]
		var threeKickers := _highestExcept(amountsDesc, [threeAmount], 2)
		var threeSelected := _cardsForAmount(cards, threeAmount, 3)
		return _makeHand(RANK.THREE_OF_A_KIND, [threeAmount] + threeKickers, threeSelected)
	if amountsByCount.has(2) and amountsByCount[2].size() > 1:
		var highPair: int = amountsByCount[2][0]
		var lowPair: int = amountsByCount[2][1]
		var pairKickers := _highestExcept(amountsDesc, [highPair, lowPair], 1)
		var twoPairSelected := _cardsForAmount(cards, highPair, 2)
		twoPairSelected.append_array(_cardsForAmount(cards, lowPair, 2))
		return _makeHand(RANK.TWO_PAIRS, [highPair, lowPair] + pairKickers, twoPairSelected)
	if amountsByCount.has(2):
		var pairAmount: int = amountsByCount[2][0]
		var pairKickers := _highestExcept(amountsDesc, [pairAmount], 3)
		var pairSelected := _cardsForAmount(cards, pairAmount, 2)
		return _makeHand(RANK.TWO_OF_A_KIND, [pairAmount] + pairKickers, pairSelected)
	var highCardAmounts: Array = amountsDesc.slice(0, 5)
	return _makeHand(RANK.HIGH_CARD, highCardAmounts, _cardsForAmounts(cards, highCardAmounts))

func _makeHand(rank: int, tiebreak: Array, selectedCards: Array = []) -> Dictionary:
	return {
		"hand": Poker.HANDS[rank],
		"rank": rank,
		"tiebreak": tiebreak,
		"cards": selectedCards,
	}

func _cardsForAmount(cards: Array, amount: int, limit: int = 1) -> Array:
	var result := []
	for cardData in cards:
		if cardData.amount != amount:
			continue
		result.append(cardData)
		if result.size() >= limit:
			break
	return result

func _cardsForAmounts(cards: Array, amounts: Array) -> Array:
	var result := []
	for amount in amounts:
		for cardData in cards:
			if cardData.amount != amount or result.has(cardData):
				continue
			result.append(cardData)
			break
	return result

func _cardsForSuitAmounts(cards: Array, suit: int, amounts: Array) -> Array:
	var result := []
	for amount in amounts:
		for cardData in cards:
			if cardData.suit != suit or cardData.amount != amount or result.has(cardData):
				continue
			result.append(cardData)
			break
	return result

func _cardsForStraight(cards: Array, runLength: int, high: int, suit: int = -1) -> Array:
	var result := []
	for value in range(high - runLength + 1, high + 1):
		var amount := 14 if value == 1 else value
		for cardData in cards:
			if cardData.amount != amount:
				continue
			if suit != -1 and cardData.suit != suit:
				continue
			if result.has(cardData):
				continue
			result.append(cardData)
			break
	return result

## Returns the highest card amount completing a run of runLength consecutive
## amounts, or -1 when there is no run. The ace counts as both high and low.
func findStraightHigh(amounts: Array, runLength: int) -> int:
	var uniqueAmounts := amounts.duplicate()
	uniqueAmounts.sort()
	if uniqueAmounts.has(14):
		uniqueAmounts.push_front(1)
	var best := -1
	var run := 1
	for i in range(1, uniqueAmounts.size()):
		if uniqueAmounts[i] == uniqueAmounts[i - 1] + 1:
			run += 1
			if run >= runLength:
				best = uniqueAmounts[i]
		elif uniqueAmounts[i] != uniqueAmounts[i - 1]:
			run = 1
	return best

func _highestExcept(amountsDesc: Array, excluded: Array, count: int) -> Array:
	var result := []
	for amount in amountsDesc:
		if excluded.has(amount):
			continue
		result.append(amount)
		if result.size() == count:
			break
	return result

func dealWinnings(winners: Array) -> Dictionary:
	var shares: Dictionary = _winningsShares(winners)
	for winnerId in shares:
		if players.has(winnerId):
			players[winnerId].money = int(players[winnerId].money) + int(shares[winnerId])
	_syncChips()
	return shares

func updatePlayers() -> void:
	for playerName in players.keys():
		if int(players[playerName].money) <= 0:
			playerOrder.erase(playerName)
			players.erase(playerName)
			table.erase(playerName)
			hands.erase(playerName)
			removePlayerFromTurnState(playerName)
			var container := get_node_or_null("Table/TableGrid/{player}/{player}Container".format({ "player": _playerNodeName(playerName) }))
			if container != null:
				container.hide()
	if players.is_empty():
		return
	for playerName in players:
		setPlayerTurnState(playerName, ACTION.WAITING)
	if currentPlayer.is_empty() or not players.has(currentPlayer.name):
		var firstId := str(playerOrder[0]) if not playerOrder.is_empty() else ""
		currentPlayer = players[firstId] if players.has(firstId) else {}

func revealCards() -> void:
	for playerName in players:
		if players[playerName].playerType == "player":
			continue
		for slotPath in Poker.PLAYER_CARD_PATHS[playerName].values():
			for cardNode in get_node(slotPath).get_children():
				cardNode.reveal()

func animateObject() -> void:
	if actionFeedbackActive:
		if activeActionFeedback == null:
			_startNextActionFeedback()
		return
	if animatedObjects.is_empty():
		onAnimationsFinished()
		return
	var cardNode = animatedObjects.pop_front()
	var tween := get_tree().create_tween()
	tween.tween_property(cardNode, "global_position", cardNode.endPosition, cardNode.duration).from(deckNode.global_position)
	tween.tween_callback(animateObject)
	await get_tree().process_frame
	if is_instance_valid(cardNode):
		cardNode.show()
		sfxPlayer.play()

func onAnimationsFinished() -> void:
	if not gameActive or currentPlayer.is_empty():
		return
	if actionFeedbackActive or showdownActive or not actionFeedbackQueue.is_empty():
		return
	if phase == "deal":
		phase = "betting"
		deal_finished.emit()
		presentation_finished.emit("deal")
		if not shouldRoundContinue():
			endBettingRound()
			return
	elif phase == "action_feedback":
		return
	if currentPlayer.name == "player1":
		changeUIDisabledState(false)
	else:
		nextPlayerReady = true

func changeUIDisabledState(disabled: bool = true) -> void:
	uIDisabled = disabled
	for node in get_tree().get_nodes_in_group("Game"):
		node.disabled = disabled
	if not disabled:
		updateActionButtons()

func updateActionButtons() -> void:
	if uIDisabled or _presentationBlocksBetting() or not players.has("player1") or table.is_empty():
		return
	var deficit: int = int(table.get("highestBet", 0)) - int(table.get("player1", 0))
	var remainingCap := _remainingContributionCap("player1")
	var maxRaise := _maxRaiseFor("player1")
	callButton.disabled = deficit <= 0 or (deficit > 0 and remainingCap <= 0)
	passButton.disabled = deficit > 0
	if int(raiseLabel.text) > maxRaise:
		raiseLabel.text = str(maxRaise)
	raiseButton.disabled = int(raiseLabel.text) <= 0 or maxRaise <= 0

func updateUI() -> void:
	raiseLabel.text = str(0)
	for player in players.values():
		updateBidState(player.name, table.get(player.name, 0), player.playerType)
		updateMoneyState(player.name, player.money, player.playerType)
	updateActionButtons()

func resetUI() -> void:
	_clearAllCards()

## "player1" -> "Player1", matching the UI node names. (String.capitalize()
## would insert a space before the digit.)
func _playerNodeName(playerName: String) -> String:
	return playerName[0].to_upper() + playerName.substr(1)

func _moneyLabelFor(playerName: String) -> Label:
	if not players.has(playerName):
		return null
	var playerType := str(players[playerName].get("playerType", ""))
	if playerType == "player":
		return get_node("Table/TableGrid/{player}UILeft/{player}UILeftContainer/{player}UILeftNumberContainer/Money".format({ "player": _playerNodeName(playerName) }))
	return get_node("Table/TableGrid/{player}/{player}Container/{player}UITopContainer/{player}UITopNumberMarginContainer/{player}UITopNumberContainer/Money".format({ "player": _playerNodeName(playerName) }))


func updateMoneyState(playerName: String, money: int, playerType: String) -> void:
	var moneyNode: Label
	if playerType == "player":
		moneyNode = get_node("Table/TableGrid/{player}UILeft/{player}UILeftContainer/{player}UILeftNumberContainer/Money".format({ "player": _playerNodeName(playerName) }))
	else:
		moneyNode = get_node("Table/TableGrid/{player}/{player}Container/{player}UITopContainer/{player}UITopNumberMarginContainer/{player}UITopNumberContainer/Money".format({ "player": _playerNodeName(playerName) }))
	moneyNode.text = str(money)

func updateBidState(playerName: String, bid: int, playerType: String) -> void:
	var bidNode: Label
	if playerType == "player":
		bidNode = get_node("Table/TableGrid/{player}UILeft/{player}UILeftContainer/{player}UILeftNumberContainer/Bid".format({ "player": _playerNodeName(playerName) }))
	else:
		bidNode = get_node("Table/TableGrid/{player}/{player}Container/{player}UITopContainer/{player}UITopNumberMarginContainer/{player}UITopNumberContainer/Bid".format({ "player": _playerNodeName(playerName) }))
	bidNode.text = str(bid)

func _on_help_button_pressed() -> void:
	$Popups/Rules.show()

func _on_hands_button_pressed() -> void:
	$Popups/Cards.show()

func _on_add_to_bid_pressed(addToBid: int) -> void:
	if not players.has("player1"):
		return
	raiseLabel.text = str(mini(int(raiseLabel.text) + addToBid, _maxRaiseFor("player1")))
	updateActionButtons()
