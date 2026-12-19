extends Node

## D3 card-back coverage plus the D4 presentation polish suite.
## Run as TestPokerPresentation.tscn.

const PokerTableDataScript = preload("res://Data/Poker/PokerTableData.gd")
const CardScene = preload("res://Minigames/Poker/Card.tscn")
const PokerScene = preload("res://Minigames/Poker/Poker.tscn")
const ChipStackScene = preload("res://Minigames/Poker/ChipStack.tscn")
const ChipScene = preload("res://Minigames/Poker/Chip.tscn")

const RED_BACK := "res://Assets/Cards/CardBackRed.png"
const BLUE_BACK := "res://Assets/Cards/CardBackBlue.png"
const FACE_TWO_HEARTS := "res://Assets/Cards/CardTwoofHearts.png"
const DECK_TEXTURE := "res://Assets/Cards/CardDeckRed2.png"
const DECK_SHUFFLE_TEXTURE := "res://Assets/Cards/CardDeckRedShuffle.png"

var failures := 0


func _ready() -> void:
	_testTableData()
	await _testCardBacks()
	_testPokerSceneBacks()
	await _testOpponentNameLayout()
	await _testCardFitsSlot()
	await _testShuffleAndDealPhase()
	await _testActionFeedback()
	await _testChips()
	await _testPairAndTwoPairHighlights()
	await _testFoldLayout()
	await _testShowdownFlow(true)
	await _testShowdownFlow(false)
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)


func _testTableData() -> void:
	print("\n--- Poker card-back data ---")
	_check(PokerTableDataScript.DEFAULT_CARD_BACK != null and PokerTableDataScript.DEFAULT_CARD_BACK.resource_path == RED_BACK, "the default card back is CardBackRed.png")
	_check(PokerTableDataScript.CARD_BACK_BY_TOWN.size() == 2, "the authored Town mapping contains Lazysprings and Snakeflats only")
	var red: Texture2D = PokerTableDataScript.cardBackForTown("Lazysprings")
	var blue: Texture2D = PokerTableDataScript.cardBackForTown("Snakeflats")
	_check(red != null and red.resource_path == RED_BACK, "Lazysprings resolves the red card back")
	_check(blue != null and blue.resource_path == BLUE_BACK, "Snakeflats resolves the blue card back")
	_check(PokerTableDataScript.cardBackForTown("Unknown Town") == PokerTableDataScript.DEFAULT_CARD_BACK, "an unknown Town falls back to red")
	_check(PokerTableDataScript.cardBackForTown("  ") == PokerTableDataScript.DEFAULT_CARD_BACK, "an empty Town falls back to red")
	_check(ResourceLoader.exists(RED_BACK) and ResourceLoader.exists(BLUE_BACK) and ResourceLoader.exists(FACE_TWO_HEARTS), "the card-back and face textures exist")


func _testCardBacks() -> void:
	print("\n--- Card scene and reveal ---")
	var sceneCard = CardScene.instantiate()
	add_child(sceneCard)
	await get_tree().process_frame
	_check(sceneCard.texture != null and sceneCard.texture.resource_path == RED_BACK, "Card.tscn defaults its texture to CardBackRed.png")
	var cardData := { "name": "Two of Hearts", "amount": 2, "suit": 0 }
	sceneCard.init(cardData, true, Vector2.ZERO, 0.1)
	_check(sceneCard.texture.resource_path == RED_BACK, "Card.init without a back uses the red fallback")
	var blue = load(BLUE_BACK)
	sceneCard.init(cardData, true, Vector2.ZERO, 0.1, blue)
	_check(sceneCard.texture.resource_path == BLUE_BACK, "Card.init accepts the selected Town back")
	sceneCard.reveal()
	_check(sceneCard.texture.resource_path == FACE_TWO_HEARTS, "Card.reveal restores the authored face texture")
	sceneCard.init(cardData, false, Vector2.ZERO, 0.1, blue)
	_check(sceneCard.texture.resource_path == FACE_TWO_HEARTS, "a face-up card ignores the selected back")
	sceneCard.queue_free()
	await get_tree().process_frame


func _testPokerSceneBacks() -> void:
	print("\n--- Poker scene card backs ---")
	var poker = PokerScene.instantiate()
	add_child(poker)
	poker.initScene({ "town_id": "Snakeflats" })
	_check(poker.deckNode.texture != null and poker.deckNode.texture.resource_path == DECK_TEXTURE, "the deck keeps its authored deck sprite")
	_check(poker.cardBackTexture != null and poker.cardBackTexture.resource_path == BLUE_BACK, "the table stores the resolved Snakeflats back")
	var cardData := { "name": "Two of Hearts", "amount": 2, "suit": 0 }
	poker.createCard(cardData, "Table/TableGrid/TableContainer/TableDataContainer/TableCardsContainer/CardSlot1", true, Vector2.ZERO)
	poker.createCard(cardData, "Table/TableGrid/TableContainer/TableDataContainer/TableCardsContainer/CardSlot2", false, Vector2.ZERO)
	var faceDownCard = poker.get_node("Table/TableGrid/TableContainer/TableDataContainer/TableCardsContainer/CardSlot1").get_child(0)
	var faceUpCard = poker.get_node("Table/TableGrid/TableContainer/TableDataContainer/TableCardsContainer/CardSlot2").get_child(0)
	_check(faceDownCard.texture.resource_path == BLUE_BACK, "runtime face-down cards receive the selected Town back")
	_check(faceUpCard.texture.resource_path == FACE_TWO_HEARTS, "runtime face-up cards keep their authored face texture")
	faceDownCard.reveal()
	_check(faceDownCard.texture.resource_path == FACE_TWO_HEARTS, "runtime reveal restores the face texture")
	poker.initScene({ "town_id": "Lazysprings" })
	_check(poker.deckNode.texture.resource_path == DECK_TEXTURE, "changing Town card backs does not change the deck sprite")
	poker.initScene({ "town_id": "Unknown Town" })
	_check(poker.deckNode.texture.resource_path == DECK_TEXTURE, "an unknown Town also preserves the authored deck sprite")
	poker.queue_free()


func _testOpponentNameLayout() -> void:
	print("\n--- Opponent name layout ---")
	var poker = PokerScene.instantiate()
	add_child(poker)
	await get_tree().process_frame
	await get_tree().process_frame
	for playerNumber in range(2, 5):
		var playerNode := "Player%d" % playerNumber
		var uiBase := "Table/TableGrid/%s/%sContainer/%sUITopContainer" % [playerNode, playerNode, playerNode]
		var labelContainer: Control = poker.get_node(uiBase + "/%sUITopLabelContainer" % playerNode)
		var numberContainer: Control = poker.get_node(uiBase + "/%sUITopNumberMarginContainer/%sUITopNumberContainer" % [playerNode, playerNode])
		var nameLabel: Label = labelContainer.get_node("Name")
		var spacer: Label = numberContainer.get_node("NameSpacer")
		_check(nameLabel.text == "Player %d" % playerNumber, "%s shows its name in the label column" % playerNode)
		_check(spacer.text.strip_edges().is_empty(), "%s has no duplicate Player text in the value column" % playerNode)
		_check(absf(nameLabel.get_global_rect().size.y - spacer.get_global_rect().size.y) <= 0.5, "%s keeps Money and Bid rows aligned" % playerNode)
		var moneyLabel: Label = labelContainer.get_node("Money")
		var moneyValue: Label = numberContainer.get_node("Money")
		_check(absf(moneyLabel.get_global_rect().position.y - moneyValue.get_global_rect().position.y) <= 0.5, "%s Money label and value share a row" % playerNode)
	var player3Cards: Control = poker.get_node("Table/TableGrid/Player3/Player3Container/Player3CardsContainer")
	var player3Info: Control = poker.get_node("Table/TableGrid/Player3/Player3Container/Player3UITopContainer")
	var cardsBefore: Rect2 = player3Cards.get_global_rect()
	var infoBefore: Rect2 = player3Info.get_global_rect()
	for values in [[0, 0], [7, 2], [100, 25], [123456, 987654]]:
		poker.updateMoneyState("player3", values[0], "ai")
		poker.updateBidState("player3", values[1], "ai")
		await get_tree().process_frame
		_check(player3Cards.get_global_rect() == cardsBefore, "Player3 cards stay fixed when money and bid change to %s/%s" % [values[0], values[1]])
		_check(player3Info.get_global_rect() == infoBefore, "Player3 info keeps its fixed width for %s/%s" % [values[0], values[1]])
	poker.queue_free()
	await get_tree().process_frame


func _testCardFitsSlot() -> void:
	print("\n--- Card slot alignment ---")
	var poker = PokerScene.instantiate()
	add_child(poker)
	await get_tree().process_frame
	await get_tree().process_frame
	var slotPath: String = Poker.PLAYER_CARD_PATHS["player1"]["card1"]
	var slot: Control = poker.get_node(slotPath)
	var cardsContainer: Control = poker.get_node("Table/TableGrid/Player1/Player1Container/Player1CardsMarginContainer/Player1CardsContainer")
	poker.createCard({ "name": "Ace of Clubs", "amount": 14, "suit": 3 }, slotPath, false, slot.global_position)
	poker.animatedObjects.clear()
	var card: Control = slot.get_child(0)
	card.show()
	await get_tree().process_frame
	_check(card.get_global_rect() == slot.get_global_rect(), "a dealt card fills its slot")
	_check(absf(slot.get_global_rect().end.y - cardsContainer.get_global_rect().end.y) <= 0.5, "Player1's card slot reaches the bottom of its card row")
	_check(absf(card.get_global_rect().end.y - cardsContainer.get_global_rect().end.y) <= 0.5, "Player1's card reaches the bottom of its card row")
	poker.queue_free()
	await get_tree().process_frame


func _prepareShowdownPoker() -> Node:
	Poker.resetForNewGame()
	Party.resetForNewGame()
	Party.money = 100
	var poker = PokerScene.instantiate()
	add_child(poker)
	await get_tree().process_frame
	await get_tree().process_frame
	poker.set_process(false)
	poker.initScene({ "town_id": "Lazysprings" })
	poker.menuUI.hide()
	poker.tableData.show()
	await get_tree().process_frame
	poker.players["player1"].money = 90
	poker.players["player2"].money = 96
	poker.players["player3"].money = 100
	poker.players["player4"].money = 100
	poker.buildTable()
	poker.handInProgress = true
	poker.handSettled = false
	poker.gameActive = true
	poker.playerWalletBeforeHand = 100
	poker.phase = "betting"
	poker.handContributionCaps = { "player1": 25, "player2": 25, "player3": 25, "player4": 25 }
	poker.resetTurnState()
	poker.playerOrder = ["player1", "player2", "player3", "player4"]
	poker.currentPlayer = poker.players["player1"]
	var holeNames := {
		"player1": ["King of Spades", "Queen of Spades"],
		"player2": ["Two of Diamonds", "Seven of Clubs"],
		"player3": ["Eight of Hearts", "Nine of Hearts"],
		"player4": ["Ace of Clubs", "Five of Clubs"],
	}
	for playerName in holeNames:
		poker.hands[playerName] = []
		for index in range(holeNames[playerName].size()):
			var cardData: Dictionary = _cardByName(holeNames[playerName][index])
			poker.hands[playerName].append(cardData)
			var slotPath: String = Poker.PLAYER_CARD_PATHS[playerName]["card" + str(index + 1)]
			_placeCard(poker, str(cardData.name), slotPath, playerName != "player1")
	var boardNames := ["Ten of Spades", "Jack of Spades", "Two of Hearts", "Three of Diamonds", "Four of Clubs"]
	for index in range(boardNames.size()):
		var cardData: Dictionary = _cardByName(boardNames[index])
		poker.table.cards.append(cardData)
		var slotPath: String = Poker.TABLE_CARD_PATHS["card" + str(index + 1)]
		_placeCard(poker, str(cardData.name), slotPath, false)
	poker.table["player1"] = 10
	poker.table["player2"] = 4
	poker.table["highestBet"] = 10
	poker._syncChips()
	poker.updateUI()
	poker.animatedObjects.clear()
	return poker


func _tableCardNodes(poker: Node) -> Dictionary:
	var nodes := {}
	for slotPath in Poker.TABLE_CARD_PATHS.values():
		var slot = poker.get_node(slotPath)
		for child in slot.get_children():
			nodes[str(child.card.name)] = child
	return nodes


func _allCardSlotCount(poker: Node) -> int:
	var count := 0
	for paths in Poker.PLAYER_CARD_PATHS.values():
		for slotPath in paths.values():
			count += poker.get_node(slotPath).get_child_count()
	for slotPath in Poker.TABLE_CARD_PATHS.values():
		count += poker.get_node(slotPath).get_child_count()
	return count


func _testShowdownFlow(dealAgain: bool) -> void:
	var scenario := "Deal Again" if dealAgain else "Leave"
	print("\n--- Showdown, countdown, highlights and %s ---" % scenario)
	var poker = await _prepareShowdownPoker()
	var panel = poker.boardResult
	_check(panel.get_parent() == poker.get_node("Table/TableGrid/TableContainer/TableDataContainer/TableBetsContainer/TableBetsCenterContainer"), "the end result is authored in the board betting area")
	_check(poker.get_node("Popups").get_child_count() == 2, "no end-result popup is present")
	var boardNodes: Dictionary = _tableCardNodes(poker)
	var baselineY := {}
	for cardName in boardNodes:
		baselineY[cardName] = boardNodes[cardName].position
	var aiCard = poker.get_node(Poker.PLAYER_CARD_PATHS["player2"]["card1"]).get_child(0)
	_check(aiCard.faceDown and aiCard.texture.resource_path == RED_BACK, "the AI hole card starts face-down")
	_check(not panel.visible, "the board result starts hidden")
	var ackSignals := []
	poker.showdown_acknowledged.connect(func(action: String) -> void: ackSignals.append(action))
	poker.endRound()
	await poker.showdown_started
	var result: Dictionary = poker.lastShowdownResult
	_check(poker.showdownActive and poker.phase == "showdown" and poker.gameActive, "endRound holds in the showdown phase")
	_check(panel.visible, "the board result stays visible for acknowledgement")
	_check(result.get("winners", []) == ["player1"] and int(result.get("winnings", -1)) == 14 and int(result.get("pot", -1)) == 14, "winners and pot are computed once")
	_check(int(result.get("winner_total_start", -1)) == 90 and int(result.get("winner_total_end", -1)) == 104, "the displayed winner total spans the settled winnings")
	_check(int(Party.money) == 104 and int(poker.players["player1"].money) == 104, "the economic result settles once before acknowledgement")
	_check(int(poker.players["player2"].money) == 96 and int(poker.players["player3"].money) == 100 and int(poker.players["player4"].money) == 100, "losing stacks settle once")
	_check(not bool(poker.settleHand().get("success", true)), "a held showdown cannot settle the same hand twice")
	_check(Poker.rotation == { "first_player": 1, "small_blind": 2, "big_blind": 3 }, "the settled rotation advances once")
	_check(panel.winnerMoneyLabel == poker._moneyLabelFor("player1") and panel.winnerMoneyLabel.text == "90", "the winner's existing money label starts at the pre-payout amount")
	_check(panel.resultSlot.get_theme_font_size("font_size") >= 12 and panel.resultSlot.get_theme_constant("outline_size") >= 3, "the board winner text is large and outlined")
	_check(panel.find_child("LosersSlot", true, false) == null and panel.find_child("TotalsRow", true, false) == null, "losers, total and separate winnings labels are absent")
	var betsCenter: Control = poker.get_node("Table/TableGrid/TableContainer/TableDataContainer/TableBetsContainer/TableBetsCenterContainer")
	var betsCenterRect: Rect2 = betsCenter.get_global_rect()
	await get_tree().process_frame
	_check(absf(betsCenterRect.size.y - 55.0) <= 0.5, "the betting-content area is 55px tall during showdown")
	_check(betsCenterRect.encloses(panel.get_global_rect()), "the board result stays inside the 55px betting-content area")
	_check(betsCenterRect.encloses(panel.resultSlot.get_global_rect()) and betsCenterRect.encloses(panel.dealAgainButton.get_global_rect()) and betsCenterRect.encloses(panel.leaveButton.get_global_rect()), "the result line and buttons stay inside the betting-content area without covering the shared cards")
	_check(poker.chipStack.getDisplayedPlayerAmount() == 10 and poker.chipStack.getDisplayedPotAmount() == 14, "the table chip stacks show the settled table contributions")
	_check(not aiCard.faceDown and aiCard.texture.resource_path.ends_with("CardTwoofDiamonds.png") and not aiCard.isRevealAnimating(), "opponent hole cards reveal face-up on the board with the turn animation completed")
	_check(not poker.calculateHand(poker.hands["player1"] + poker.table.cards).get("cards", []).is_empty(), "calculateHand exposes its selected cards")
	_check(poker.highlightedTableCardNames.size() == 2 and poker.highlightedTableCardNames.has("Ten of Spades") and poker.highlightedTableCardNames.has("Jack of Spades"), "only shared winning-hand cards are highlighted")
	var sharedWinningMoved := true
	var sharedOtherStayed := true
	for cardName in boardNodes:
		var cardNode = boardNodes[cardName]
		var moved := absf(float(cardNode.position.y) - (float(baselineY[cardName].y) + 6.0)) <= 0.5
		var stayed := absf(float(cardNode.position.y) - float(baselineY[cardName].y)) <= 0.5
		if cardName in ["Ten of Spades", "Jack of Spades"]:
			if not moved or not bool(cardNode.get_meta("highlighted", false)):
				sharedWinningMoved = false
		elif not stayed or bool(cardNode.get_meta("highlighted", true)):
			sharedOtherStayed = false
	_check(sharedWinningMoved, "selected shared cards move downward and are marked highlighted")
	_check(sharedOtherStayed, "non-contributing shared cards do not move or highlight")
	_check(poker.dealButton.disabled, "Deal is disabled while results wait")
	var countdownFinished := [false]
	panel.countdown_finished.connect(func() -> void: countdownFinished[0] = true)
	var conservationHeld := true
	var frames := 0
	var lastShownMoney := 90
	while not countdownFinished[0] and frames < 600:
		var shownMoney: int = int(panel.winnerMoneyLabel.text)
		if shownMoney < lastShownMoney or shownMoney < 90 or shownMoney > 104:
			conservationHeld = false
		lastShownMoney = shownMoney
		await get_tree().process_frame
		frames += 1
	_check(countdownFinished[0], "the winner-money count completes on its completion signal")
	_check(conservationHeld and panel.winnerMoneyLabel.text == "104", "winnings count directly into the winner's money label to the exact settled amount")
	_check(int(Party.money) == 104 and int(poker.players["player1"].money) == 104, "the countdown never mutates wallets")
	_check(panel.visible and poker.phase == "showdown" and poker.showdownActive, "results remain until explicit acknowledgement")
	_check(_allCardSlotCount(poker) == 13, "no card disappears while the result waits")
	for _index in 5:
		await get_tree().process_frame
	_check(panel.visible and poker.phase == "showdown" and not poker.shuffleActive, "no new hand starts before acknowledgement")
	await _completeShowdownScenario(poker, panel, dealAgain, ackSignals)


func _completeShowdownScenario(poker: Node, panel: Node, dealAgain: bool, ackSignals: Array) -> void:
	var cleanupSeen := [false]
	poker.presentation_finished.connect(func(kind: String) -> void:
		if kind == "cleanup":
			cleanupSeen[0] = true)
	if dealAgain:
		panel.dealAgainButton.pressed.emit()
	else:
		panel.leaveButton.pressed.emit()
	_check(panel.isAcknowledged(), "the explicit exit action acknowledges the showdown once")
	panel.leaveButton.pressed.emit()
	panel.dealAgainButton.pressed.emit()
	_check(ackSignals.size() == 1, "extra exit presses cannot acknowledge the showdown twice")
	var frames := 0
	while not cleanupSeen[0] and frames < 600:
		await get_tree().process_frame
		frames += 1
	_check(cleanupSeen[0], "card-return cleanup emits its completion signal")
	_check(ackSignals == (["deal_again"] if dealAgain else ["leave"]) and poker.lastShowdownAction == ("deal_again" if dealAgain else "leave"), "the chosen exit action is reported once")
	await get_tree().process_frame
	_check(not poker.showdownActive and not panel.visible, "acknowledgement closes the showdown presentation")
	_check(poker.returnedCardCount == 13 and _allCardSlotCount(poker) == 0, "all table and hand cards return to the deck without leaking nodes")
	_check(poker.highlightedTableCardNames.is_empty(), "every winning-card highlight resets after cleanup")
	_check(Poker.rotation == { "first_player": 1, "small_blind": 2, "big_blind": 3 }, "cleanup does not alter the settled rotation")
	if dealAgain:
		_check(poker.shuffleActive or poker.phase == "shuffle", "Deal Again starts the next hand's shuffle after acknowledgement and cleanup")
		_check(int(Party.money) == 104 and int(poker.players["player1"].money) == 104, "starting the next shuffle does not alter settled money")
	else:
		_check(not poker.gameActive and poker.phase == "idle" and not poker.shuffleActive, "Leave closes the settled hand without starting another")
		_check(int(Party.money) == 104 and int(poker.players["player1"].money) == 104, "leaving leaves the settled money untouched")
	poker.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	Poker.resetForNewGame()
	Party.resetForNewGame()


func _testShuffleAndDealPhase() -> void:
	print("\n--- Shuffle and deal phase blocking ---")
	Poker.resetForNewGame()
	Party.resetForNewGame()
	Party.money = 100
	var poker = PokerScene.instantiate()
	add_child(poker)
	await get_tree().process_frame
	poker.set_process(false)
	var signals := []
	poker.presentation_finished.connect(func(kind: String) -> void: signals.append(kind))
	var walletBefore := {}
	for playerName in poker.players:
		walletBefore[playerName] = int(poker.players[playerName].money)
	poker.startGame()
	_check(poker.shuffleActive and poker.phase == "shuffle", "startGame enters the shuffle phase")
	_check(poker.deckNode.texture is AtlasTexture and (poker.deckNode.texture as AtlasTexture).atlas.resource_path == DECK_SHUFFLE_TEXTURE, "shuffle starts the deck sprite-sheet animation")
	_check(is_zero_approx(poker.deckNode.rotation_degrees), "the removed rotation shuffle does not rotate the static deck")
	_check(poker.dealButton.disabled and poker.uIDisabled, "shuffle disables Deal and player actions")
	var handsEmpty := true
	for playerName in poker.hands:
		if not poker.hands[playerName].is_empty():
			handsEmpty = false
	_check(handsEmpty, "hands stay empty during shuffle")
	var contributionsZero := true
	for key in poker.table:
		if key in ["cards", "highestBet"]:
			continue
		if typeof(poker.table[key]) == TYPE_INT and int(poker.table[key]) != 0:
			contributionsZero = false
	_check(contributionsZero, "no bets or blinds post during shuffle")
	_check(poker.deck.size() == 52, "the deck is built once before shuffle")
	var deckBefore: Array = poker.deck.duplicate(true)
	var turnStateBefore: Dictionary = poker.playersTurnState.duplicate(true)
	poker.startGame()
	poker.processPlayerTurn("player1", poker.ACTION.RAISED, 10)
	var earlyBets := false
	for key in poker.table:
		if key in ["cards", "highestBet"]:
			continue
		if typeof(poker.table[key]) == TYPE_INT and int(poker.table[key]) != 0:
			earlyBets = true
	var walletChanged := false
	for playerName in poker.players:
		if int(poker.players[playerName].money) != int(walletBefore[playerName]):
			walletChanged = true
	_check(!earlyBets and not walletChanged and poker.playersTurnState == turnStateBefore, "early actions and duplicate startGame are blocked during shuffle")
	var frames := 0
	while not signals.has("shuffle") and frames < 900:
		await get_tree().process_frame
		frames += 1
	_check(signals.has("shuffle"), "the shuffle emits its completion signal")
	_check(poker.shuffleFrameSequence == [0, 1, 2, 3, 4, 5, 0, 1, 2, 3, 4, 5], "the six-frame deck shuffle plays twice in order")
	_check(poker.deckNode.texture.resource_path == DECK_TEXTURE, "the deck returns to its static sprite after the twice-played sheet")
	_check(poker.deck == deckBefore, "the shuffle phase leaves the built deck unchanged")
	_check(poker.uIDisabled, "betting stays disabled while cards are dealt")
	poker.processPlayerTurn("player1", poker.ACTION.CALLED)
	_check(poker.playersTurnState[poker.ACTION.WAITING].size() == poker.players.size(), "no action advances during the deal animation")
	frames = 0
	while not signals.has("deal") and frames < 1800:
		await get_tree().process_frame
		frames += 1
	_check(signals.has("deal"), "the retained deal animation emits its completion signal")
	_check(poker.phase == "betting", "betting opens only after shuffle and deal complete")
	_check(poker.hands["player1"].size() == 2 and poker.table.cards.size() == 3 and poker.deck.size() == 41, "the shuffle/deal sequence deals the authored hand and board once")
	_check(int(poker.table.get("player2", 0)) == Poker.SMALL_BLIND and int(poker.table.get("player3", 0)) == Poker.BIG_BLIND, "blinds post once after shuffle")
	poker.queue_free()
	await get_tree().process_frame
	Poker.resetForNewGame()
	Party.resetForNewGame()


func _testActionFeedback() -> void:
	print("\n--- Action feedback presentation ---")
	Poker.resetForNewGame()
	Party.resetForNewGame()
	Party.money = 100
	var poker = PokerScene.instantiate()
	add_child(poker)
	await get_tree().process_frame
	await get_tree().process_frame
	poker.set_process(false)
	poker.menuUI.hide()
	poker.tableData.show()
	for playerName in poker.players:
		poker.players[playerName].money = 100
	poker.buildTable()
	poker.handInProgress = true
	poker.handSettled = false
	poker.playerWalletBeforeHand = 100
	poker.gameActive = true
	poker.phase = "betting"
	poker.handContributionCaps = { "player1": 25, "player2": 25, "player3": 25, "player4": 25 }
	poker.resetTurnState()
	poker.playerOrder = ["player1", "player2", "player3", "player4"]
	poker.currentPlayer = poker.players["player1"]
	poker.changeUIDisabledState(false)
	var started := []
	poker.action_feedback_started.connect(func(playerName: String, actionName: String) -> void:
		started.append([playerName, actionName]))
	poker.processPlayerTurn("player1", poker.ACTION.PASSED)
	var feedback = poker.activeActionFeedback
	_check(feedback != null and feedback.name == "ActionFeedback", "one ActionFeedback node is instanced for the action")
	_check(feedback.get_parent() == poker, "the action feedback lives on the Poker coordinator")
	_check(feedback.actionName == "Pass" and feedback.label.text == "Pass", "the popup shows the acting action name")
	var passColor: Color = poker.actionColorFor(poker.ACTION.PASSED)
	_check(feedback.actionColor == passColor and feedback.label.get_theme_color("font_color") == passColor, "the popup uses the per-action color")
	_check(feedback.label.get_theme_constant("outline_size") >= 3, "the popup label is outlined")
	var backgroundStyle: StyleBoxFlat = feedback.label.get_theme_stylebox("normal") as StyleBoxFlat
	_check(backgroundStyle != null and backgroundStyle.bg_color.a > 0.0 and backgroundStyle.bg_color.a < 1.0, "the popup label has a slightly transparent background")
	_check(feedback.global_position == poker.seatPositionFor("player1"), "the popup starts at the actor's seat")
	_check(feedback.targetPosition - feedback.startPosition == Vector2(0, -10), "the popup target is exactly 10 pixels upward")
	_check(is_equal_approx(float(feedback.duration), 0.75), "the popup tween lasts exactly 0.75 seconds")
	_check(started.size() == 1 and started[0] == ["player1", "Pass"], "one popup is issued for the actor action")
	_check(poker.actionFeedbackActive and poker.phase == "action_feedback" and poker.uIDisabled and not poker.nextPlayerReady, "betting and advancement are blocked during the popup")
	var turnStateBefore: Dictionary = poker.playersTurnState.duplicate(true)
	var tableBefore: Dictionary = poker.table.duplicate(true)
	var playersBefore: Dictionary = poker.players.duplicate(true)
	poker.processPlayerTurn("player2", poker.ACTION.PASSED)
	_check(poker.playersTurnState == turnStateBefore and poker.table == tableBefore and poker.players == playersBefore and started.size() == 1, "a second action cannot advance while the popup is visible")
	var finished := [0]
	feedback.finished.connect(func() -> void: finished[0] += 1)
	var frames := 0
	while finished[0] == 0 and frames < 600:
		await get_tree().process_frame
		frames += 1
	_check(finished[0] == 1, "the popup emits finished exactly once")
	_check(poker.lastActionFeedback.get("player", "") == "player1" and poker.lastActionFeedback.get("action_name", "") == "Pass", "the finished popup reports its actor and action")
	await get_tree().process_frame
	_check(poker.activeActionFeedback == null and not poker.actionFeedbackActive, "the popup is released after completion")
	_check(poker.find_children("ActionFeedback", "", true, false).is_empty(), "no feedback node leaks after completion")
	_check(poker.phase == "betting" and poker.nextPlayerReady, "turn advancement resumes only after the completion signal")
	var names := [poker.actionNameFor(poker.ACTION.PASSED), poker.actionNameFor(poker.ACTION.CALLED), poker.actionNameFor(poker.ACTION.RAISED), poker.actionNameFor(poker.ACTION.FOLDED)]
	_check(names == ["Pass", "Call", "Raise", "Fold"], "the four actions map to Pass/Call/Raise/Fold")
	var colors := [poker.actionColorFor(poker.ACTION.PASSED), poker.actionColorFor(poker.ACTION.CALLED), poker.actionColorFor(poker.ACTION.RAISED), poker.actionColorFor(poker.ACTION.FOLDED)]
	var uniqueColors := {}
	for color in colors:
		uniqueColors[color] = true
	_check(uniqueColors.size() == 4, "each action has a distinct color")
	poker.gameActive = false
	poker.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	Poker.resetForNewGame()
	Party.resetForNewGame()


func _testChips() -> void:
	print("\n--- Chip stacks ---")
	var stack = ChipStackScene.instantiate()
	add_child(stack)
	await get_tree().process_frame
	_check(absf(stack.size.y - 55.0) <= 0.5, "the reusable chip stack is 55px tall")
	_check(absf(stack.size.x - 180.0) <= 0.5, "the reusable chip stack keeps a fixed 180px width")
	var playerStack: Control = stack.get_node("PlayerStack")
	var potStack: Control = stack.get_node("PotStack")
	var playerCaption: Label = stack.get_node("PlayerCaption")
	var playerAmount: Label = stack.get_node("PlayerAmount")
	var totalCaption: Label = stack.get_node("TotalCaption")
	var totalAmount: Label = stack.get_node("TotalAmount")
	_check(playerCaption.text == "Player" and totalCaption.text == "Total", "the piles are labelled Player and Total")
	_check(playerAmount.text == "0" and totalAmount.text == "0", "both pile amounts start at 0")
	var stackRectBefore: Rect2 = stack.get_global_rect()
	var playerPileBefore: Rect2 = playerStack.get_global_rect()
	var potPileBefore: Rect2 = potStack.get_global_rect()
	_check(playerCaption.get_global_rect().end.x <= playerPileBefore.position.x and playerAmount.get_global_rect().end.x <= playerPileBefore.position.x, "the Player caption and amount sit left of the Player pile")
	_check(totalCaption.get_global_rect().end.x <= potPileBefore.position.x and totalAmount.get_global_rect().end.x <= potPileBefore.position.x, "the Total caption and amount sit left of the Total pile")
	_check(playerCaption.get_global_rect().end.y <= playerAmount.get_global_rect().position.y and totalCaption.get_global_rect().end.y <= totalAmount.get_global_rect().position.y, "each pile caption sits above its amount")
	stack.setBetAmount(7, 15)
	_check(playerAmount.text == "7" and totalAmount.text == "15", "the caption amounts mirror the two chip piles")
	_check(stack.get_global_rect() == stackRectBefore and playerStack.get_global_rect() == playerPileBefore and potStack.get_global_rect() == potPileBefore, "showing chips does not move the chip layout")
	_check(stack.getDisplayedPlayerAmount() == 7 and stack.getDisplayedPotAmount() == 15, "displayed chip values match the player contribution and total pot")
	_check(stack.getPlayerChipCount() == 7 and stack.getPotChipCount() == 15, "unit bets are shown as individual chip sprites")
	var playerChips := playerStack.get_children()
	var spacing := 0.0
	if playerChips.size() >= 2:
		spacing = absf(float(playerChips[0].position.y) - float(playerChips[1].position.y))
	_check(is_equal_approx(spacing, 2.0), "the player stack overlaps chips by a fixed 2px vertical offset")
	var overlaps := false
	if playerChips.size() >= 2:
		overlaps = spacing < float(playerChips[0].size.y)
	_check(overlaps, "chip sprites overlap vertically instead of forming a grid")
	var insideRoot := true
	for child in playerChips:
		if not Rect2(Vector2.ZERO, playerStack.size).encloses(Rect2(child.position, child.size)):
			insideRoot = false
	for child in potStack.get_children():
		if not Rect2(Vector2.ZERO, potStack.size).encloses(Rect2(child.position, child.size)):
			insideRoot = false
	_check(insideRoot, "the chip stacks stay inside the ChipStack bounds")
	_check(stack.newestChip == potStack.get_child(potStack.get_child_count() - 1), "the newest chip is the last chip in the changed stack")
	_check(stack.newestChip.scale.x > 1.0, "the newest chip pulses immediately when added")
	var playerFirst = playerChips[0]
	var potCountBefore: int = potStack.get_child_count()
	stack.setBetAmount(7, 18)
	_check(playerStack.get_child_count() == 7 and playerStack.get_child(0) == playerFirst, "an unchanged contribution stack is not rebuilt")
	_check(potStack.get_child_count() == 18 and stack.getDisplayedPotAmount() == 18 and stack.getDisplayedPotAmount() != potCountBefore + 18, "a changed pot stack is rebuilt without duplicating the total")
	var potFirst = potStack.get_child(0)
	stack.setBetAmount(7, 18)
	_check(potStack.get_child(0) == potFirst and potStack.get_child_count() == 18, "repeating the same bet rebuilds nothing")
	stack.setBetAmount(60, 100)
	_check(playerAmount.text == "60" and totalAmount.text == "100", "larger amounts update both pile indicators")
	_check(stack.get_global_rect() == stackRectBefore and playerStack.get_global_rect() == playerPileBefore and potStack.get_global_rect() == potPileBefore, "larger amounts do not move the chip layout")
	_check(stack.getDisplayedPlayerAmount() == 60 and stack.getDisplayedPotAmount() == 100, "larger stacks preserve the displayed amount through denominations")
	var largeInside := true
	for child in playerStack.get_children():
		if not Rect2(Vector2.ZERO, playerStack.size).encloses(Rect2(child.position, child.size)):
			largeInside = false
	for child in potStack.get_children():
		if not Rect2(Vector2.ZERO, potStack.size).encloses(Rect2(child.position, child.size)):
			largeInside = false
	_check(largeInside, "large stacks remain inside the ChipStack bounds")
	stack.setBetAmount(30, 30)
	var unitInside := true
	for child in playerStack.get_children():
		if not Rect2(Vector2.ZERO, playerStack.size).encloses(Rect2(child.position, child.size)):
			unitInside = false
	for child in potStack.get_children():
		if not Rect2(Vector2.ZERO, potStack.size).encloses(Rect2(child.position, child.size)):
			unitInside = false
	_check(playerAmount.text == "30" and totalAmount.text == "30", "equal pile amounts update both indicators")
	_check(stack.get_global_rect() == stackRectBefore and playerStack.get_global_rect() == playerPileBefore and potStack.get_global_rect() == potPileBefore, "changing chip denominations does not move the chip layout")
	_check(playerStack.get_child_count() == 30 and potStack.get_child_count() == 30 and unitInside, "the maximum 30-chip unit stacks stay inside the 55px bounds")
	var chipScene = ChipScene.instantiate()
	_check(chipScene is TextureRect and chipScene.texture != null, "the reusable chip sprite scene loads its texture")
	chipScene.queue_free()
	stack.queue_free()
	await get_tree().process_frame


func _testPairAndTwoPairHighlights() -> void:
	print("\n--- Pair and two-pair selection/highlights ---")
	var poker = await _prepareShowdownPoker()
	var pairEval: Dictionary = poker.calculateHand(poker.hands["player2"] + poker.table.cards)
	_check(pairEval.rank == poker.RANK.TWO_OF_A_KIND, "Player 2's two-card pair is evaluated as one pair")
	poker._highlightWinningCards(["player2"])
	_check(poker.highlightedTableCardNames == ["Two of Hearts"], "only the shared card forming Player 2's pair is highlighted")
	var slotPath: String = Poker.TABLE_CARD_PATHS["card4"]
	poker._clearCardSlot(slotPath)
	var sevenHearts: Dictionary = _cardByName("Seven of Hearts")
	poker.table.cards[3] = sevenHearts
	_placeCard(poker, "Seven of Hearts", slotPath, false)
	var twoPairEval: Dictionary = poker.calculateHand(poker.hands["player2"] + poker.table.cards)
	_check(twoPairEval.rank == poker.RANK.TWO_PAIRS, "Player 2's pair plus a second shared pair is evaluated as two pairs")
	poker._highlightWinningCards(["player2"])
	_check(poker.highlightedTableCardNames.size() == 2 and poker.highlightedTableCardNames.has("Two of Hearts") and poker.highlightedTableCardNames.has("Seven of Hearts"), "both shared pair cards are highlighted without a kicker")
	_check(not poker.highlightedTableCardNames.has("Ten of Spades") and not poker.highlightedTableCardNames.has("Jack of Spades") and not poker.highlightedTableCardNames.has("Four of Clubs"), "unrelated shared cards and kickers are not highlighted")
	poker.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	Poker.resetForNewGame()
	Party.resetForNewGame()


func _testFoldLayout() -> void:
	print("\n--- Fold layout at 640x360 ---")
	Poker.resetForNewGame()
	Party.resetForNewGame()
	Party.money = 100
	var poker = PokerScene.instantiate()
	add_child(poker)
	await get_tree().process_frame
	await get_tree().process_frame
	poker.set_process(false)
	var fold: Button = poker.get_node("Table/TableGrid/HelpContainer/HBoxContainer/Fold")
	var help: MarginContainer = poker.get_node("Table/TableGrid/HelpContainer")
	var helpBox: HBoxContainer = poker.get_node("Table/TableGrid/HelpContainer/HBoxContainer")
	var foldRect: Rect2 = fold.get_global_rect()
	var helpRect: Rect2 = help.get_global_rect()
	var contentLeft: float = helpRect.position.x
	var contentBottom: float = helpRect.end.y - float(help.get_theme_constant("margin_bottom"))
	_check(get_viewport().get_visible_rect().size == Vector2(640, 360), "the layout is asserted at 640x360")
	_check(fold.get_parent() == helpBox and helpBox.get_child(0) == fold and fold.get_index() == 0, "Fold is the first child of HelpContainer/HBoxContainer")
	_check(helpBox.get_child_count() >= 4 and helpBox.get_child(1).name == "HelpSpacer" and helpBox.get_child(2).name == "Hands" and helpBox.get_child(3).name == "Help", "a spacer keeps Fold left and Hands/Help right")
	_check(helpRect.encloses(foldRect), "Fold's global rectangle is inside HelpContainer")
	_check(absf(foldRect.position.x - contentLeft) <= 0.5, "Fold touches HelpContainer's left content edge")
	_check(absf(foldRect.position.x - poker.get_node("Table/TableGrid/Player4").get_global_rect().position.x) <= 0.5, "Fold aligns to the bottom-right grid cell's left edge")
	var helpButton: Button = helpBox.get_child(3)
	var contentRight: float = helpRect.end.x - float(help.get_theme_constant("margin_right"))
	_check(absf(helpButton.get_global_rect().end.x - contentRight) <= 0.5, "Hands and Help align to the bottom-right grid cell's right edge")
	_check(absf(foldRect.end.y - contentBottom) <= 0.5, "Fold touches HelpContainer's bottom content edge")
	_check(not foldRect.intersects(poker.get_node("Table/TableGrid/Player3").get_global_rect()), "Fold does not intersect the upper grid quadrant")
	_check(not foldRect.intersects(poker.get_node("Table/TableGrid/TableContainer").get_global_rect()), "Fold does not intersect the central table cell")
	_check(not foldRect.intersects(poker.get_node("Table/TableGrid/Player1").get_global_rect()), "Fold does not intersect Player1's cell or controls")
	_check(not foldRect.intersects(poker.get_node("Table/TableGrid/Player1/Player1Container/VBoxContainer").get_global_rect()), "Fold does not overlap the Player1 action controls")
	var tableCards: Control = poker.get_node("Table/TableGrid/TableContainer/TableDataContainer/TableCardsContainer")
	var betsCenter: Control = poker.get_node("Table/TableGrid/TableContainer/TableDataContainer/TableBetsContainer/TableBetsCenterContainer")
	var player1: Control = poker.get_node("Table/TableGrid/Player1")
	poker.menuUI.hide()
	poker.tableData.show()
	await get_tree().process_frame
	var betsCenterRect: Rect2 = betsCenter.get_global_rect()
	var cardsBefore: Rect2 = tableCards.get_global_rect()
	var player1Before: Rect2 = player1.get_global_rect()
	_check(absf(betsCenterRect.size.y - 55.0) <= 0.5, "the table betting-content area is 55px tall")
	poker.chipStack.setBetAmount(30, 30)
	await get_tree().process_frame
	_check(tableCards.get_global_rect() == cardsBefore, "chip values do not move the shared-card row")
	_check(player1.get_global_rect() == player1Before and player1.get_global_rect().end.y <= get_viewport().get_visible_rect().size.y, "chip values do not push the bottom UI out of the viewport")
	_check(betsCenterRect.encloses(poker.chipStack.get_global_rect()), "the chip stack stays inside the 55px betting-content area")
	_check(poker.chipStack.get_global_rect().end.y <= cardsBefore.position.y - 20.0, "the 55px chip area keeps a clear gap above the shared cards")
	_check(poker.get_node("Table").theme != null, "the production UI theme is applied")
	for playerName in poker.players:
		poker.players[playerName].money = 100
	poker.buildTable()
	poker.handInProgress = true
	poker.handSettled = false
	poker.playerWalletBeforeHand = 100
	poker.gameActive = true
	poker.phase = "betting"
	poker.handContributionCaps = { "player1": 25, "player2": 25, "player3": 25, "player4": 25 }
	poker.resetTurnState()
	poker.playerOrder = ["player1", "player2", "player3", "player4"]
	poker.currentPlayer = poker.players["player1"]
	poker.changeUIDisabledState(false)
	var started := []
	poker.action_feedback_started.connect(func(playerName: String, actionName: String) -> void:
		started.append([playerName, actionName]))
	var tableBefore: Dictionary = poker.table.duplicate(true)
	var playersBefore: Dictionary = poker.players.duplicate(true)
	fold.pressed.emit()
	_check(started.size() == 1 and started[0] == ["player1", "Fold"], "activating Fold emits exactly one fold action")
	_check(poker.playersTurnState[poker.ACTION.FOLDED].has("player1"), "the Fold button folds Player1 once")
	_check(poker.table == tableBefore and poker.players == playersBefore, "folding does not mutate the pot or chip stacks")
	_check(poker.activeActionFeedback != null and poker.activeActionFeedback.actionName == "Fold", "folding shows the Fold action feedback")
	poker.gameActive = false
	poker.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	Poker.resetForNewGame()
	Party.resetForNewGame()


func _cardByName(cardName: String) -> Dictionary:
	for cardData in Poker.CARDS:
		if str(cardData.name) == cardName:
			return cardData.duplicate(true)
	return {}


func _placeCard(poker: Node, cardName: String, slotPath: String, faceDown: bool) -> Control:
	var slot = poker.get_node(slotPath)
	poker.createCard(_cardByName(cardName), slotPath, faceDown, slot.get_global_position())
	var cardNode = slot.get_child(slot.get_child_count() - 1)
	cardNode.show()
	cardNode.global_position = slot.get_global_position()
	return cardNode
