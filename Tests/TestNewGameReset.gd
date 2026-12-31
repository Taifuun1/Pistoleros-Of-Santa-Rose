extends Node

## Scene-run validation for the New Game reset coordinator: after a dirty run
## (purchases, reveals, quest progress, a started Trail, minigame/poker session
## state and an open modal), startNewGame() returns every domain to its canonical
## initial state, opens the tutorial's cutscene and finishes in its first
## Location. Run as TestNewGameReset.tscn.

const SceneManagerScene = preload("res://Nodes/Scene Manager/SceneManager.tscn")
const TestStorage = preload("res://Tests/Support/TestStorage.gd")

var failures := 0
var sceneManager: Node
var storage = null


func _ready() -> void:
	storage = TestStorage.new("TestNewGameReset")
	storage.configure(SaveGame)
	_check(storage.isIsolated(SaveGame), "new game reset uses the isolated test storage root")
	sceneManager = SceneManagerScene.instantiate()
	sceneManager.initialScene = ""
	# A scene-run test is not the live session, so Overworld save checkpoints
	# stay off: the Continue assertion below depends on this test's own file.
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
	print("--- Dirty every domain ---")
	var canonicalParty = load("res://Globals/Party.gd").new()
	var canonicalMoney := int(canonicalParty.money)
	canonicalParty.free()
	Party.money = 999
	Party.inventory = [
		{ "instanceId": "starter_paregoric", "definitionId": "paregoric", "itemType": "consumable", "quantity": 1 },
		{ "instanceId": "dirty_paregoric", "definitionId": "paregoric", "itemType": "consumable", "quantity": 2 },
	]
	Party.setInventoryManagementAllowed(true)
	for memberKey in ["Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"]:
		Party.recruitMember(memberKey)
	Party.formation = ["Manuel Cárdenas", "Gwyneth Remington", "Aiyana", "Morrison Branson"]
	Party.party["Gwyneth Remington"]["injuryDamage"] = 9
	Party.departMember("Gwyneth Remington")
	Party.party["Walker Langley"]["injuryDamage"] = 12
	Party.party["Walker Langley"]["equipment"]["duster"] = {
		"instanceId": "dirty_pattern_duster", "definitionId": "test_duster", "itemType": "equipment",
		"slot": "duster", "name": "Dirty Pattern Duster", "baseName": "Dirty Pattern Duster", "quantity": 1,
		"stats": { "cylinderIncrease": [1, 0, 1] },
	}
	# Dirty belt: the starter reservation is replaced by one on a dirty stack.
	Party.party["Walker Langley"]["beltReservations"] = [{ "instanceId": "dirty_paregoric", "combatId": "Paregoric", "quantity": 1 }]
	var questStarted: bool = Quests.startQuest("pistoleros_regroup")
	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	var dirtySupplyState: Dictionary = Supplies.importState({
		"formatVersion": 1,
		"trailDepartureId": int(Locations.trailDepartureId),
		"wagonDamageLevel": 2,
		"activeMeal": {
			"sourceId": "meal:new_game",
			"definitionId": "camp",
			"partyLevel": 2,
			"effects": { "mxHp": 4, "resistances.bleed": 0.2 },
			"targetMemberKeys": ["Walker Langley"],
			"remainingTiles": 70.0,
			"remainingShootouts": 3,
		},
		"activeLeisure": [{
			"sourceId": "leisure:new_game",
			"instanceId": "dirty_whiskey",
			"definitionId": "whiskey",
			"targetScope": "member",
			"member": "Walker Langley",
			"effects": { "sand": 2 },
			"cylinder": {},
			"cylinderResult": {},
			"remainingShootouts": 1,
		}],
		"progTravelRemainder": 7.5,
		"settledTriggerIds": ["prog:%d:0" % int(Locations.trailDepartureId)],
		"rollCounter": 3,
	})
	_check(bool(dirtySupplyState.get("success", false)), "Supply state is dirty before New Game: %s" % str(dirtySupplyState))
	var dirtyModifier: Dictionary = Party.applyEventTransaction({
		"money": 0, "items": [], "consume_resources": [],
		"modifiers": [{ "definition_id": "steady_hands", "scope": "party", "member": "", "remaining_shootouts": 2, "source_id": "test:new_game_dirty" }],
	})
	_check(bool(dirtyModifier.get("success", false)), "a journey modifier is dirty before New Game: %s" % str(dirtyModifier))
	TrailExpedition.startExpedition("bank_robbery", 91, ["ClearwaterGroveExpedition1", "ClearwaterGroveExpedition2"])
	TrailExpedition.recordLoot("bank_robbery", 4, "herb_gathering")
	QuestFund.addFromTrailLoot("bank_robbery", 12, "herb_gathering")
	Locations.minigamePoints["Mining"] = 42
	var stocked: Dictionary = Party.convertMinigameOutputs({
		"attempt_id": "new-game-resource-dirty",
		"source": "test.new_game",
		"outputs": [
			{ "definition_id": "rock", "quantity": 2 },
			{ "definition_id": "gold_nugget", "quantity": 1 },
		],
	})
	_check(bool(stocked.get("success", false)), "minigame resources are dirty before New Game: %s" % str(stocked))
	Overworld.setSpawn(Vector2i(3, 3), Vector2i(1, 1))
	Overworld.overworldActorIdCount = 5
	Cutscene.playedCutscenes["Finch Pond"] = true
	Cutscene.cutsceneName = "Changed"
	Discovery.importState({ "formatVersion": 1, "revealedIds": ["Snowline Cache"] })
	# One static generated session with discovery and depletion must reset too.
	GeneratedLocations.releaseAllStaticSessions()
	var dirtySession = GeneratedLocations.ensureStaticSession(
		"Clearwater Grove", "ClearwaterGrove", "Clearwater Grove", Vector2i(24, 48), Vector2i.ZERO)
	if dirtySession != null:
		dirtySession.sessionSeed = 918273
		dirtySession.setLayout([Vector2i(0, 0), Vector2i(1, 0)])
		GeneratedLocations.discover("Clearwater Grove", Vector2i(0, 0))
		GeneratedLocations.markHarvested("Clearwater Grove", "static:clearwater_grove|0,0|12,7")
	Poker.players["player2"].money = 1
	Poker.rotation = { "first_player": 2, "small_blind": 3, "big_blind": 0 }
	Poker.ai_reset_pending = true
	Poker.table_town_id = "Lazysprings"
	OverworldEvents.distance_since_last_event = 5.0

	_check(Party.money == 999, "money is dirty before New Game")
	_check(Party.getEventModifierSnapshot().size() == 1 and int(Party.exportState().nextEventModifierNumber) == 2, "journey modifiers are dirty before New Game")
	_check(Party.inventory.size() == 4 and Party.getBeltSnapshot("Walker Langley").entries[0].instanceId == "dirty_paregoric", "inventory and belts are dirty before New Game")
	_check(_partyResourceQuantity("rock") == 2 and _partyResourceQuantity("gold_nugget") == 1, "carried resources are dirty before New Game")
	_check(questStarted and Quests.hasActiveQuest(), "a quest is active before New Game")
	_check(Locations.isOnTrail() and Locations.trailDepartureId == 1, "a Trail is active before New Game")
	_check(TrailExpedition.hasExpedition() and QuestFund.getFund("bank_robbery") == 12, "the quest fund and expedition are dirty before New Game")
	_check(Discovery.exportState().revealedIds == ["Snowline Cache"], "a reveal exists before New Game")
	_check(int(Supplies.wagonDamageLevel) == 2 and not Supplies.activeMeal.is_empty() and Supplies.activeLeisure.size() == 1, "wagon, meal and Leisure state are dirty before New Game")
	_check(Party.getFightData("Walker Langley").stats.cylinderPatterns == [[1, 0, 1]], "a dirty equipment Cylinder pattern is projected before New Game")
	_check(!Party.party["Walker Langley"].stats.has("cylinderPatterns"), "member base stats are not mutated by pattern projection")

	# Enter the Overworld so the Journal can open, then open the modal.
	sceneManager.change_scene("overworld")
	_check(await _awaitSceneKey("overworld"), "the Overworld loads before New Game")
	await get_tree().process_frame
	sceneManager.journal.open()
	_check(sceneManager.journal.isOpen, "the Journal is open before New Game")
	var dirtyEvent = Events.catalog.getEvent("overworld", "wild_west", "rattlesnake")
	var eventStart: Dictionary = Events.start({
		"surface": "overworld", "event_id": "rattlesnake", "zone_id": "wild_west",
		"source_id": "test:new_game_reset", "origin": { "sceneKey": "overworld" },
		"definition": dirtyEvent, "runtime_context": {},
	})
	_check(bool(eventStart.get("success", false)) and Events.isActive(), "an active event session exists before New Game: %s" % str(eventStart))

	print("\n--- startNewGame resets every domain ---")
	sceneManager.startNewGame(777)
	# The event lifecycle is an ambient system that resumes with the Overworld,
	# so it is verified at the reset boundary before the scene runs frames.
	_check(OverworldEvents.distance_since_last_event == 0.0 and Events.getState() == EventSession.IDLE and !OverworldEvents.event_active, "New Game clears the event lifecycle")
	_check(Party.getEventModifierSnapshot().is_empty() and int(Party.exportState().nextEventModifierNumber) == 1, "New Game clears journey modifiers and restores their counter")
	# Finch Pond's trigger fires as soon as the tutorial player spawns, so the
	# cleared flag is verified at the reset boundary too.
	_check(!Cutscene.playedCutscenes["Finch Pond"] and Cutscene.cutsceneName == "Finch Pond", "New Game clears cutscene flags and restores the selector")
	_check(await _awaitSceneKey("cutscene"), "New Game opens the opening cutscene directly")
	_check(!Quests.hasActiveQuest(), "New Game clears quest progress before the opening cutscene")
	_check(await _finishCurrentCutscene(), "the opening cutscene finishes")
	_check(await _awaitSceneKey("location"), "the opening cutscene returns to the tutorial's first Location")
	_check(!sceneManager.journal.isOpen, "New Game closes modals")
	_check(!sceneManager.hasPendingShootout() and Shootout.pendingRequest == null, "New Game clears encounter context")
	_check(Locations.currentQuest == "Pistoleros Regroup", "New Game selects the tutorial quest for Location loading")
	_check(typeof(Locations.currentLocation) == TYPE_DICTIONARY and str(Locations.currentLocation.get("location", "")) == "Finch Pond", "New Game starts inside Finch Pond")
	_check(typeof(Locations.currentLocation) == TYPE_DICTIONARY and Vector2i(Locations.currentLocation.get("playerPosition", Vector2i.ZERO)) == Vector2i(275, 475), "New Game spawns the tutorial player at the authored position")
	_check(sceneManager.get_current_scene().get_node_or_null("FinchPond") != null, "the generic Location wrapper loaded Finch Pond")

	_check(Party.money == canonicalMoney, "New Game resets money to the canonical starter amount")
	_check(Party.inventory.size() == 1 and Party.inventory[0].instanceId == "starter_paregoric", "New Game restores the starter carried stack")
	_check(int(Party.party["Walker Langley"]["injuryDamage"]) == 0, "New Game clears injuries")
	_check(Party.formation == ["Walker Langley", null, null, null], "New Game restores the starter-only formation")
	_check(Party.exportState().departedMembers.is_empty(), "New Game clears the archived member store")
	var freshFightData: Dictionary = Party.getFightData("Walker Langley")
	_check(freshFightData.stats.cylinderPatterns == [], "New Game leaves no lingering projected Cylinder patterns")
	_check(!freshFightData.stats.has("cylinderIncrease"), "New Game projects no legacy scalar Cylinder stat")
	var belt: Dictionary = Party.getBeltSnapshot("Walker Langley")
	_check(belt.used == 1 and belt.entries[0].instanceId == "starter_paregoric", "New Game restores the starter belt reservation")

	_check(Locations.minigamePoints["Mining"] == 0, "New Game resets minigame session score")
	_check(Locations.get("collectedPanningMaterials") == null, "the legacy panning stock is not restored")
	_check(_partyResourceQuantity("rock") == 0 and _partyResourceQuantity("gold_nugget") == 0, "New Game restores no carried resource stock")
	_check(!Locations.isOnTrail() and Locations.trailDepartureId == 0 and Locations.getLastTownId() == "", "New Game resets the Trail state")
	_check(int(Supplies.wagonDamageLevel) == 0 and Supplies.activeMeal.is_empty() and Supplies.activeLeisure.is_empty(), "New Game clears wagon damage, active meal and Leisure modifiers")
	_check(int(Supplies.trailDepartureId) == 0 and is_equal_approx(float(Supplies.progTravelRemainder), 0.0) and Supplies.settledTriggerIds.is_empty() and int(Supplies.rollCounter) == 0, "New Game clears Supply cadence, settled triggers and roll counter")
	_check(!TrailExpedition.hasExpedition(), "New Game clears the active Trail expedition")
	_check(QuestFund.getFund("bank_robbery") == 0, "New Game clears quest funds")

	_check(Overworld.spawnChunk == Vector2i(8, 12) and Overworld.spawnTile == Vector2i(40, 38), "New Game resets the Overworld entry anchor")
	_check(Overworld.overworldActorIdCount == 0, "New Game resets Overworld id counters")
	_check(!Cutscene.playedCutscenes.has("Missing Cutscene"), "New Game restores only authored cutscene keys")
	_check(Discovery.exportState().revealedIds.is_empty(), "New Game clears discovery reveals")
	_check(GeneratedLocations.exportState().sessions.is_empty(), "New Game clears static generated sessions")
	_check(Poker.players["player2"].money == Poker.DEFAULT_PLAYER_MONEY, "New Game restores the poker AI roster")
	_check(Poker.rotation == Poker.DEFAULT_ROTATION and !Poker.ai_reset_pending and Poker.table_town_id.is_empty(), "New Game resets the poker rotation and pending table state")
	_check(!NewGameCoordinator.DOMAIN_ORDER.has("PokerMoney"), "the New Game coordinator no longer lists PokerMoney")
	_check(Vendors.baseSeed == 777, "New Game applies the requested vendor seed")
	_check(Locations.generationSeedOverride == 777, "New Game applies the requested generation seed override")
	var probe = load("res://Globals/Locations.gd").new()
	probe.resetForNewGame(777)
	var seededFirst: int = probe.rollGenerationSeed("probe_scope")
	probe.resetForNewGame(777)
	var seededRepeat: int = probe.rollGenerationSeed("probe_scope")
	probe.resetForNewGame(778)
	var seededOther: int = probe.rollGenerationSeed("probe_scope")
	probe.resetForNewGame()
	var freshFirst: int = probe.rollGenerationSeed("probe_scope")
	var freshSecond: int = probe.rollGenerationSeed("probe_scope")
	probe.free()
	_check(
		seededFirst >= 0 and seededFirst == seededRepeat and seededOther != seededFirst,
		"a seed override makes generation rolls repeatable while another seed changes them"
	)
	_check(
		freshFirst >= 0 and freshSecond >= 0 and freshFirst != freshSecond,
		"unseeded generation rolls vary between departures"
	)

	# The Main Menu is the production entry point for the same reset path.
	print("\n--- MainMenu New Game routes through the coordinator ---")
	SaveGame.deleteSave()
	Party.money = 321
	var mainMenu = load("res://UI/Main Menu/MainMenu.tscn").instantiate()
	add_child(mainMenu)
	_check(mainMenu.get_node("CenterContainer/VBoxContainer/Continue").disabled, "Continue stays disabled without a save")
	mainMenu._on_new_game_pressed()
	_check(await _awaitSceneKey("cutscene"), "MainMenu New Game opens the opening cutscene")
	_check(await _finishCurrentCutscene(), "MainMenu New Game finishes the opening cutscene")
	_check(await _awaitSceneKey("location"), "MainMenu New Game opens the tutorial's first Location")
	_check(Locations.currentQuest == "Pistoleros Regroup" and str(Locations.currentLocation.get("location", "")) == "Finch Pond", "MainMenu New Game enters Finch Pond")
	_check(Party.money == canonicalMoney, "MainMenu New Game restores Party state to the canonical starter amount")
	mainMenu.queue_free()


func _partyResourceQuantity(definitionId: String) -> int:
	return Party.getResourceQuantity(definitionId)


func _finishCurrentCutscene() -> bool:
	var root = sceneManager.get_current_scene()
	if root == null or sceneManager.currentSceneKey != "cutscene":
		return false
	root.set_process(false)
	for _index in 900:
		if !is_instance_valid(root) or sceneManager.currentSceneKey != "cutscene":
			return true
		if bool(root.narrativeCommitted):
			return true
		root.advanceScene()
		await get_tree().process_frame
	return false


func _awaitSceneKey(sceneKey: String, maxFrames := 900) -> bool:
	for _index in maxFrames:
		if sceneManager.currentSceneKey == sceneKey and !sceneManager.transitioning:
			return true
		await get_tree().process_frame
	return false


func _cleanup() -> void:
	Quests.resetForNewGame()
	Locations.resetForNewGame()
	Overworld.resetForNewGame()
	Party.resetForNewGame()
	OverworldEvents.resetEventState()
	if is_instance_valid(sceneManager):
		var manager = sceneManager
		manager.queue_free()
		if manager.is_inside_tree():
			await manager.tree_exited
	await get_tree().process_frame
	var music = get_node_or_null("/root/MusicPlayer")
	if music != null and music.has_method("shutdown"):
		music.shutdown()
	if Overworld._coordinates != null:
		Overworld._coordinates.dispose()
		Overworld._coordinates = null
	await get_tree().process_frame
	await get_tree().create_timer(0.1).timeout
	storage.cleanup()


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
