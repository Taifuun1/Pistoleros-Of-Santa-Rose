extends Node

## Drives the playable prologue through the production SceneManager, Location
## scenes, cutscene triggers, exits and the Littlehill Shootout. Presentation
## waits are stepped explicitly; quest/party commands are never called to fake
## story progress. Run as TestPrologueFlow.tscn.

const SceneManagerScene = preload("res://Nodes/Scene Manager/SceneManager.tscn")
const TestStorage = preload("res://Tests/Support/TestStorage.gd")
const VERIFY_SCENE := "res://Tests/PrologueResumeVerify.tscn"
const QUEST_ID := "pistoleros_regroup"
const RECRUIT_ORDER := ["Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"]
const FINAL_CHUNK := Vector2i(8, 18)
const FINAL_TILE := Vector2i(27, 60)
const VERIFY_TIMEOUT_SECONDS := 240.0

var failures := 0
var sceneManager: Node
var resumeLocation := ""
var resumeObjective := ""
var resumePosition := Vector2.ZERO
var resumeMembers := []
var resumePlayed := []
var storage = null


func _ready() -> void:
	storage = TestStorage.new("TestPrologueFlow")
	storage.configure(SaveGame)
	_check(storage.isIsolated(SaveGame), "prologue flow uses the isolated test storage root")
	SaveGame.deleteSave()
	sceneManager = SceneManagerScene.instantiate()
	sceneManager.initialScene = ""
	sceneManager.autosaveEnabled = true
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
	print("--- New Game opens the opening cutscene ---")
	Quests.resetForNewGame()
	Party.resetForNewGame()
	Locations.resetForNewGame()
	Cutscene.resetForNewGame()
	sceneManager.startNewGame(2024)
	_check(await _awaitSceneKey("cutscene"), "New Game opens the opening cutscene directly")
	_check(MusicPlayer.currentTrackId == "Thematic/Adventure/Adventure1", "the opening cutscene fades into the placeholder quest track")
	_check(Quests.getCurrentObjectiveId(QUEST_ID) == "", "the tutorial has not started before its opening cutscene")
	_check(!bool(Cutscene.playedCutscenes.get("Finch Pond", false)), "the opening cutscene starts unplayed")
	_check(await _finishCutscene("Finch Pond"), "the Finch Pond cutscene finishes")
	_check(sceneManager.currentSceneKey == "cutscene", "the finished cutscene holds before the Location transition")
	_check(await _awaitLocation("Finch Pond"), "the opening cutscene returns to Finch Pond")
	_check(MusicPlayer.currentTrackId == "Thematic/Chill/Birdsong Window", "the starting Locations share the placeholder exploration track")
	_check(bool(Cutscene.playedCutscenes.get("Finch Pond", false)), "the opening played flag commits at the end")
	_check(Quests.getCurrentObjectiveId(QUEST_ID) == "find_gwyneth", "the opening cutscene starts the tutorial at find_gwyneth")

	_check(await _takeExit("Pine Meadows"), "Finch Pond's exit enters Pine Meadows")
	_check(await _ensureCutscene("Pine Meadows"), "Pine Meadows opens its cutscene")
	_check(await _finishCutscene("Pine Meadows"), "Pine Meadows cutscene finishes")
	_check(await _awaitLocation("Pine Meadows"), "Pine Meadows returns to its Location")
	_check(Quests.getCurrentObjectiveId(QUEST_ID) == "find_aiyana", "Pine Meadows advances to find_aiyana")
	_check(Party.isRecruited("Gwyneth Remington"), "Pine Meadows recruits Gwyneth")
	_check(bool(Cutscene.playedCutscenes.get("Pine Meadows", false)), "Pine Meadows commits its played flag")

	_check(await _verifyMidPrologueResume(), "a fresh process resumes the mid-prologue Location, quest, roster and flags")

	_check(await _takeExit("Finch Pond"), "Pine Meadows can backtrack to Finch Pond")
	_check(await _awaitLocation("Finch Pond"), "backtracking loads Finch Pond without replaying its cutscene")
	_check(await _takeExit("Pine Meadows"), "Finch Pond can return forward to Pine Meadows")

	_check(await _takeExit("Great Fall Ridge"), "Pine Meadows' exit enters Great Fall Ridge")
	_check(await _ensureCutscene("Great Fall Ridge"), "Great Fall Ridge opens its cutscene")
	_check(await _finishCutscene("Great Fall Ridge"), "Great Fall Ridge cutscene finishes")
	_check(await _awaitLocation("Great Fall Ridge"), "Great Fall Ridge returns to its Location")
	_check(Quests.getCurrentObjectiveId(QUEST_ID) == "find_manuel", "Great Fall Ridge advances to find_manuel")
	_check(Party.isRecruited("Aiyana"), "Great Fall Ridge recruits Aiyana")

	_check(await _takeExit("Blackberry Retreat"), "Great Fall Ridge's exit enters Blackberry Retreat")
	_check(await _ensureCutscene("Blackberry Retreat"), "Blackberry Retreat opens its cutscene")
	_check(await _finishCutscene("Blackberry Retreat"), "Blackberry Retreat cutscene finishes")
	_check(await _awaitLocation("Blackberry Retreat"), "Blackberry Retreat returns to its Location")
	_check(Quests.getCurrentObjectiveId(QUEST_ID) == "find_morrison", "Blackberry Retreat advances to find_morrison")
	_check(Party.isRecruited("Manuel Cárdenas"), "Blackberry Retreat recruits Manuel")

	_check(await _takeExit("Littlehill Grove"), "Blackberry Retreat's exit enters Littlehill Grove")
	_check(await _gatedFinalScene(), "the final cutscene and Overworld exit stay gated before the fight")
	_check(await _fightAndReturn(), "the real Littlehill Approach Shootout completes find_morrison")
	_check(await _finalCutscene(), "the final cutscene completes the tutorial once")
	_check(await _finalExit(), "the completed tutorial exits to the authored Overworld spawn")


func _gatedFinalScene() -> bool:
	var trigger := _cutsceneTrigger("Littlehill Grove")
	var exit := _exit("Overworld")
	_check(trigger != null and exit != null, "Littlehill Grove exposes its final trigger and exit")
	if trigger == null or exit == null:
		return false
	_enterArea(trigger)
	await get_tree().process_frame
	_check(sceneManager.currentSceneKey == "location", "the gated final cutscene does not transition")
	_check(!bool(Cutscene.playedCutscenes.get("Littlehill Grove", false)), "the gated final cutscene stays unplayed")
	_enterArea(exit)
	await get_tree().process_frame
	_check(sceneManager.currentSceneKey == "location", "the locked Overworld exit does not transition")
	_check(!exit.isUnlocked(), "the Overworld exit remains locked")
	exit.playerNearby = true
	_check(!exit.canActivate(), "the locked exit is not an interaction target")
	_check(!str(exit.interactionPrompt).contains("Find Morrison."), "the locked exit does not duplicate the Journal objective")
	return true


func _fightAndReturn() -> bool:
	var encounter := _locationRoot().get_node_or_null("Interaction/LittlehillApproach")
	_check(encounter != null, "Littlehill Grove has the authored Approach trigger")
	if encounter == null:
		return false
	_enterArea(encounter)
	_check(encounter.canActivate(), "the Approach trigger is active for find_morrison")
	encounter.activate()
	_check(await _awaitSceneKey("shootout"), "the Approach trigger launches the real Shootout")
	var shootout = sceneManager.get_current_scene()
	_check(shootout != null and str(shootout.encounterName) == "Littlehill Approach", "the authored Littlehill encounter loads")
	if shootout == null:
		return false
	var tutorialPlayers: Array = shootout.turnManager.shootoutActors.get(Shootout.TEAM_PLAYER, {}).keys()
	_check(tutorialPlayers.size() == 2, "the tutorial Shootout fields exactly two player actors, got %s" % [tutorialPlayers])
	_check(tutorialPlayers.has("Walker Langley0") and tutorialPlayers.has("Gwyneth Remington0"), "the tutorial uses Walker and Gwyneth, got %s" % [tutorialPlayers])
	if tutorialPlayers.has("Walker Langley0") and tutorialPlayers.has("Gwyneth Remington0"):
		_check(shootout.turnManager.getActorPosition("Walker Langley0") == 1 and shootout.turnManager.getActorPosition("Gwyneth Remington0") == 2, "the tutorial two members keep authored columns 1 and 2")
	shootout.battleOver = true
	shootout.presentFightResults({
		"winningSide": Shootout.TEAM_PLAYER,
		"fled": false,
		"outcome": "victory",
		"party": {},
		"rodeoLoot": {},
		"loot": { "money": 0, "items": [] },
	})
	shootout._on_end_screen_continue_pressed()
	_check(await _awaitLocation("Littlehill Grove"), "the acknowledged victory returns to Littlehill Grove")
	_check(Quests.getCurrentObjectiveId(QUEST_ID) == "regroup_pistoleros_of_santa_rose", "the real Shootout result advances to regroup")
	return true


func _finalCutscene() -> bool:
	var trigger := _cutsceneTrigger("Littlehill Grove")
	_check(trigger != null and Cutscene.canPlayCutscene("Littlehill Grove"), "the final cutscene is live after the fight")
	if trigger == null:
		return false
	_check(!bool(Cutscene.playedCutscenes.get("Littlehill Grove", false)), "the final cutscene is unplayed before it runs")
	_enterArea(trigger)
	_check(await _awaitSceneKey("cutscene"), "the final cutscene opens")
	_check(!bool(Cutscene.playedCutscenes.get("Littlehill Grove", false)), "the final played flag is still uncommitted while the cutscene runs")
	_check(await _finishCutscene("Littlehill Grove"), "the final cutscene finishes")
	_check(sceneManager.currentSceneKey == "cutscene", "the final cutscene holds before the Location transition")
	_check(await _awaitLocation("Littlehill Grove"), "the final cutscene returns to Littlehill Grove")
	_check(bool(Cutscene.playedCutscenes.get("Littlehill Grove", false)), "the final played flag commits at the end")
	_check(!Quests.hasActiveQuest() and Quests.getCurrentObjectiveId(QUEST_ID) == "", "the tutorial is completed once")
	_check(Party.isRecruited("Morrison Branson") and Party.party.size() == 5, "the regrouped party has Walker and all four recruits")
	_check(Quests.getQuestJournalEntries().size() == 1, "no fabricated follow-up quest is created")
	_check(Quests.getCurrentMapMarkers().is_empty(), "the completed tutorial publishes no marker")
	return true


func _verifyMidPrologueResume() -> bool:
	# The Pine Meadows checkpoint is written by the production safe-boundary
	# policy; no explicit location snapshot is fabricated for this test.
	await get_tree().process_frame
	_check(SaveGame.hasValidSave(), "the mid-prologue Location checkpoint wrote a save")
	var resume: Dictionary = Locations.getResumeContext()
	_check(str(resume.get("sceneKey", "")) == "location", "the checkpoint records a resumable Location")
	var context: Dictionary = resume.get("context", {})
	var locationValue = context.get("location", {})
	if !(locationValue is Dictionary):
		return false
	resumeLocation = str((locationValue as Dictionary).get("location", ""))
	resumeObjective = Quests.getCurrentObjectiveId(QUEST_ID)
	resumePosition = Vector2(context.get("playerPosition", Vector2.ZERO))
	resumeMembers.clear()
	for memberKey in Party.party:
		resumeMembers.append(str(memberKey))
	resumePlayed.clear()
	for cutsceneName in Cutscene.playedCutscenes:
		if bool(Cutscene.playedCutscenes[cutsceneName]):
			resumePlayed.append(str(cutsceneName))
	_check(resumeLocation == "Pine Meadows", "the checkpoint Location is Pine Meadows, got '%s'" % resumeLocation)
	_check(resumeObjective == "find_aiyana", "the checkpoint objective is find_aiyana")
	_check(resumeMembers.has("Gwyneth Remington"), "the checkpoint roster includes Gwyneth")
	_check(resumePlayed.has("Finch Pond") and resumePlayed.has("Pine Meadows"), "the checkpoint keeps both played flags")
	var exitCode: int = await _runVerifyProcess()
	_check(exitCode == 0, "the fresh process restored the mid-prologue save (exit code %d)" % exitCode)
	return exitCode == 0


func _runVerifyProcess() -> int:
	var arguments := [
		"save=%s" % storage.savePath,
		"slots=%s" % storage.slotDirectory,
		"location=%s" % resumeLocation,
		"objective=%s" % resumeObjective,
		"position=%s,%s" % [String.num(resumePosition.x, 6), String.num(resumePosition.y, 6)],
		"members=%s" % "|".join(resumeMembers),
		"played=%s" % "|".join(resumePlayed),
	]
	var logDir: String = str(storage.path("logs"))
	DirAccess.make_dir_recursive_absolute(logDir)
	var logPath := logDir.path_join("prologue_resume_verify.log")
	var launcherPath := logDir.path_join("prologue_resume_verify.cmd")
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
		printerr("TestPrologueFlow: could not spawn the verifying process.")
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


func _finalExit() -> bool:
	var exit := _exit("Overworld")
	_check(exit != null and exit.isUnlocked(), "the final Overworld exit unlocks after the cutscene")
	if exit == null:
		return false
	_enterArea(exit)
	_check(await _awaitSceneKey("overworld"), "the final exit reaches the Overworld")
	_check(Overworld.spawnChunk == FINAL_CHUNK and Overworld.spawnTile == FINAL_TILE, "the final exit uses chunk #8#18 tile (27, 60)")
	return Overworld.spawnChunk == FINAL_CHUNK and Overworld.spawnTile == FINAL_TILE


func _ensureCutscene(cutsceneName: String) -> bool:
	if sceneManager.currentSceneKey == "cutscene":
		return true
	if sceneManager.transitioning:
		return await _awaitSceneKey("cutscene")
	var trigger := _cutsceneTrigger(cutsceneName)
	if trigger == null:
		return false
	_enterArea(trigger)
	return await _awaitSceneKey("cutscene")


func _finishCutscene(cutsceneName: String) -> bool:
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
	printerr("TestPrologueFlow: cutscene '%s' did not finish." % cutsceneName)
	return false


func _takeExit(nextLocation: String) -> bool:
	var exit := _exit(nextLocation)
	if exit == null:
		return false
	_enterArea(exit)
	return await _awaitLocation(nextLocation)


func _enterArea(area: Area2D) -> void:
	var player := _player()
	if area == null or player == null:
		return
	area.body_entered.emit(player)


func _locationRoot() -> Node:
	var scene = sceneManager.get_current_scene()
	if scene == null or scene.get_child_count() == 0:
		return null
	return scene.get_child(0)


func _currentLocationName() -> String:
	var value = Locations.currentLocation
	if value is Dictionary:
		return str((value as Dictionary).get("location", ""))
	return str(value)


func _cutsceneTrigger(cutsceneName: String) -> Area2D:
	var root := _locationRoot()
	if root == null:
		return null
	return root.get_node_or_null("Cutscenes/%s/Cutscene" % cutsceneName) as Area2D


func _exit(targetName: String) -> Area2D:
	var root := _locationRoot()
	if root == null:
		return null
	return root.get_node_or_null("Exits/%s/Exit" % targetName) as Area2D


func _player() -> Node2D:
	var scene = sceneManager.get_current_scene()
	if scene == null:
		return null
	for actor in get_tree().get_nodes_in_group("location_player"):
		if actor is Node2D and scene.is_ancestor_of(actor):
			return actor
	return null


func _awaitSceneKey(sceneKey: String, timeoutMs := 30000) -> bool:
	var deadline := Time.get_ticks_msec() + timeoutMs
	while Time.get_ticks_msec() < deadline:
		if sceneManager.currentSceneKey == sceneKey and !sceneManager.transitioning:
			return true
		await get_tree().process_frame
	return sceneManager.currentSceneKey == sceneKey and !sceneManager.transitioning


func _awaitLocation(locationName: String, timeoutMs := 30000) -> bool:
	var expectedRoot := locationName.capitalize().replace(" ", "")
	var deadline := Time.get_ticks_msec() + timeoutMs
	while Time.get_ticks_msec() < deadline:
		if sceneManager.currentSceneKey == "location" and !sceneManager.transitioning:
			var root := _locationRoot()
			if root != null and str(root.name) == expectedRoot:
				return true
		await get_tree().process_frame
	return false


func _cleanup() -> void:
	SaveGame.deleteSave()
	Quests.resetForNewGame()
	Locations.resetForNewGame()
	Cutscene.resetForNewGame()
	Party.resetForNewGame()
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
