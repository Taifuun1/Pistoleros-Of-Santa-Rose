extends Node

## Characterizes the generated-Location origin fields before Location events use them.

const SceneManagerScene = preload("res://Nodes/Scene Manager/SceneManager.tscn")
const LOCATION := "Clearwater Grove"
const SESSION_SEED := 424242
const CHUNK_SIZE := Vector2i(32, 64)
const LAYOUT := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)]

var failures := 0
var sceneManager: Node


func _ready() -> void:
	Locations.resetForNewGame()
	GeneratedLocations.releaseAllStaticSessions()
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
	var session = GeneratedLocations.ensureStaticSession(LOCATION, "ClearwaterGrove", "Clearwater Grove", CHUNK_SIZE, Vector2i.ZERO)
	_check(session != null, "the characterization session is created")
	if session == null:
		return
	session.sessionSeed = SESSION_SEED
	session.setLayout(LAYOUT)
	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	sceneManager.change_scene("wfc_location", { "location": LOCATION })
	var map = await _awaitGeneratedScene()
	if !_check(map != null and await _awaitGeneratedReady(map), "the generated Location is ready for origin capture"):
		return
	var beforeChunk: Vector2i = map.currentChunk
	var beforePosition: Vector2 = map.getPlayer().global_position
	var beforeSessionId := str(map.session.instanceId)
	var origin: Dictionary = sceneManager._captureShootoutOrigin()
	var keys: Array = origin.keys()
	keys.sort()
	_check(keys == ["currentChunk", "definitionId", "generatedSessionId", "inputSetId", "location", "playerPosition", "sceneKey", "scenePath", "trailState"], "the generated origin carries the complete capture fields: %s" % [keys])
	_check(str(origin.get("sceneKey", "")) == "wfc_location", "the origin identifies the generated scene key")
	_check(typeof(origin.get("location")) == TYPE_STRING and str(origin.get("location")) == LOCATION, "the origin stores the Location as its string id")
	_check(origin.get("playerPosition") == beforePosition, "the origin captures the exact live player position")
	var trailState = origin.get("trailState")
	_check(trailState is Dictionary and bool(trailState.get("onTrail", false)), "the origin carries the On-Trail snapshot")
	_check(str(origin.get("definitionId", "")) == "ClearwaterGrove", "the generated origin carries definitionId")
	_check(str(origin.get("inputSetId", "")) == "Clearwater Grove", "the generated origin carries inputSetId")
	_check(str(origin.get("generatedSessionId", "")) == beforeSessionId, "the generated origin carries generatedSessionId")
	_check(str(origin.get("scenePath", "")) == "res://Location/Location Generation/Clearwater Grove/ClearwaterGrove.tscn", "the generated origin carries the explicit shared scene path")
	_check(origin.get("currentChunk", null) == beforeChunk, "the generated origin carries the exact current chunk")
	var guessedPath: String = sceneManager._resolveScenePath("wfc_location", { "location": "ClearwaterGroveExpeditionRuntimeCharacterization" })
	_check(!ResourceLoader.exists(guessedPath), "a shared-scene expedition id still cannot resolve from a string-only origin")
	_check(sceneManager._restoreShootoutOrigin(origin.duplicate(true)), "the current string-only origin starts a same-process restore")
	var restored = await _awaitGeneratedScene()
	var restoredReady: bool = restored != null and await _awaitGeneratedReady(restored)
	_check(restoredReady, "the generated origin restores its scene")
	if restoredReady:
		_check(restored.currentChunk == beforeChunk, "the same-process restore resumes the static session chunk")
		_check(str(restored.session.instanceId) == beforeSessionId, "the same-process restore reuses the static session id")
		_check(restored.getPlayer().global_position.distance_to(beforePosition) < 0.01, "the generated origin restores the player position")


func _awaitGeneratedScene():
	var deadline := Time.get_ticks_msec() + 16000
	while Time.get_ticks_msec() < deadline:
		if sceneManager != null and !sceneManager.transitioning:
			var scene: Node = sceneManager.get_current_scene()
			if scene != null and scene.has_method("isResumeReady"):
				return scene
		await get_tree().process_frame
	return null


func _awaitGeneratedReady(map) -> bool:
	var deadline := Time.get_ticks_msec() + 16000
	while Time.get_ticks_msec() < deadline and is_instance_valid(map) and !map.isResumeReady():
		await get_tree().process_frame
	return is_instance_valid(map) and map.isResumeReady()


func _cleanup() -> void:
	if sceneManager != null and is_instance_valid(sceneManager):
		var manager: Node = sceneManager
		manager.queue_free()
		if manager.is_inside_tree():
			await manager.tree_exited
	GeneratedLocations.releaseAllStaticSessions()
	Locations.resetForNewGame()
	Party.resetForNewGame()
	var music = get_node_or_null("/root/MusicPlayer")
	if music != null and music.has_method("shutdown"):
		music.shutdown()
	if Overworld._coordinates != null:
		Overworld._coordinates.dispose()
		Overworld._coordinates = null
	await get_tree().process_frame
	await get_tree().create_timer(0.1).timeout


func _check(condition: bool, message: String) -> bool:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
	return condition
