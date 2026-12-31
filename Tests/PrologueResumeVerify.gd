extends Node

## Child-process half of TestPrologueFlow. It deliberately has no "Test" prefix
## so RunAll cannot execute it without a prepared save. The child sets the test
## save path, starts the production SceneManager empty, calls continueGame() and
## verifies the resumed Location, position, quest, roster and played flags.

const SceneManagerScene = preload("res://Nodes/Scene Manager/SceneManager.tscn")
const QUEST_ID := "pistoleros_regroup"

var failures := 0
var sceneManager: Node


func _ready() -> void:
	var savePath := _expectString("save", "")
	var slotDirectory := _expectString("slots", "")
	_check(savePath.begins_with("user://test-runs/") and slotDirectory.begins_with("user://test-runs/"), "the verify process receives isolated test storage paths")
	SaveGame.configure({}, { "savePath": savePath, "slotDirectory": slotDirectory, "activeSlot": "" })
	sceneManager = SceneManagerScene.instantiate()
	sceneManager.initialScene = ""
	sceneManager.autosaveEnabled = false
	get_tree().root.add_child.call_deferred(sceneManager)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(SaveGame.hasValidSave(), "the mid-prologue save is readable in the fresh process")
	_check(sceneManager.continueGame(), "continueGame accepts the mid-prologue save")
	var expectedLocation := _expectString("location", "")
	_check(await _awaitLocation(expectedLocation), "Continue restores the recorded Location '%s'" % expectedLocation)
	_check(str(Locations.getResumeContext().get("sceneKey", "")) == "location", "the restored session still reports a Location resume")
	var expectedPosition := _expectPosition()
	var player := _currentPlayer()
	_check(player != null, "the restored Location has a player")
	if player != null:
		_check(player.global_position.is_equal_approx(expectedPosition), "Continue restores the exact player position %s" % expectedPosition)
	_check(Quests.getCurrentObjectiveId(QUEST_ID) == _expectString("objective", ""), "Continue restores the current quest objective")
	for memberKey in _expectString("members", "").split("|", false):
		_check(Party.isRecruited(memberKey), "Continue restores recruited member '%s'" % memberKey)
	for cutsceneName in _expectString("played", "").split("|", false):
		_check(bool(Cutscene.playedCutscenes.get(cutsceneName, false)), "Continue restores the played flag '%s'" % cutsceneName)
	await _cleanup()
	if failures == 0:
		print("\nPROLOGUE RESUME VERIFY: ALL CHECKS PASSED")
	else:
		print("\nPROLOGUE RESUME VERIFY: %d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _awaitLocation(locationName: String, maxFrames := 1200) -> bool:
	for _index in maxFrames:
		if sceneManager.currentSceneKey == "location" and !sceneManager.transitioning:
			var value = Locations.currentLocation
			var current := str((value as Dictionary).get("location", "")) if value is Dictionary else str(value)
			if current == locationName:
				return true
		await get_tree().process_frame
	return false


func _currentPlayer() -> Node2D:
	var scene = sceneManager.get_current_scene()
	if scene == null:
		return null
	for actor in get_tree().get_nodes_in_group("location_player"):
		if actor is Node2D and scene.is_ancestor_of(actor):
			return actor
	return null


func _expectPosition() -> Vector2:
	var text := _expectString("position", "0,0")
	var parts := text.split(",", false)
	if parts.size() != 2:
		return Vector2.ZERO
	return Vector2(float(parts[0]), float(parts[1]))


func _expectString(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		var text := str(arg)
		if text.begins_with(key + "="):
			return text.substr(key.length() + 1)
	return fallback


func _cleanup() -> void:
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


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
