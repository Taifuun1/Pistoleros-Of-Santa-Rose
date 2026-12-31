extends Node

## Real application-restart proof for the disk save service: this process plays
## a session, saves through the production checkpoint, then spawns a second
## Godot process that loads the file and verifies every restored domain
## (Tests/SaveRestartVerify.gd). It then exercises the production Continue route
## and proves New Game stays independent of the stored save.
## Run as TestSaveRestart.tscn.

const SceneManagerScene = preload("res://Nodes/Scene Manager/SceneManager.tscn")
const OverworldCoordinatesScript = preload("res://Overworld/OverworldCoordinates.gd")
const ItemGenerationScript = preload("res://Globals/ItemGeneration.gd")
const ClearwaterGroveExpeditionPlanScript = preload("res://Data/Location Generation/ClearwaterGroveExpeditionPlan.gd")
const ClearwaterScene = preload("res://Location/Location Generation/Clearwater Grove/ClearwaterGrove.tscn")
const Characterization = preload("res://Location/Location Generation/Test/GenerationCharacterization.gd")
const PanningScene = preload("res://Minigames/Gold Rush/Panning.tscn")
const TestStorage = preload("res://Tests/Support/TestStorage.gd")

const VERIFY_SCENE := "res://Tests/SaveRestartVerify.tscn"
const QUEST_ID := "pistoleros_regroup"
const GENERAL_STORE := "lazysprings_general"
const MEMBER_ORDER := ["Walker Langley", "Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"]
const TEST_VENDOR_SEED := 5123
const EXPECTED_MONEY := 640
const EXPECTED_REVEAL := "Snowline Cache"
const EXPECTED_SESSION_SEED := 864209
const EXPECTED_HARVEST := "static:clearwater_grove|0,0|12,7"
const EXPECTED_GENERATED_CHUNK := Vector2i(1, 0)
const EXPECTED_RECRUITS := ["Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"]
const EXPECTED_POKER_PLAYER2 := 84
const EXPECTED_POKER_ROTATION := "1,2,3"
const EXPECTED_RESOURCE_COUNTS := {
	"rock": 0,
	"soil": 0,
	"gold_nugget": 1,
	"tiny_gold_nugget": 1,
	"sapphire": 1,
	"emerald": 1,
	"rose_quartz": 1,
}
const VERIFY_TIMEOUT_SECONDS := 240.0

var failures := 0
var sceneManager: Node
var expectedObjective := ""
var expectedPosition := Vector2.ZERO
var storage = null


func _ready() -> void:
	storage = TestStorage.new("TestSaveRestart")
	storage.configure(SaveGame)
	_check(storage.isIsolated(SaveGame), "save restart uses the isolated test storage root")
	# A deterministic vendor seed makes the verified payload reproducible.
	Vendors.baseSeed = TEST_VENDOR_SEED
	sceneManager = SceneManagerScene.instantiate()
	sceneManager.initialScene = ""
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
	print("--- No save yet: Continue stays unavailable ---")
	SaveGame.deleteSave()
	sceneManager.change_scene("main_menu")
	_check(await _awaitSceneKey("main_menu"), "the Main Menu loads")
	var menu = sceneManager.get_current_scene()
	_check(menu != null and menu.has_method("hasValidSave"), "the Main Menu is the production instance")
	_check(_continueButton(menu).disabled, "Continue is disabled without a save")

	print("\n--- Play a session and save it ---")
	await _playSession()
	sceneManager.change_scene("overworld")
	_check(await _awaitSceneKey("overworld"), "the Overworld loads")
	_check(SaveGame.hasValidSave(), "entering the Overworld writes a checkpoint save")
	var player = sceneManager.get_current_scene().get_node_or_null("Actors/PlayerOverworldActor")
	_check(player != null, "the Overworld player exists")
	var anchor: Vector2 = Overworld.getOverworldMapPosition().world_position
	expectedPosition = anchor + Vector2(0.5, 0.25)
	player.global_position = expectedPosition
	_check(Overworld.getOverworldMapPosition().world_position == expectedPosition, "the live provider reports the walked position")
	_check(SaveGame.save().success, "the walked position saves")
	var stored: Dictionary = SaveGame.readPayload()
	_check(stored.success, "the written file reads back as valid")
	_check(_payloadPosition(stored.payload) == expectedPosition, "the stored payload holds the exact position")
	_check(int(stored.payload.party.money) == EXPECTED_MONEY, "the stored payload holds the session money")

	print("\n--- A fresh process restores the file ---")
	var exitCode: int = await _runVerifyProcess()
	_check(exitCode == 0, "the verifying process restored every domain (exit code %d)" % exitCode)

	print("\n--- Continue restores the stored session ---")
	# Exactness is checked at the provider before any scene consumes the payload.
	_check(SaveGame.loadSave().success, "the live session can restore the save directly")
	_check(Overworld.getOverworldMapPosition().world_position == expectedPosition, "the restored provider position is exact")
	_check(int(SaveGame.readPayload().payload.party.money) == EXPECTED_MONEY, "the stored save is still the played session")

	# Leaving the Overworld records the played session through the production
	# checkpoint; only then is the in-memory session dirtied, so Continue proves
	# the restore rather than re-reading live state.
	sceneManager.change_scene("main_menu")
	_check(await _awaitSceneKey("main_menu"), "the Main Menu reloads")
	_check(int(SaveGame.readPayload().payload.party.money) == EXPECTED_MONEY, "the checkpoint keeps the played session")
	Party.money = 1
	Quests.resetForNewGame()
	Locations.resetForNewGame()
	Cutscene.resetForNewGame()
	Discovery.resetForNewGame()
	Overworld.resetForNewGame()
	menu = sceneManager.get_current_scene()
	_check(!_continueButton(menu).disabled, "Continue is enabled by a valid save")
	menu._on_continue_pressed()
	_check(await _awaitSceneKey("overworld"), "Continue resumes on the Overworld")
	_check(Party.money == EXPECTED_MONEY, "Continue restores the played money")
	_check(Party.party.size() == 4 and Party.isRecruited("Aiyana") and !Party.isRecruited("Gwyneth Remington"), "Continue restores the available roster and departed member split")
	_check(Party.formation == ["Manuel Cárdenas", "Morrison Branson", "Walker Langley", "Aiyana"], "Continue restores the custom formation and column order")
	_check(Quests.getCurrentObjectiveId(QUEST_ID) == expectedObjective, "Continue restores the quest objective")
	_check(Locations.isOnTrail() and Locations.trailDepartureId == 1, "Continue restores the active Trail")
	_check(Locations.getLastTownId() == "Lazysprings", "Continue restores the last resupply Town")
	_check(Discovery.isRevealed(EXPECTED_REVEAL), "Continue restores the map reveal")
	var restoredPlayer = sceneManager.get_current_scene().get_node_or_null("Actors/PlayerOverworldActor")
	var coordinates := OverworldCoordinatesScript.makeHeadless()
	var expectedCell: Dictionary = coordinates.cellToChunkTile(coordinates.worldToCell(expectedPosition))
	_check(restoredPlayer != null, "the resumed Overworld has a player")
	if restoredPlayer != null:
		# Scene re-entry is cell-accurate by the shared coordinate contract; the
		# exact position lives in the provider above.
		_check(coordinates.cellToChunkTile(coordinates.worldToCell(restoredPlayer.global_position)) == expectedCell, "the resumed player stands on the restored position's cell")
	coordinates.dispose()

	print("\n--- A slot selection survives a restart ---")
	# The played session is live after Continue: store it in slot A, then a
	# different session in slot B, and prove both that a fresh process restores
	# through the slot index and that the untouched sibling keeps its own session.
	# The resumed Overworld re-anchors the provider position, so the child args
	# describe the session as slot A actually stores it.
	expectedPosition = Overworld.getOverworldMapPosition().world_position
	_check(bool(SaveGame.createSlot("run a").get("success", false)), "slot A is created for the played session")
	_check(bool(SaveGame.save().get("success", false)), "slot A stores the played session")
	Party.money = 111
	_check(bool(SaveGame.createSlot("run b").get("success", false)), "slot B is created")
	_check(bool(SaveGame.save().get("success", false)), "slot B stores the dirtied session")
	_check(bool(SaveGame.selectSlot("run a").get("success", false)), "slot A is selected again")
	var slotExitCode: int = await _runVerifyProcess()
	_check(slotExitCode == 0, "a fresh process restored slot A through the slot index (exit code %d)" % slotExitCode)
	_check(bool(SaveGame.selectSlot("run b").get("success", false)), "slot B is selected in this process")
	_check(bool(SaveGame.loadSave().get("success", false)), "slot B restores its own session")
	_check(Party.money == 111, "slot B was untouched by the slot A restore")
	SaveGame.deleteSlot("run a")
	SaveGame.deleteSlot("run b")
	SaveGame.deleteSlot("slot1")

	print("\n--- A generated resume survives a restart ---")
	# The generated session is live from the played session; capture a generated
	# resume in its own slot so a fresh process can verify the resume context.
	Party.money = EXPECTED_MONEY
	Locations.currentLocation = "Clearwater Grove"
	Locations.currentQuest = QUEST_ID
	_check(Locations.captureResumeCheckpoint("wfc_location", Vector2(300, 200)), "a generated resume is captured")
	_check(bool(SaveGame.createSlot("generated").get("success", false)), "a slot stores the generated resume")
	_check(bool(SaveGame.save().get("success", false)), "the generated resume session saves")
	var generatedExitCode: int = await _runVerifyProcess(true)
	_check(generatedExitCode == 0, "a fresh process restores the generated resume (exit code %d)" % generatedExitCode)
	SaveGame.deleteSlot("generated")

	print("\n--- An expedition resume loads the shared scene in a fresh process ---")
	var expeditionSeed := 918273
	var expeditionDescriptors: Array = ClearwaterGroveExpeditionPlanScript.buildDescriptors(expeditionSeed)
	var expeditionStarted: Dictionary = TrailExpedition.startExpedition("bank_robbery", expeditionSeed, expeditionDescriptors)
	_check(bool(expeditionStarted.get("success", false)), "an expedition is active for the resume restart")
	if bool(expeditionStarted.get("success", false)):
		var expeditionDescriptor: Dictionary = expeditionDescriptors[0]
		var expeditionLocationId := str(expeditionDescriptor.location_id)
		var expeditionSession = TrailExpedition.getSession(expeditionLocationId)
		_check(expeditionSession != null, "the expedition owns its generated session")
		if expeditionSession != null:
			var expeditionChunk: Vector2i = expeditionSession.currentChunk
			var expeditionSource := "%s|%s|3,4" % [
				str(expeditionSession.instanceId),
				GeneratedLocationSession.cellKey(expeditionChunk),
			]
			expeditionSession.discover(expeditionChunk)
			_check(expeditionSession.markHarvested(expeditionSource), "the expedition resume records source depletion")
			Locations.enterNonTownLocation(expeditionLocationId)
			_check(Locations.captureResumeCheckpoint("wfc_location", Vector2(300, 200)), "the expedition resume captures its runtime context")
			_check(bool(SaveGame.createSlot("expedition-resume").get("success", false)), "a slot stores the expedition resume")
			_check(bool(SaveGame.save().get("success", false)), "the expedition resume saves")
			var expeditionExitCode: int = await _runVerifyProcess(false, {
				"location_id": expeditionLocationId,
				"session_id": str(expeditionSession.instanceId),
				"chunk": expeditionChunk,
				"harvested": expeditionSource,
			})
			_check(expeditionExitCode == 0, "a fresh process loads the expedition scene and restores its session (exit code %d)" % expeditionExitCode)
	SaveGame.deleteSlot("expedition-resume")

	print("\n--- New Game stays independent of the stored save ---")
	# Drop the stale active save too: New Game's tutorial start writes no
	# checkpoint, so the assertion below is about this test's own file state.
	SaveGame.deleteSave()
	sceneManager.startNewGame(TEST_VENDOR_SEED)
	_check(await _awaitSceneKey("cutscene"), "New Game opens the opening cutscene")
	_check(Party.money != EXPECTED_MONEY, "New Game starts from the canonical Party state")
	_check(!Party.isRecruited("Aiyana"), "New Game drops the recruited roster")
	_check(!Quests.hasActiveQuest(), "New Game starts with no quest progress")
	_check(!Locations.isOnTrail(), "New Game starts Off Trail")
	_check(Overworld.spawnChunk == Overworld.DEFAULT_SPAWN_CHUNK and Overworld.spawnTile == Overworld.DEFAULT_SPAWN_TILE, "New Game restores the default Overworld anchor")
	# The initial tutorial checkpoint is written before the opening cutscene when
	# no stored session exists, so quitting before the first completed beat still
	# leaves a resumable Finch Pond start.
	_check(SaveGame.hasValidSave(), "the tutorial start writes an initial checkpoint")
	var newGameResume: Dictionary = Locations.getResumeContext()
	_check(str(newGameResume.get("sceneKey", "")) == "location", "the initial checkpoint is a Location resume")
	_check(str(newGameResume.get("context", {}).get("location", {}).get("location", "")) == "Finch Pond", "the initial checkpoint records Finch Pond")
	SaveGame.deleteSlot("slot1")


## The played session the second process verifies: a Town resupply purchase, a
## belt reservation, an explicit Trail start, quest progress, a reveal and a
## played cutscene flag.
func _playSession() -> void:
	Party.setInventoryManagementAllowed(true)
	Party.money = EXPECTED_MONEY
	Locations.enterTown("Lazysprings")
	_check(bool(Locations.startTrail().get("success", false)), "a Trail starts from the Town")
	var purchase: Dictionary = Vendors.buy(GENERAL_STORE, "paregoric", 1)
	_check(bool(purchase.get("success", false)), "the General Store sells the Paregoric: %s" % str(purchase))
	if bool(purchase.get("success", false)):
		var stackId := str(Party.inventory[0].instanceId)
		var reservation: Dictionary = Party.reserveBeltItem("Walker Langley", stackId, 1)
		_check(bool(reservation.get("success", false)), "the carried stack is reserved on Walker's belt: %s" % str(reservation))
	Party.money = EXPECTED_MONEY
	Poker.players["player2"]["money"] = EXPECTED_POKER_PLAYER2
	Poker.rotation = { "first_player": 1, "small_blind": 2, "big_blind": 3 }
	# One activated class grant plus an equipped equipment grant: the Fight
	# loadout and its grant sources must survive the restart.
	_check(bool(Party.activateMove("Walker Langley", "Duck Down").get("success", false)), "Walker activates the class-granted Duck Down")
	var generator = ItemGenerationScript.new()
	var revolver: Dictionary = generator.generateWeapon({ "definitionId": "cattleman", "family": "revolver", "rarity": "common" })
	generator.free()
	var added: Dictionary = Party.addItem(revolver)
	var acceptedIds: Array = added.get("acceptedInstanceIds", [])
	_check(acceptedIds.size() == 1, "the rolled Cattleman is carried: %s" % str(added))
	if acceptedIds.size() == 1:
		_check(bool(Party.equipItem("Walker Langley", str(acceptedIds[0])).get("success", false)), "the granting Cattleman is equipped")
	_check(Quests.startQuest(QUEST_ID), "the quest starts")
	Quests.completeObjective(QUEST_ID, Quests.getCurrentObjectiveId(QUEST_ID))
	expectedObjective = Quests.getCurrentObjectiveId(QUEST_ID)
	_check(!expectedObjective.is_empty(), "the quest advances to its next objective")
	_check(bool(Discovery.importState({ "formatVersion": 1, "revealedIds": [EXPECTED_REVEAL] }).get("success", false)), "a map reveal is stored")
	# The revealed cache's one-shot id and granted reward must survive restart.
	var claim: Dictionary = Discovery.claimSecretTarget(EXPECTED_REVEAL)
	_check(bool(claim.get("success", false)), "the revealed secret cache is claimed: %s" % str(claim))
	_check(Discovery.isClaimed(EXPECTED_REVEAL), "the claimed target id is recorded")
	var stockAttempt := {
		"attempt_id": "restart-mining-stock",
		"source": "test.save_restart_stock",
		"outputs": [
			{ "definition_id": "rock", "quantity": 4 },
			{ "definition_id": "soil", "quantity": 2 },
		],
	}
	var stocked: Dictionary = Party.convertMinigameOutputs(stockAttempt)
	_check(bool(stocked.get("success", false)), "the Panning input stock converts before the attempt: %s" % str(stocked))
	var panning = PanningScene.instantiate()
	add_child(panning)
	await get_tree().process_frame
	_check(Party.getResourceQuantity("rock") == 0 and Party.getResourceQuantity("soil") == 0, "the real Panning attempt consumes its Party inputs at start")
	panning._on_valuable_collected("gold", 5, "gold_nugget")
	panning._on_valuable_collected("gold", 1, "tiny_gold_nugget")
	panning._on_valuable_collected("gem", 25, "emerald")
	panning._on_valuable_collected("gem", 25, "rose_quartz")
	panning._settleResources()
	_check(Party.getResourceQuantity("emerald") == 1 and Party.getResourceQuantity("rose_quartz") == 1, "the Panning gem outputs convert once into Party inventory")
	_check(Party.getResourceQuantity("gold_nugget") == 1 and Party.getResourceQuantity("tiny_gold_nugget") == 1, "both gold resources convert separately alongside the sapphire claim")
	var settledInventory: Array = Party.inventory.duplicate(true)
	panning._settleResources()
	_check(Party.inventory == settledInventory, "the settled Panning attempt cannot pay twice")
	panning.queue_free()
	await get_tree().process_frame
	Cutscene.playedCutscenes["Finch Pond"] = true
	# One static generated Location session: seed, layout, discovery and depletion
	# must survive a real process restart. The generated resume is exercised in its
	# own restart below, because leaving for the Overworld re-records the resume.
	GeneratedLocations.releaseAllStaticSessions()
	var generatedSession = GeneratedLocations.ensureStaticSession(
		"Clearwater Grove", "ClearwaterGrove", "Clearwater Grove", Vector2i(24, 48), Vector2i.ZERO)
	_check(generatedSession != null, "a static generated session is created for the saved session")
	if generatedSession != null:
		generatedSession.sessionSeed = EXPECTED_SESSION_SEED
		generatedSession.setLayout([Vector2i(0, 0), Vector2i(1, 0)])
		GeneratedLocations.setCurrentChunk("Clearwater Grove", Vector2i(1, 0))
		GeneratedLocations.discover("Clearwater Grove", Vector2i(0, 0))
		GeneratedLocations.discover("Clearwater Grove", Vector2i(1, 0))
		GeneratedLocations.markHarvested("Clearwater Grove", EXPECTED_HARVEST)
		await _captureRestartVegetation()
	# Recruited main-party members are part of the saved session. Archive one
	# member and use a noncanonical column order to prove both stores survive.
	for memberKey in ["Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"]:
		_check(bool(Party.recruitMember(memberKey).get("success", false)), "%s joins the party for the saved session" % memberKey)
	Party.formation = ["Gwyneth Remington", "Morrison Branson", "Walker Langley", "Aiyana"]
	Party.party["Gwyneth Remington"]["injuryDamage"] = 4
	var modifierResult: Dictionary = Party.applyEventTransaction({
		"money": 0, "items": [], "consume_resources": [],
		"modifiers": [
			{ "definition_id": "shaken", "scope": "party", "member": "", "remaining_shootouts": 1, "source_id": "test:restart_party" },
			{ "definition_id": "steady_hands", "scope": "member", "member": "Gwyneth Remington", "remaining_shootouts": 2, "source_id": "test:restart_member" },
		],
	})
	_check(bool(modifierResult.get("success", false)), "party and archived-member modifiers are prepared for the saved session: %s" % str(modifierResult))
	_check(bool(Party.departMember("Gwyneth Remington").get("success", false)), "Gwyneth departs while retaining archived state for the saved session")
	_check(Party.formation == ["Manuel Cárdenas", "Morrison Branson", "Walker Langley", "Aiyana"], "the saved formation fills the departure vacancy canonically")


## Generates the restored chunk through the production scene and writes its exact
## vegetation to a file the fresh process compares after Continue.
func _captureRestartVegetation() -> void:
	if FileAccess.file_exists(_restartVegetationPath()):
		DirAccess.remove_absolute(_restartVegetationPath())
	var previousLocation = Locations.currentLocation
	Locations.currentLocation = "Clearwater Grove"
	var map = ClearwaterScene.instantiate()
	add_child(map)
	await get_tree().process_frame
	map.initScene({ "location": "Clearwater Grove" })
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline and (
		!map.isResumeReady() or !map.generatedChunks.has(EXPECTED_GENERATED_CHUNK)
	):
		await get_tree().process_frame
	var vegetation: Array = []
	if map.generatedChunks.has(EXPECTED_GENERATED_CHUNK):
		vegetation = map.generatedChunks[EXPECTED_GENERATED_CHUNK].get("vegetation", [])
	_check(!vegetation.is_empty(), "the production scene produces the recorded vegetation before restart")
	var stored := false
	if !vegetation.is_empty():
		var file := FileAccess.open(_restartVegetationPath(), FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify({
				"chunk": GeneratedLocationSession.cellKey(EXPECTED_GENERATED_CHUNK),
				"canonical": Characterization.canonical(vegetation),
			}))
			file.close()
			stored = true
	_check(stored, "the expected restart vegetation is written for the fresh process")
	map.queue_free()
	await map.tree_exited
	Locations.currentLocation = previousLocation


func _restartVegetationPath() -> String:
	return str(storage.path("generated_restart_vegetation.json"))


func _resourceArgument() -> String:
	var parts := []
	for definitionId in EXPECTED_RESOURCE_COUNTS:
		parts.append("%s:%d" % [str(definitionId), int(EXPECTED_RESOURCE_COUNTS[definitionId])])
	return "|".join(parts)


func _continueButton(menu: Node) -> Button:
	return menu.get_node("CenterContainer/VBoxContainer/Continue") as Button


## The stored position as the provider reports it after the int/float file
## normalization: integral coordinates come back as ints.
func _payloadPosition(payload: Dictionary) -> Vector2:
	var position: Dictionary = payload.overworld.position
	return Vector2(float(position.x), float(position.y))


func _awaitSceneKey(sceneKey: String, timeoutMs := 30000) -> bool:
	var deadline := Time.get_ticks_msec() + timeoutMs
	while Time.get_ticks_msec() < deadline:
		if sceneManager.currentSceneKey == sceneKey and !sceneManager.transitioning:
			return true
		await get_tree().process_frame
	return sceneManager.currentSceneKey == sceneKey and !sceneManager.transitioning


## Runs the second Godot process and returns its exit code. The child's output is
## routed into a log file the parent echoes, the same way Tests/RunAll.gd does it
## (a `cmd /C` one-liner breaks the quoted Godot path on Windows).
func _runVerifyProcess(generatedResume := false, expeditionContext := {}) -> int:
	var arguments := [
		"save=%s" % storage.savePath,
		"slots=%s" % storage.slotDirectory,
		"activeSlot=%s" % str(SaveGame.activeSlot),
		"vegetation=%s" % _restartVegetationPath(),
		"log=%s" % storage.path("logs/save_restart_verify_child.log"),
		"money=%d" % EXPECTED_MONEY,
		"departure=1",
		"objective=%s" % expectedObjective,
		"reveal=%s" % EXPECTED_REVEAL,
		"claimed=%s" % EXPECTED_REVEAL,
		"seed=%d" % int(Vendors.baseSeed),
		"belt=%d" % int(Party.getBeltSnapshot("Walker Langley").get("used", 0)),
		"moves=%s" % "|".join(Party.party["Walker Langley"]["moves"]),
		"weapon=%s" % str(Party.party["Walker Langley"]["equipment"]["weapon"].get("definitionId", "")),
		"members=%d" % Party.party.size(),
		"formation_indices=%s" % "|".join(Party.formation.map(func(key): return str(MEMBER_ORDER.find(str(key)) + 1) if key != null else "0")),
		"departed_count=%d" % Party.exportState().departedMembers.size(),
		"departed_indices=%s" % "|".join(Party.exportState().departedMembers.keys().map(func(key): return str(MEMBER_ORDER.find(str(key)) + 1))),
		"pos_x=%s" % String.num(expectedPosition.x, 6),
		"pos_y=%s" % String.num(expectedPosition.y, 6),
		"sessionSeed=%d" % EXPECTED_SESSION_SEED,
		"harvested=%s" % EXPECTED_HARVEST,
		"resources=%s" % _resourceArgument(),
		"poker_player2=%d" % EXPECTED_POKER_PLAYER2,
		"poker_rotation=%s" % EXPECTED_POKER_ROTATION,
		"modifier_count=%d" % Party.getEventModifierSnapshot().size(),
		"modifier_next=%d" % int(Party.exportState().nextEventModifierNumber),
	]
	if generatedResume:
		arguments.append("resume=wfc_location")
	if !expeditionContext.is_empty():
		arguments.append("resume=expedition")
		arguments.append("resume_location=%s" % str(expeditionContext.location_id))
		arguments.append("resume_session=%s" % str(expeditionContext.session_id))
		arguments.append("resume_chunk=%s" % GeneratedLocationSession.cellKey(expeditionContext.chunk))
		arguments.append("resume_harvest=%s" % str(expeditionContext.harvested))
	var logDir: String = str(storage.path("logs"))
	DirAccess.make_dir_recursive_absolute(logDir)
	var logPath := logDir.path_join("save_restart_verify.log")
	var launcherPath := logDir.path_join("save_restart_verify.cmd")
	var logOsPath := ProjectSettings.globalize_path(logPath)
	var launcherOsPath := ProjectSettings.globalize_path(launcherPath)
	var quoted := [
		"\"%s\"" % OS.get_executable_path(),
		"\"--headless\"",
		"\"--path\"",
		"\"%s\"" % ProjectSettings.globalize_path("res://"),
		"\"%s\"" % VERIFY_SCENE,
		"\"--\"",
	]
	for argument in arguments:
		quoted.append("\"%s\"" % argument)
	var pid := 0
	if OS.get_name() == "Windows":
		var batch := FileAccess.open(launcherPath, FileAccess.WRITE)
		batch.store_line("@echo off")
		batch.store_line(" ".join(quoted) + " > \"%s\" 2>&1" % logOsPath)
		batch.store_line("exit /B %ERRORLEVEL%")
		batch.close()
		pid = OS.create_process("cmd", ["/C", launcherOsPath])
	else:
		pid = OS.create_process("sh", ["-c", " ".join(quoted) + " > \"%s\" 2>&1" % logOsPath])
	if pid <= 0:
		printerr("TestSaveRestart: could not spawn the verifying process.")
		return -1
	var deadline := Time.get_ticks_msec() + int(VERIFY_TIMEOUT_SECONDS * 1000.0)
	while OS.is_process_running(pid):
		if Time.get_ticks_msec() >= deadline:
			OS.kill(pid)
			print(FileAccess.get_file_as_string(logPath))
			return -999
		await get_tree().create_timer(0.2).timeout
	var exitCode := OS.get_process_exit_code(pid)
	print(FileAccess.get_file_as_string(logPath))
	DirAccess.remove_absolute(logOsPath)
	DirAccess.remove_absolute(launcherOsPath)
	return exitCode


func _cleanup() -> void:
	SaveGame.deleteSave()
	GeneratedLocations.releaseAllStaticSessions()
	Quests.resetForNewGame()
	Locations.resetForNewGame()
	Cutscene.resetForNewGame()
	Discovery.resetForNewGame()
	Party.resetForNewGame()
	Poker.resetForNewGame()
	Overworld.resetForNewGame()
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
	if FileAccess.file_exists(_restartVegetationPath()):
		DirAccess.remove_absolute(_restartVegetationPath())
	storage.cleanup()


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)

