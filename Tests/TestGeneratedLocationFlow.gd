extends Node

## Scene-run proof of the generated-Location flow
## (Docs/System Design/Iterative/Generated Location Polish.md §15 Phase 1 exit gate).
##
## Covers deferred initialization, checkpoint readiness, discovery, camera
## limits, repeated safe crossings, persistent depletion, the explicit Overworld
## exit and Continue into the recorded chunk. Run as TestGeneratedLocationFlow.tscn.

const SceneManagerScene = preload("res://Nodes/Scene Manager/SceneManager.tscn")
const SAVE_PATH := "user://generated_location_flow_test.json"
const LOCATION := "Clearwater Grove"
const SESSION_SEED := 424242
const CHUNK_SIZE := Vector2i(24, 48)
## A small authored layout keeps the flow test fast; generation content is still
## identical to the production definition.
const LAYOUT := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1)]
const CROSSINGS := 20

var failures := 0
var sceneManager: Node
var session = null


func _ready() -> void:
	SaveGame.savePath = SAVE_PATH
	SaveGame.activeSlot = ""
	SaveGame.deleteSave()
	Locations.resetForNewGame()
	GeneratedLocations.releaseAllStaticSessions()
	session = GeneratedLocations.ensureStaticSession(LOCATION, "ClearwaterGrove", "Clearwater Grove", CHUNK_SIZE, Vector2i.ZERO)
	if session == null:
		printerr("FAIL: the generated session could not be created")
		get_tree().quit(1)
		return
	session.sessionSeed = SESSION_SEED
	session.setLayout(LAYOUT)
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
	print("--- Deferred initialization and checkpoint readiness ---")
	sceneManager.change_scene("wfc_location", { "location": LOCATION })
	var map = await _awaitScene()
	if !_check(map != null, "the generated Location scene loads"):
		return
	_check(map.has_method("isResumeReady"), "the map exposes resume readiness")
	_check(!map.isResumeReady(), "the scene is not resume-ready the moment it enters the tree")
	_check(!SaveGame.hasValidSave(), "no checkpoint is captured before the first chunk is displayed")
	var ready: bool = await _awaitReady(map)
	_check(ready, "the entry chunk becomes resume-ready")
	var saved := await _awaitCheckpoint()
	_check(saved, "the ready generated Location writes a checkpoint")
	_check(map.session != null and map.session.instanceId == session.instanceId, "the scene is bound to the recorded session")

	var resume: Dictionary = Locations.getResumeContext()
	_check(str(resume.get("sceneKey", "")) == "wfc_location", "the checkpoint resumes the generated Location")
	var resumeContext: Dictionary = resume.get("context", {})
	_check(str(resumeContext.get("generatedSessionId", "")) == session.instanceId, "the checkpoint records the session id")
	_check(resumeContext.get("currentChunk", null) == map.currentChunk, "the checkpoint records the current chunk")
	_check(session.isDiscovered(map.currentChunk), "the entry chunk is discovered by display")
	_check(!session.isDiscovered(Vector2i(1, 0)), "an unvisited neighbor stays undiscovered")
	_check(_hasLocationExit(map), "the entry chunk offers the explicit Overworld exit")
	_check(_cameraMatchesFootprint(map), "camera limits match the playable tile footprint")

	print("\n--- Repeated safe crossings ---")
	_check(await _physicalCrossing(map, "right"), "the real player body crosses through the right border sensor")
	_check(await _physicalCrossing(map, "left"), "the real player body crosses back through the left border sensor")
	_check(await _physicalCrossing(map, "bottom"), "the real player body crosses through the bottom border sensor")
	_check(await _physicalCrossing(map, "top"), "the real player body crosses back through the top border sensor")
	_check(await _crossingCycle(map, CROSSINGS), "%d repeated crossings each commit exactly one transition" % CROSSINGS)

	print("\n--- Discovery and depletion ---")
	var target := await _displayedHarvestable(map)
	if !_check(!target.is_empty(), "a generated interactable exists to deplete"):
		return
	var sourceId := str(target.source)
	_check(await _crossTo(map, Vector2i.ZERO), "the party returns to the entry chunk")
	_check(session.isDiscovered(Vector2i(1, 0)), "crossed chunks are discovered")
	var interactable = _worldInteractable(map, sourceId)
	_check(interactable != null, "the source is displayed before it is used")
	if interactable != null:
		interactable.used.emit(sourceId)
	_check(session.isHarvested(sourceId), "using a source depletes its stable id")
	_check(await _crossingCycle(map, 2), "the party leaves and returns after depleting")
	var revisited = _worldInteractable(map, sourceId)
	_check(revisited == null, "a depleted source is not displayed again")


	print("\n--- Recorded resume and explicit Overworld exit ---")
	await _waitForLayout(map)
	_check(_chunkHasRecord(map, GeneratedLocationSession.cellKey(target.chunk)), "the harvested chunk keeps its generated record")
	_check(map.session.isHarvested(sourceId), "depletion survives leaving the chunk")
	_check(await _crossTo(map, Vector2i(1, 0)), "the party crosses to a neighbor for the checkpoint")
	var recordedChunk: Vector2i = map.currentChunk
	var recordedPosition: Vector2 = map.getPlayer().position
	_check(Locations.captureResumeCheckpoint("wfc_location", recordedPosition), "a safe boundary captures the generated resume")
	_check(SaveGame.save().success, "the in-Location checkpoint saves")

	print("\n--- Continue restores the recorded chunk ---")
	_check(sceneManager.continueGame(), "Continue accepts the generated-Location checkpoint")
	var resumed = await _awaitCurrentScene()
	if !_check(resumed != null and await _awaitReady(resumed), "the resumed generated Location becomes ready"):
		return
	_check(resumed.currentChunk == recordedChunk, "Continue restores the recorded chunk")
	_check(_cellOf(resumed, recordedPosition) == _cellOf(resumed, resumed.getPlayer().position), "Continue restores the player cell")
	_check(resumed.session.isHarvested(sourceId), "depletion survives the reload")
	_check(resumed.session.sessionSeed == SESSION_SEED, "the restored session keeps its seed")
	_check(resumed.session.layoutChunks.size() == LAYOUT.size(), "the restored session keeps its authored layout")
	resumed = await _returnToEntryAndLeave(resumed)


## Leaves through the explicit Overworld exit and proves the return is not an
## automatic re-entry.
func _returnToEntryAndLeave(map):
	_check(await _crossTo(map, Vector2i.ZERO), "the party returns to the entry chunk for the exit")
	var spawnChunk: Vector2i = Overworld.spawnChunk
	var spawnTile: Vector2i = Overworld.spawnTile
	_check(await _activateExit(map), "the explicit exit leaves the Location")
	_check(sceneManager.currentSceneKey == "overworld", "the exit loads the Overworld")
	await _nextFrames(10)
	_check(sceneManager.currentSceneKey == "overworld", "returning does not immediately re-enter the Location")
	_check(Overworld.spawnChunk == spawnChunk and Overworld.spawnTile == spawnTile, "the Overworld return anchor is unchanged")
	return map


## Drives the production CharacterBody2D through an authored opening. This uses
## real input and physics, not the direct crossing handler.
func _physicalCrossing(map, direction: String) -> bool:
	var origin: Vector2i = map.currentChunk
	var destination: Vector2i = origin + HelperVariables.cardinalDirections[direction]
	var openBorder = map.generatedChunks[origin].get("openBorders", {}).get(direction, null)
	if openBorder == null:
		print("PHYSICAL CROSSING HAS NO OPENING direction=", direction, " chunk=", origin, " borders=", map.generatedChunks[origin].get("openBorders", {}))
		return false
	var actionName := ""
	match direction:
		"left":
			actionName = "MOVE_LEFT"
		"right":
			actionName = "MOVE_RIGHT"
		"top":
			actionName = "MOVE_UP"
		"bottom":
			actionName = "MOVE_DOWN"
	var player = map.getPlayer()
	player.position = map._map().map_to_local(openBorder.halfwayTile)
	player.paused = false
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_press(actionName)
	var deadline := Time.get_ticks_msec() + 4000
	while map.currentChunk == origin and Time.get_ticks_msec() < deadline:
		await get_tree().physics_frame
	Input.action_release(actionName)
	if map.currentChunk != destination:
		print("PHYSICAL CROSSING FAILED direction=", direction, " position=", player.position, " cell=", map._map().local_to_map(player.position))
		for area in map.get_node("Entities/Exits").get_children():
			print("  sensor=", area.name, " monitoring=", area.monitoring, " overlap=", area.overlaps_body(player))
		return false
	while map.getTransitionState() != 0 and Time.get_ticks_msec() < deadline:
		await get_tree().physics_frame
	if map.getTransitionState() != 0 or player.paused:
		print("PHYSICAL CROSSING DID NOT SETTLE direction=", direction, " chunk=", map.currentChunk, " state=", map.getTransitionState(), " paused=", player.paused, " requested=", map._requestedChunk)
	return map.getTransitionState() == 0 and !player.paused


## Alternates crossings between the entry chunk and its right neighbor, asserting
## one committed transition per request and a released lock afterwards.
func _crossingCycle(map, cycles: int) -> bool:
	var origin: Vector2i = map.currentChunk
	for index in cycles:
		var direction := "right" if origin == Vector2i.ZERO else "left"
		var destination: Vector2i = origin + HelperVariables.cardinalDirections[direction]
		if !_check(await _cross(map, direction), "crossing %d enters %s" % [index + 1, str(destination)]):
			return false
		origin = destination
	return true


func _cross(map, direction: String) -> bool:
	var player = map.getPlayer()
	var destination: Vector2i = map.currentChunk + HelperVariables.cardinalDirections[direction]
	map.checkIfChangeChunk(player, direction, HelperVariables.cardinalDirections[direction])
	var deadline := Time.get_ticks_msec() + 5000
	while map.currentChunk != destination and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	if map.currentChunk != destination:
		return false
	while map.getTransitionState() != 0 and Time.get_ticks_msec() < deadline:
		await get_tree().physics_frame
	if map.getTransitionState() != 0 or player.paused:
		return false
	var arrivalBorder := _opposite(direction)
	var placedTile: Vector2i = map.lastArrivalTile
	if _inwardDistance(placedTile, arrivalBorder, map.chunkSize) < 2:
		printerr("FAIL: arrival %s is not inward of the %s border" % [str(placedTile), arrivalBorder])
		return false
	if int(map.generatedChunks[destination].tiles.get(placedTile, -1)) != 1:
		printerr("FAIL: arrival %s is not walkable" % str(placedTile))
		return false
	var playerCell: Vector2i = map.get_node("Map").local_to_map(player.position)
	if !_insideGrid(playerCell, map.chunkSize):
		printerr("FAIL: the settled player is outside the grid (%s)" % str(playerCell))
		return false
	if _inwardDistance(playerCell, arrivalBorder, map.chunkSize) < 1:
		printerr("FAIL: the settled player is on the %s border line (%s)" % [arrivalBorder, str(playerCell)])
		return false
	for area in map.get_node("Entities/Exits").get_children():
		if area is Area2D and area.get_overlapping_bodies().has(player):
			printerr("FAIL: the player is still inside the %s crossing sensor" % str(area.name))
			return false
	return true


func _insideGrid(cell: Vector2i, chunkSize: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < chunkSize.x and cell.y < chunkSize.y


func _crossTo(map, destination: Vector2i) -> bool:
	var guard := 0
	while map.currentChunk != destination and guard < 8:
		guard += 1
		var direction := _directionBetween(map.currentChunk, destination)
		if direction == "" or !await _cross(map, direction):
			return false
	return map.currentChunk == destination



## Finds one recorded interactable in an adjacent chunk and moves the party there.
func _displayedHarvestable(map) -> Dictionary:
	await _waitForLayout(map)
	for chunk in LAYOUT:
		var record: Dictionary = map.generatedChunks.get(chunk, {})
		var placements: Dictionary = record.get("interactables", {})
		if placements.is_empty():
			continue
		var sourceId := str(placements.keys()[0])
		if !await _crossTo(map, chunk):
			continue
		if _worldInteractable(map, sourceId) == null:
			continue
		return { "chunk": chunk, "source": sourceId }
	return {}


func _waitForLayout(map) -> void:
	var deadline := Time.get_ticks_msec() + 20000
	while map.generatedChunks.size() < LAYOUT.size() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame


func _activateExit(map) -> bool:
	var exit = null
	for node in map.get_node("Entities/Interactables").get_children():
		if node.get("sourceId") == null and node.has_method("activate"):
			exit = node
			break
	if exit == null:
		var names := []
		for node in map.get_node("Entities/Interactables").get_children():
			names.append("%s(%s)" % [str(node.name), node.get_script().resource_path.get_file() if node.get_script() != null else "?"])
		printerr("FAIL: no exit target in chunk %s: %s" % [str(map.currentChunk), str(names)])
		return false
	var player = map.getPlayer()
	player.position = exit.position
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	if !is_instance_valid(exit):
		printerr("FAIL: the exit target was replaced before it could be used")
		return false
	if !exit.canActivate():
		printerr("FAIL: the exit is not activateable (nearby=%s, overlapping=%s, player=%s, exit=%s)" % [
			str(exit.playerNearby), str(exit.get_overlapping_bodies()), str(player.position), str(exit.position)
		])
		return false
	await _awaitTransitionEnd()
	exit.activate()
	var deadline := Time.get_ticks_msec() + 10000
	while sceneManager.currentSceneKey != "overworld" and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return sceneManager.currentSceneKey == "overworld"


func _hasLocationExit(map) -> bool:
	for node in map.get_node("Entities/Interactables").get_children():
		if node.get("sourceId") == null and node.has_method("activate"):
			return true
	return false


func _worldInteractable(map, sourceId: String):
	for node in map.get_node("Entities/Interactables").get_children():
		if str(node.get("sourceId")) == sourceId:
			return node
	return null


func _chunkHasRecord(map, chunkKey: String) -> bool:
	for chunk in map.session.layoutChunks:
		if GeneratedLocationSession.cellKey(chunk) == chunkKey:
			return map.session.hasChunkRecord(chunk)
	return false


func _cameraMatchesFootprint(map) -> bool:
	var tileMap: TileMap = map.get_node("Map")
	var camera: Camera2D = map.getPlayer().get_node_or_null("Camera2D")
	if tileMap == null or tileMap.tile_set == null or camera == null:
		return false
	var halfTile := Vector2(tileMap.tile_set.tile_size) * 0.5
	var minimum := Vector2(INF, INF)
	var maximum := Vector2(-INF, -INF)
	for cell in [
		Vector2i(0, 0),
		Vector2i(map.chunkSize.x - 1, 0),
		Vector2i(0, map.chunkSize.y - 1),
		Vector2i(map.chunkSize.x - 1, map.chunkSize.y - 1),
	]:
		var point := Vector2(tileMap.map_to_local(cell))
		minimum = Vector2(minf(minimum.x, point.x - halfTile.x), minf(minimum.y, point.y - halfTile.y))
		maximum = Vector2(maxf(maximum.x, point.x + halfTile.x), maxf(maximum.y, point.y + halfTile.y))
	return (
		camera.limit_left == floori(minimum.x) and camera.limit_top == floori(minimum.y) and
		camera.limit_right == ceili(maximum.x) and camera.limit_bottom == ceili(maximum.y)
	)


func _awaitScene():
	var deadline := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline:
		var scene: Node = sceneManager.get_current_scene() if sceneManager != null else null
		if scene != null and scene.has_method("isResumeReady"):
			return scene
		await get_tree().process_frame
	return null


func _awaitReady(map) -> bool:
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline and is_instance_valid(map) and !map.isResumeReady():
		await get_tree().process_frame
	return is_instance_valid(map) and map.isResumeReady()


## Waits for a completed scene transition and returns its live generated map, so
## a test never keeps a node the next transition is about to free.
func _awaitCurrentScene():
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		if sceneManager != null and !sceneManager.transitioning:
			var scene: Node = sceneManager.get_current_scene()
			if scene != null and scene.has_method("isResumeReady"):
				return scene
	return null


## The checkpoint is written after the fade-in that follows readiness.
func _awaitCheckpoint() -> bool:
	var deadline := Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < deadline and !SaveGame.hasValidSave():
		await get_tree().process_frame
	return SaveGame.hasValidSave()


## A scene transition owns the manager until its fade-in finishes; interaction
## requests during that window are ignored by design.
func _awaitTransitionEnd() -> void:
	var deadline := Time.get_ticks_msec() + 10000
	while sceneManager != null and sceneManager.transitioning and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame


func _nextFrames(count: int) -> void:
	for index in count:
		await get_tree().process_frame


func _cellOf(map, position: Vector2) -> Vector2i:
	return map.get_node("Map").local_to_map(position)


func _opposite(border: String) -> String:
	match border:
		"left":
			return "right"
		"right":
			return "left"
		"top":
			return "bottom"
		"bottom":
			return "top"
	return ""


func _directionBetween(from: Vector2i, to: Vector2i) -> String:
	var delta := to - from
	if delta == Vector2i(1, 0):
		return "right"
	if delta == Vector2i(-1, 0):
		return "left"
	if delta == Vector2i(0, 1):
		return "bottom"
	if delta == Vector2i(0, -1):
		return "top"
	return ""


func _inwardDistance(cell: Vector2i, border: String, size: Vector2i) -> int:
	match border:
		"left":
			return cell.x
		"right":
			return size.x - 1 - cell.x
		"top":
			return cell.y
		"bottom":
			return size.y - 1 - cell.y
	return 0


func _cleanup() -> void:
	if sceneManager != null and is_instance_valid(sceneManager):
		sceneManager.queue_free()
	GeneratedLocations.releaseAllStaticSessions()
	SaveGame.deleteSave()


func _check(condition: bool, message: String) -> bool:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
	return condition

