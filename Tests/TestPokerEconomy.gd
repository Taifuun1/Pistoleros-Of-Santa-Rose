extends Node

## Scene-run validation for the production Poker entrance/return, Party wallet
## settlement, cancellation, bust, transfer and persistence.
## Run as TestPokerEconomy.tscn.

const SceneManagerScene = preload("res://Nodes/Scene Manager/SceneManager.tscn")
const PokerScene = preload("res://Minigames/Poker/Poker.tscn")
const POKER_SAVE_PATH := "user://poker_economy_test.json"

var failures := 0
var sceneManager: Node


func _ready() -> void:
	sceneManager = SceneManagerScene.instantiate()
	sceneManager.initialScene = ""
	sceneManager.autosaveEnabled = false
	get_tree().root.add_child.call_deferred(sceneManager)
	await get_tree().process_frame
	await get_tree().process_frame
	await _run()
	await _cleanup()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _run() -> void:
	_testPartyTransfer()
	await _testProductionEntryAndReturn()
	await _testSettlementCancellationAndBust()
	_testPersistence()


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)


func _actionEvent(action: String) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	return event


func _physicsFrames(count: int) -> void:
	for _index in count:
		await get_tree().physics_frame


func _awaitSceneKey(sceneKey: String, maxFrames := 1800) -> bool:
	for _index in maxFrames:
		if sceneManager.currentSceneKey == sceneKey and !sceneManager.transitioning:
			return true
		await get_tree().process_frame
	return false


func _newStandalonePoker(townId := "Lazysprings") -> Node:
	Poker.resetForNewGame()
	var poker = PokerScene.instantiate()
	poker.initScene({ "town_id": townId })
	add_child(poker)
	await get_tree().process_frame
	return poker


func _testPartyTransfer() -> void:
	print("\n--- Signed Party transfer ---")
	Party.resetForNewGame()
	Party.money = 100
	var changes := [0]
	var onChanged := func() -> void: changes[0] += 1
	Party.moneyChanged.connect(onChanged)
	var gained: Dictionary = Party.transferMoney(25)
	_check(bool(gained.get("success", false)) and Party.money == 125 and int(gained.get("delta", 0)) == 25, "a positive transfer raises Party money")
	Party.transferMoney(0)
	_check(changes[0] == 1, "a zero transfer emits no money change")
	var lost: Dictionary = Party.transferMoney(-500)
	_check(bool(lost.get("success", false)) and Party.money == 0 and int(lost.get("delta", -1)) == -125, "a negative transfer floors at zero")
	_check(changes[0] == 2, "a changed transfer emits moneyChanged once")
	var invalid: Dictionary = Party.transferMoney("5")
	_check(!bool(invalid.get("success", true)) and Party.money == 0 and changes[0] == 2, "a non-integer transfer is rejected without mutation")
	Party.moneyChanged.disconnect(onChanged)


func _testProductionEntryAndReturn() -> void:
	print("\n--- Production saloon entry and exact return ---")
	Poker.resetForNewGame()
	Party.resetForNewGame()
	Locations.resetForNewGame()
	Quests.resetForNewGame()
	Party.money = 100
	sceneManager.change_scene("pregenerated_location", { "location": "Lazysprings Saloon", "playerPosition": Vector2(320, 330) })
	_check(await _awaitSceneKey("pregenerated_location"), "the saloon loads as a pregenerated Location")
	var saloon = sceneManager.get_current_scene()
	var table = saloon.get_node_or_null("Poker Table")
	_check(table != null and str(table.town_id) == "Lazysprings", "the saloon has the production Poker table")
	var player = saloon.get_node_or_null("PlayerActor")
	if player == null:
		player = saloon.get_node_or_null("Entities/Actors/PlayerActor")
	_check(player != null and table != null, "the saloon has the player and Poker table")
	if player == null or table == null:
		return
	var originPosition: Vector2 = table.global_position + Vector2(0, 12)
	player.global_position = originPosition
	await _physicsFrames(6)
	var director = saloon.get_node_or_null("InteractionDirector")
	_check(director != null and director.getBestTarget() == table, "the Poker table is the closest interaction target")
	if director != null:
		_check(director.iconAnchor.visible and director.iconAnchor.global_position.x == player.global_position.x and director.iconAnchor.global_position.y < player.global_position.y, "the Poker table floats the interact icon above the player")
		director._unhandled_input(_actionEvent("INTERACT"))
	_check(await _awaitSceneKey("poker"), "using the table opens the production Poker scene")
	var poker = sceneManager.get_current_scene()
	_check(sceneManager.currentSceneKey == "poker" and poker != null, "the production Poker scene is current")
	if poker == null:
		return
	_check(poker.tableTownId == "Lazysprings" and poker.cardBackTexture != null and poker.cardBackTexture.resource_path == "res://Assets/Cards/CardBackRed.png", "the table resolves the Lazysprings card back")
	_check(int(poker.players["player1"].money) == 100 and int(Party.money) == 100, "the table wallet seeds from Party money")
	_check(not poker.dealButton.disabled and not sceneManager.canOpenJournal(), "the table is playable and blocks the Journal")
	var aiBefore: Dictionary = Poker.players["player2"].duplicate(true)
	var rotationBefore: Dictionary = Poker.rotation.duplicate(true)
	poker.buildTable()
	poker.handInProgress = true
	poker.handSettled = false
	poker.playerWalletBeforeHand = 100
	poker.gameActive = true
	poker.players["player1"].money = 90
	poker.players["player2"].money = 96
	poker.table["player1"] = 10
	poker.table["player2"] = 4
	poker.table["highestBet"] = 10
	poker.leaveGame()
	_check(await _awaitSceneKey("pregenerated_location"), "Leave restores the saloon")
	var returned = sceneManager.get_current_scene()
	var returnedPlayer = returned.get_node_or_null("PlayerActor") if returned != null else null
	if returnedPlayer == null and returned != null:
		returnedPlayer = returned.get_node_or_null("Entities/Actors/PlayerActor")
	_check(returned != null and returned.scene_file_path.ends_with("Lazysprings Saloon.tscn"), "the exact saloon Location is restored")
	_check(returnedPlayer != null and returnedPlayer.global_position.distance_to(originPosition) <= 0.5, "the player returns to the exact table interaction position")
	_check(int(Party.money) == 100, "cancelling mid-hand leaves Party money unchanged")
	_check(Poker.players["player2"] == aiBefore and Poker.rotation == rotationBefore, "cancelling mid-hand refunds AI and advances no rotation")
	_check(sceneManager._pokerReturnContext.is_empty() and !sceneManager.closePoker(), "the Poker return context is consumed once")


func _testSettlementCancellationAndBust() -> void:
	print("\n--- Settlement, cancellation and bust ---")
	Party.resetForNewGame()
	Party.money = 100
	var poker = await _newStandalonePoker("Lazysprings")
	poker.buildTable()
	poker.tableTownId = "Lazysprings"
	poker.handInProgress = true
	poker.handSettled = false
	poker.playerWalletBeforeHand = 100
	poker.players["player1"].money = 90
	poker.players["player2"].money = 70
	poker.table["player1"] = 10
	poker.table["player2"] = 30
	poker.dealWinnings(["player1"])
	var changes := [0]
	var onChanged := func() -> void: changes[0] += 1
	Party.moneyChanged.connect(onChanged)
	var won: Dictionary = poker.settleHand()
	Party.moneyChanged.disconnect(onChanged)
	_check(bool(won.get("success", false)) and int(won.get("delta", 0)) == 30 and int(Party.money) == 130, "a won hand transfers the exact positive delta to Party money")
	_check(changes[0] == 1, "one settled hand emits one money change")
	_check(int(Poker.players["player2"].money) == 70, "the settled AI wallet persists in Poker")
	_check(Poker.rotation == { "first_player": 1, "small_blind": 2, "big_blind": 3 }, "the settled hand advances the table rotation")
	var duplicate: Dictionary = poker.settleHand()
	_check(!bool(duplicate.get("success", true)) and int(Party.money) == 130, "a settled hand cannot pay twice")
	poker.queue_free()
	await get_tree().process_frame

	Party.resetForNewGame()
	Party.money = 100
	poker = await _newStandalonePoker("Lazysprings")
	poker.buildTable()
	poker.handInProgress = true
	poker.handSettled = false
	poker.playerWalletBeforeHand = 100
	poker.players["player1"].money = 70
	var lost: Dictionary = poker.settleHand()
	_check(bool(lost.get("success", false)) and int(lost.get("delta", 0)) == -30 and int(Party.money) == 70, "a lost hand transfers the exact negative delta to Party money")
	poker.queue_free()
	await get_tree().process_frame

	Party.resetForNewGame()
	Party.money = 100
	poker = await _newStandalonePoker("Lazysprings")
	poker.buildTable()
	poker.handInProgress = true
	poker.handSettled = false
	poker.playerWalletBeforeHand = 100
	poker.players["player1"].money = 90
	poker.players["player2"].money = 96
	poker.table["player1"] = 10
	poker.table["player2"] = 4
	var rotationBefore: Dictionary = Poker.rotation.duplicate(true)
	poker.cancelUnsettledHand()
	_check(int(poker.players["player1"].money) == 100 and int(poker.players["player2"].money) == 100, "cancelling refunds every participant's contribution to their wallet")
	_check(int(poker.table["player1"]) == 0 and int(poker.table["player2"]) == 0, "cancelling clears the unsettled pot")
	_check(int(Party.money) == 100 and int(Poker.players["player2"].money) == 100 and Poker.rotation == rotationBefore, "cancelling applies no Party delta, AI write or rotation advance")
	poker.queue_free()
	await get_tree().process_frame

	Party.resetForNewGame()
	Party.money = 20
	poker = await _newStandalonePoker("Lazysprings")
	poker.buildTable()
	poker.handInProgress = true
	poker.handSettled = false
	poker.playerWalletBeforeHand = 20
	poker.players["player1"].money = 0
	var busted: Dictionary = poker.settleHand()
	_check(bool(busted.get("success", false)) and int(busted.get("delta", 0)) == -20 and int(Party.money) == 0, "a busted player settles to a zero Party wallet")
	poker.updatePlayers()
	_check(!poker.players.has("player1"), "a busted player leaves the active table seats")
	poker.gameOver()
	_check(poker.dealButton.disabled and int(Party.money) >= 0, "a busted player cannot deal and never goes negative")
	poker.queue_free()
	await get_tree().process_frame


func _testPersistence() -> void:
	print("\n--- Poker persistence ---")
	var previousPath: String = SaveGame.savePath
	var previousSlot: String = SaveGame.activeSlot
	SaveGame.activeSlot = ""
	SaveGame.savePath = POKER_SAVE_PATH
	SaveGame.deleteSave()
	Party.resetForNewGame()
	Poker.resetForNewGame()
	Locations.resetForNewGame()
	Quests.resetForNewGame()
	Locations.captureResumeCheckpoint("overworld")
	Party.money = 123
	Poker.players["player2"]["money"] = 73
	Poker.players["player3"]["money"] = 0
	Poker.rotation = { "first_player": 1, "small_blind": 2, "big_blind": 3 }
	Poker.ai_reset_pending = true
	Poker.table_town_id = "Lazysprings"
	var saved: Dictionary = SaveGame.save()
	_check(bool(saved.get("success", false)), "a settled Poker session saves: %s" % str(saved))
	var payload: Dictionary = SaveGame.exportPayload()
	_check(!payload.poker.has("cards") and !payload.poker.has("highestBet") and !payload.poker.has("activeHand"), "the Poker snapshot excludes active hand state")
	_check(payload.poker.players.has("player2") and !payload.poker.players.has("player1"), "the Poker snapshot carries only AI seats")
	Poker.players["player2"]["money"] = 1
	Poker.players["player3"]["money"] = 100
	Poker.rotation = Poker.DEFAULT_ROTATION.duplicate(true)
	Poker.ai_reset_pending = false
	Poker.table_town_id = ""
	Party.money = 1
	var restored: Dictionary = SaveGame.loadSave()
	_check(bool(restored.get("success", false)), "the saved Poker session restores: %s" % str(restored))
	_check(int(Poker.players["player2"]["money"]) == 73 and int(Poker.players["player3"]["money"]) == 0, "settled AI stacks survive a save and restore")
	_check(Poker.rotation == { "first_player": 1, "small_blind": 2, "big_blind": 3 }, "the settled rotation survives a save and restore")
	_check(Poker.ai_reset_pending and Poker.table_town_id == "Lazysprings", "the pending AI reset survives a save and restore")
	_check(int(Party.money) == 123, "Party money survives the Poker save and restore")
	Poker.resetForNewGame()
	Locations.resetForNewGame()
	SaveGame.savePath = POKER_SAVE_PATH
	SaveGame.activeSlot = ""
	SaveGame.deleteSave()
	SaveGame.savePath = previousPath
	SaveGame.activeSlot = previousSlot


func _cleanup() -> void:
	SaveGame.savePath = POKER_SAVE_PATH
	SaveGame.activeSlot = ""
	SaveGame.deleteSave()
	SaveGame.savePath = SaveGame.DEFAULT_SAVE_PATH
	Poker.resetForNewGame()
	Party.resetForNewGame()
	Locations.resetForNewGame()
	Quests.resetForNewGame()
	if is_instance_valid(sceneManager):
		var manager = sceneManager
		manager.queue_free()
		if manager.is_inside_tree():
			await manager.tree_exited
	await get_tree().process_frame
	var music = get_node_or_null("/root/MusicPlayer")
	if music != null and music.has_method("shutdown"):
		music.shutdown()
	await get_tree().process_frame
	await get_tree().create_timer(0.1).timeout