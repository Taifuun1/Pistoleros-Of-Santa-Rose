extends Node

## Scene-run validation for Flairs (Docs/System Design/Shootout/Flairs.md):
## Names.md pool parity, selection/override rules, pre-swap timing, launch
## locking, non-Shootout suppression and failed-load cleanup. Run as
## TestFlairs.tscn.

const SceneManagerScene := preload("res://Nodes/Scene Manager/SceneManager.tscn")
const RequestScript = preload("res://Shootout/EncounterRequest.gd")
const ZoneCatalogScript := preload("res://Overworld/OverworldZoneCatalog.gd")
const ENCOUNTER_PATH := "res://Data/Shootout/Encounters/WildWestRaiders.gd"
const MISSING_SCENE := "res://Tests/DoesNotExistFlairScene.tscn"

var failures := 0
var sceneManager: Node


func _ready() -> void:
	_testSelection()
	await _runSceneTests()
	await _cleanup()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _testSelection() -> void:
	print("--- Names.md pool parity ---")
	_check(Shootout.FLAIR_POOLS.dustup == _namesPool("Dust-ups"), "dustup pool mirrors Names.md")
	_check(Shootout.FLAIR_POOLS.showdown == _namesPool("Showdowns"), "showdown pool mirrors Names.md")
	_check(Shootout.FLAIR_POOLS.quest == _namesPool("Quests"), "quest pool mirrors Names.md")

	print("\n--- Overrides, pools and fallbacks ---")
	_check(Shootout.resolveFlairText({ "flair": "High Noon" }) == "High Noon!", "explicit flair appends one exclamation mark")
	_check(Shootout.resolveFlairText({ "flair": "Cheats!" }) == "Cheats!", "existing punctuation is not doubled")
	_check(Shootout.resolveFlairText({ "flavor": "Scuffle" }) == "Scuffle!", "legacy flavor alias still resolves")
	_check(Shootout.resolveFlairText({ "flair": "It's the Feds!", "flavor": "Scuffle" }) == "It's the Feds!", "explicit flair wins over legacy flavor")
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	_check(Shootout.FLAIR_POOLS.showdown.has(Shootout.resolveFlairText({ "kind": "showdown" }, rng)), "kind selects the matching default pool")
	_check(Shootout.FLAIR_POOLS.quest.has(Shootout.resolveFlairText({ "kind": "showdown", "flairPool": "quest" }, rng)), "flairPool quest overrides a Showdown default")
	_check(Shootout.FLAIR_POOLS.dustup.has(Shootout.resolveFlairText({ "kind": "showdown", "flairPool": "not_a_pool" }, rng)), "invalid pool falls back to dustup")
	_check(Shootout.FLAIR_POOLS.dustup.has(Shootout.resolveFlairText({}, rng)), "missing kind uses the dustup pool")
	_check(Shootout._exclaim("") == "Shootout!", "empty text falls back to Shootout!")

	print("\n--- Pending encounter loading is non-consuming ---")
	Shootout.clearPendingRequest()
	var debugData: Dictionary = Shootout.loadPendingEncounterData()
	_check(str(debugData.get("name", "")) == "Testing Encounter", "no pending request resolves the debug encounter")
	_check(Shootout.pendingRequest == null, "reading the debug encounter injects no request")
	var request = RequestScript.make({
		"encounterPath": ENCOUNTER_PATH, "zoneId": "wild_west", "source": "overworld_event",
		"sourceId": "flair-test", "seed": 5,
	}, ZoneCatalogScript.new(), Locations)
	_check(Shootout.setPendingRequest(request), "a valid request can be pending")
	var pendingData: Dictionary = Shootout.loadPendingEncounterData()
	_check(str(pendingData.get("name", "")) == "Wild West Raiders", "pending request resolves its authored encounter data")
	_check(Shootout.pendingRequest == request, "flair lookup does not consume or clear the pending request")
	Shootout.clearPendingRequest()


func _runSceneTests() -> void:
	print("\n--- Pre-swap transition lifecycle ---")
	sceneManager = SceneManagerScene.instantiate()
	sceneManager.initialScene = ""
	sceneManager.autosaveEnabled = false
	sceneManager.fadeDuration = 0.02
	sceneManager.flairEntranceDuration = 0.03
	sceneManager.flairHoldDuration = 0.02
	sceneManager.flairExitDuration = 0.03
	get_tree().root.add_child.call_deferred(sceneManager)
	await get_tree().process_frame
	await get_tree().process_frame
	sceneManager.change_scene("main_menu")
	_check(await _awaitSceneKey("main_menu"), "the non-Shootout scene loads")
	var flairLayer: CanvasLayer = sceneManager.flairLayer
	_check(flairLayer != null and flairLayer.layer == 9, "FlairLayer sits at layer 9 below transitions")
	_check(flairLayer.get_child_count() == 0, "non-Shootout transitions do not instantiate a flair")

	var shootoutChanges := [0]
	var finishedFirst := [false]
	var swapAfterFinish := [false]
	var listener := func(key):
		if key == "shootout":
			shootoutChanges[0] += 1
			swapAfterFinish[0] = finishedFirst[0]
	sceneManager.scene_changed.connect(listener)
	var options := {
		"encounterPath": ENCOUNTER_PATH,
		"zoneId": "wild_west",
		"source": "overworld_event",
		"sourceId": "flair-launch",
		"seed": 7,
	}
	_check(sceneManager.launchShootout(options), "the Shootout launch is accepted")
	_check(sceneManager.transitioning, "the transition guard is set before the flair await")
	_check(sceneManager.currentSceneKey == "main_menu", "the outgoing scene stays current during the flair")
	_check(flairLayer.get_child_count() == 1, "one flair is instantiated for the Shootout launch")
	_check(!sceneManager.launchShootout(options), "a second launch during the flair is rejected")
	_check(flairLayer.get_child_count() == 1, "the rejected second launch adds no second flair")
	var flair = flairLayer.get_child(0)
	var label = flair.get_node_or_null("Motion/Text")
	_check(label != null and str(label.rawText) == "Scuffle!", "the flair displays the encounter's authored text (%s)" % (str(label.rawText) if label != null else "missing"))
	flair.finished.connect(func(): finishedFirst[0] = true)
	_check(await _awaitSceneKey("shootout"), "the Shootout becomes current after the flair")
	_check(finishedFirst[0] and swapAfterFinish[0], "the Shootout swap happens only after Flair.finished")
	_check(shootoutChanges[0] == 1, "two launch requests produce one scene swap")
	_check(flairLayer.get_child_count() == 0, "the flair is freed before combat initializes")

	print("\n--- Failed load releases the guard and input ---")
	sceneManager.change_scene("main_menu")
	_check(await _awaitSceneKey("main_menu"), "return to the non-Shootout scene")
	var failedRequest = RequestScript.make({
		"encounterPath": ENCOUNTER_PATH, "zoneId": "wild_west", "source": "overworld_event",
		"sourceId": "flair-failure", "seed": 8,
	}, ZoneCatalogScript.new(), Locations)
	_check(Shootout.setPendingRequest(failedRequest), "a pending request is prepared for the failed load")
	sceneManager.change_scene_to_path(MISSING_SCENE, {}, "shootout")
	_check(sceneManager.transitioning and flairLayer.get_child_count() == 1, "the failed shootout path still plays its flair first")
	var deadline := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		if !sceneManager.transitioning:
			break
	_check(!sceneManager.transitioning, "a failed scene load releases the transition guard")
	_check(sceneManager.currentSceneKey == "main_menu", "the failed load keeps the outgoing scene")
	_check(flairLayer.get_child_count() == 0, "the failed-load flair is freed")
	_check(Shootout.pendingRequest == null, "the failed Shootout load clears the pending request")
	_check(sceneManager.fadeRect.mouse_filter == Control.MOUSE_FILTER_IGNORE, "failed-load cleanup restores input")


func _namesPool(heading: String) -> Array:
	var lines := FileAccess.get_file_as_string("res://Docs/Names.md").split("\n")
	var pool := []
	var active := false
	for line in lines:
		var trimmed := str(line).strip_edges()
		if trimmed == "### " + heading:
			active = true
			continue
		if active:
			if trimmed.begins_with("#"):
				break
			if trimmed.begins_with("- "):
				pool.append(trimmed.trim_prefix("- ").strip_edges())
	return pool



func _awaitSceneKey(sceneKey: String, maxFrames := 900) -> bool:
	for _index in maxFrames:
		if sceneManager.currentSceneKey == sceneKey and !sceneManager.transitioning:
			return true
		await get_tree().process_frame
	return false


func _cleanup() -> void:
	if is_instance_valid(sceneManager) and sceneManager.currentSceneKey != "main_menu" and !sceneManager.transitioning:
		sceneManager.change_scene("main_menu")
		for _index in 900:
			if sceneManager.currentSceneKey == "main_menu" and !sceneManager.transitioning:
				break
			await get_tree().process_frame
	Shootout.clearPendingRequest()
	Locations.resetForNewGame()
	Party.resetForNewGame()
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


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
