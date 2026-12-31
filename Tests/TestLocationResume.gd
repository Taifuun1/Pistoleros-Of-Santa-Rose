extends Node

## Scene-run proof for Location resume: a safe checkpoint is saved through the
## production SceneManager and Continue restores the same premade Location,
## selector and player position. Run as TestLocationResume.tscn.

const SceneManagerScene = preload("res://Nodes/Scene Manager/SceneManager.tscn")
const TestStorage = preload("res://Tests/Support/TestStorage.gd")

var failures := 0
var sceneManager: Node
var storage = null


func _ready() -> void:
	storage = TestStorage.new("TestLocationResume")
	storage.configure(SaveGame)
	_check(storage.isIsolated(SaveGame), "location resume uses the isolated test storage root")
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
	print("--- A safe Location checkpoint saves ---")
	Quests.resetForNewGame()
	Locations.resetForNewGame()
	Cutscene.resetForNewGame()
	Locations.currentQuest = "Pistoleros Regroup"
	Locations.currentLocation = { "location": "Finch Pond", "playerPosition": Vector2i(275, 475) }
	sceneManager.change_scene("location", {
		"location": Locations.currentLocation,
		"playerPosition": Vector2i(275, 475),
	})
	_check(await _awaitSceneKey("location"), "the Location loads for the checkpoint")
	_check(SaveGame.hasValidSave(), "entering a safe Location writes a checkpoint")
	var initial: Dictionary = Locations.getResumeContext()
	_check(str(initial.get("sceneKey", "")) == "location", "the checkpoint records the Location scene")
	_check(str(initial.get("context", {}).get("location", {}).get("location", "")) == "Finch Pond", "the checkpoint records the Location id")

	var player := _currentPlayer()
	_check(player != null, "the Location player exists")
	if player != null:
		player.global_position = Vector2(310.5, 505.25)
		_check(Locations.captureResumeCheckpoint("location", player.global_position), "the safe position can be captured")
		_check(SaveGame.save().success, "the captured Location position saves")

	print("\n--- Continue restores the same Location ---")
	sceneManager.change_scene("main_menu")
	_check(await _awaitSceneKey("main_menu"), "the Main Menu loads for Continue")
	_check(sceneManager.continueGame(), "Continue accepts the stored Location session")
	_check(await _awaitSceneKey("location"), "Continue restores the Location scene")
	var restoredLocation = Locations.currentLocation
	_check(typeof(restoredLocation) == TYPE_DICTIONARY and str(restoredLocation.get("location", "")) == "Finch Pond", "Continue restores the premade Location id")
	_check(str(Locations.currentQuest) == "Pistoleros Regroup", "Continue restores the Location selector")
	var restoredPlayer := _currentPlayer()
	_check(restoredPlayer != null, "the continued Location has a player")
	if restoredPlayer != null:
		_check(restoredPlayer.global_position.is_equal_approx(Vector2(310.5, 505.25)), "Continue restores the exact player position")


func _currentPlayer() -> Node2D:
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


func _cleanup() -> void:
	SaveGame.deleteSave()
	Quests.resetForNewGame()
	Locations.resetForNewGame()
	Cutscene.resetForNewGame()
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
	storage.cleanup()


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
