extends Node

## Production Clearwater Grove multi-hop exploration proof
## (Docs/System Design/Iterative/WFC Location Repair and Events Plan.md, WFC 4).
##
## Drives the real player body through a BFS route at least three logical chunks
## deep, proves uncached demand builds and discovery timing, revisits cached
## chunks, then Continues at the farthest chunk. Run as
## TestGeneratedLocationExploration.tscn.

const SceneManagerScene = preload("res://Nodes/Scene Manager/SceneManager.tscn")
const Characterization = preload("res://Location/Location Generation/Test/GenerationCharacterization.gd")
const TestStorage = preload("res://Tests/Support/TestStorage.gd")
const LOCATION := "Clearwater Grove"
const DEFINITION := "ClearwaterGrove"
const INPUT_SET := "Clearwater Grove"
const SESSION_SEED := 20261210
const CHUNK_SIZE := Vector2i(32, 64)
const MIN_ROUTE_DEPTH := 3
const BORDER_ORDER := ["right", "bottom", "left", "top"]
const CROSSING_TIMEOUT_MSEC := 20000
const GENERATION_TIMEOUT_MSEC := 30000
const MOVEMENT_ACTIONS := {
	"left": "MOVE_LEFT",
	"right": "MOVE_RIGHT",
	"top": "MOVE_UP",
	"bottom": "MOVE_DOWN",
}

var failures := 0
var sceneManager: Node
var map = null
var session = null
var discoveryEvents := []
var discoveryObservations := []
var arrivalEvents := []
var storage = null


func _ready() -> void:
	storage = TestStorage.new("TestGeneratedLocationExploration")
	storage.configure(SaveGame)
	_check(storage.isIsolated(SaveGame), "generated exploration uses the isolated test storage root")
	SaveGame.deleteSave()
	Locations.resetForNewGame()
	GeneratedLocations.releaseAllStaticSessions()
	session = GeneratedLocations.ensureStaticSession(
		LOCATION, DEFINITION, INPUT_SET, CHUNK_SIZE, Vector2i.ZERO)
	if session == null:
		printerr("FAIL: the Clearwater Grove static session could not be created")
		get_tree().quit(1)
		return
	session.sessionSeed = SESSION_SEED
	session.chunkDiscovered.connect(_onChunkDiscovered)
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
	print("--- Production Clearwater Grove layout and BFS route ---")
	sceneManager.change_scene("wfc_location", { "location": LOCATION })
	map = await _awaitScene()
	if !_check(map != null, "the production Clearwater Grove scene loads"):
		return
	if !_check(await _awaitReady(map), "the production Clearwater Grove entry becomes ready"):
		return
	await _awaitTransitionEnd()
	_trackMap(map)
	session = map.session
	if !_check(session != null and map.session == session, "the production session is bound to the scene"):
		return
	_check(session.definitionId == DEFINITION, "the exploration uses the production ClearwaterGrove definition")
	_check(session.inputSetId == INPUT_SET, "the exploration uses the Clearwater Grove WFC input set")
	_check(session.sessionSeed == SESSION_SEED, "the exploration session keeps its production seed")
	_check(session.chunkSize == CHUNK_SIZE, "the exploration session uses the production 32x64 chunk size")
	_check(map.currentChunk == session.entryChunk, "the entry chunk is the displayed chunk")
	_check(session.layoutChunks.size() > 1, "the production layout generates multiple logical chunks")
	_check(session.discoveredChunks == { map.currentChunk: true }, "only the displayed entry chunk is discovered initially")
	_check(discoveryEvents == [map.currentChunk], "the entry display emits one discovery signal")

	var route := _bfsRoute(session, MIN_ROUTE_DEPTH)
	if !_check(!route.chunks.is_empty(), "a logical BFS route at least three edges deep exists"):
		return
	print("exploration route depth=%d chunks=%s directions=%s" % [
		int(route.depth), str(route.chunks), str(route.directions),
	])
	_check(int(route.depth) >= MIN_ROUTE_DEPTH, "the selected route reaches at least three logical edges from the entry")
	_check(route.chunks[0] == session.entryChunk, "the BFS route starts at the entry chunk")
	_check(route.chunks.size() == int(route.depth) + 1, "the route contains one chunk per BFS edge")
	for index in range(route.directions.size()):
		_check(
			route.chunks[index + 1] == route.chunks[index] + HelperVariables.cardinalDirections[route.directions[index]],
			"BFS step %d moves %s to %s" % [index + 1, route.directions[index], str(route.chunks[index + 1])]
		)

	print("\n--- Entry idle locality ---")
	var entryNeighbors := _logicalNeighborhood(session, map.currentChunk)
	var entryExpected := 1 + entryNeighbors.size()
	if !_check(await _awaitGenerationIdle(map, GENERATION_TIMEOUT_MSEC), "entry generation settles to idle"):
		return
	_check(map.generatedChunks.size() == entryExpected, "entry idle generation covers only the current chunk and its neighbors (%d of %d)" % [
		map.generatedChunks.size(), entryExpected,
	])
	_check(map.generatedChunks.size() < session.layoutChunks.size(), "entry idle generation does not eagerly build the full layout")
	for index in range(2, route.chunks.size()):
		_check(!map.generatedChunks.has(route.chunks[index]), "deeper route chunk %s stays ungenerated at entry idle" % str(route.chunks[index]))

	print("\n--- Multi-hop forward exploration ---")
	var forwardEventsBefore := discoveryEvents.size()
	for index in range(route.directions.size()):
		var origin: Vector2i = route.chunks[index]
		var destination: Vector2i = route.chunks[index + 1]
		var direction: String = route.directions[index]
		if !_check(map.currentChunk == origin, "route step %d starts at %s" % [index + 1, str(origin)]):
			return
		if !_check(!session.isDiscovered(destination), "route destination %s is undiscovered before display" % str(destination)):
			return
		if index > 0:
			var queued: bool = map._queuedChunks.has(destination) or map._inFlightChunks.values().has(destination)
			_check(queued and !map.generatedChunks.has(destination), "arrival at %s queues next route chunk %s for demand generation" % [
				str(origin), str(destination),
			])
		var wasCached: bool = map.generatedChunks.has(destination)
		if index == 0:
			_check(wasCached, "the first route chunk is cached from the entry neighborhood")
		else:
			_check(!wasCached, "route step %d enters uncached chunk %s that must build on demand" % [index + 1, str(destination)])
			_check(!map.session.hasChunkRecord(destination), "no stale session record exists for uncached destination %s" % str(destination))
		var recordBefore: String = _recordDigest(map.generatedChunks.get(destination, {})) if wasCached else ""
		var sessionRecordBefore: String = _recordDigest(session.getChunkRecord(destination)) if wasCached else ""
		var wasDiscovered: bool = session.isDiscovered(destination)
		var discoveryCountBefore := discoveryEvents.size()
		var observationCountBefore := discoveryObservations.size()
		var arrivalsBefore := arrivalEvents.size()
		if !_check(await _physicalCrossing(map, direction, destination), "the real player crosses %s into %s" % [direction, str(destination)]):
			return
		_check(arrivalEvents.size() == arrivalsBefore + 1 and arrivalEvents.back() == destination, "crossing into %s emits exactly one arrival" % str(destination))
		_check(map.currentChunk == destination, "the displayed chunk is %s after the fade" % str(destination))
		_check(map.getTransitionState() == LocationMapBase.TransitionState.ACTIVE, "the crossing settles to ACTIVE at %s" % str(destination))
		_check(session.isDiscovered(destination), "the displayed destination %s is discovered" % str(destination))
		_check(discoveryEvents.size() == discoveryCountBefore + 1 and discoveryEvents.back() == destination, "displaying %s emits exactly one discovery signal" % str(destination))
		_check(discoveryObservations.size() == observationCountBefore + 1, "discovery for %s is observed after generation" % str(destination))
		var observation: Dictionary = discoveryObservations.back() if discoveryObservations.size() > observationCountBefore else {}
		_check(
			not observation.is_empty() and observation.chunk == destination and observation.current == destination and
			bool(observation.generated) and int(observation.state) == LocationMapBase.TransitionState.COMMITTING and
			int(observation.cells) > 0,
			"discovery for %s occurs only after its record and terrain are displayed" % str(destination)
		)
		_check(map.generatedChunks.has(destination) and session.hasChunkRecord(destination), "destination %s has map and session records" % str(destination))
		_check(
			_recordDigest(map.generatedChunks.get(destination, {})) == _recordDigest(session.getChunkRecord(destination)),
			"map and session records agree for %s" % str(destination)
		)
		if wasCached:
			_check(
				_recordDigest(map.generatedChunks[destination]) == recordBefore and
				_recordDigest(session.getChunkRecord(destination)) == sessionRecordBefore,
				"cached chunk %s is not overwritten" % str(destination)
			)
		else:
			_check(!wasDiscovered, "uncached destination %s had no prior discovery" % str(destination))
			_check(map.buildStats.size() > 0, "the uncached destination %s has build statistics" % str(destination))
	_check(
		discoveryEvents.size() == forwardEventsBefore + route.directions.size(),
		"the forward route emits exactly one discovery per new chunk"
	)


	if !_check(await _awaitGenerationIdle(map, GENERATION_TIMEOUT_MSEC), "route generation settles to idle"):
		return
	await _nextFrames(2)
	_check(arrivalEvents.size() == route.directions.size(), "the forward route emits only one arrival per crossing with no second crossings after fades")

	var expectedDiscovered := {}
	for chunk in route.chunks:
		expectedDiscovered[chunk] = true
	_check(session.discoveredChunks == expectedDiscovered, "only the visited route chunks are discovered")
	var buildCounts := _buildCounts(map)
	var duplicateBuilds := []
	for chunk in buildCounts:
		if int(buildCounts[chunk]) > 1:
			duplicateBuilds.append(chunk)
	_check(duplicateBuilds.is_empty(), "no chunk is built more than once during exploration")
	_check(map.buildStats.size() == map.generationStartCount, "every started build finishes exactly once")
	for chunk in route.chunks:
		_check(int(buildCounts.get(chunk, 0)) == 1, "route chunk %s is built exactly once" % str(chunk))
		_check(map.generatedChunks.has(chunk), "route chunk %s keeps a generated map record" % str(chunk))
		_check(session.hasChunkRecord(chunk), "route chunk %s keeps a generated session record" % str(chunk))
		_check(
			_recordDigest(map.generatedChunks[chunk]) == _recordDigest(session.getChunkRecord(chunk)),
			"map and session records stay equal for %s" % str(chunk)
		)
	_check(map.generatedChunks.size() == map.buildStats.size(), "every completed build remains cached")
	_check(map.generatedChunks.size() < session.layoutChunks.size(), "the route leaves distant layout chunks ungenerated (%d of %d)" % [
		map.generatedChunks.size(), session.layoutChunks.size(),
	])

	var routeRecordsBeforeRevisit: Dictionary = _recordDigests(map.generatedChunks, route.chunks)
	var sessionRecordsBeforeRevisit: Dictionary = _sessionRecordDigests(session, route.chunks)
	var discoveredBeforeRevisit: Dictionary = session.discoveredChunks.duplicate()
	var discoveryEventsBeforeRevisit: Array = discoveryEvents.duplicate()
	var buildsBeforeRevisit: int = map.generationStartCount
	var statsBeforeRevisit: int = map.buildStats.size()
	var arrivalsBeforeRevisit := arrivalEvents.size()

	print("\n--- Cached route revisit ---")
	var cursor: int = route.chunks.size() - 1
	while cursor > 1:
		var backDirection := _opposite(route.directions[cursor - 1])
		var backDestination: Vector2i = route.chunks[cursor - 1]
		var before := arrivalEvents.size()
		if !_check(await _physicalCrossing(map, backDirection, backDestination), "cached revisit crosses %s into %s" % [backDirection, str(backDestination)]):
			return
		_check(arrivalEvents.size() == before + 1 and arrivalEvents.back() == backDestination, "cached revisit into %s emits one arrival" % str(backDestination))
		_check(map.currentChunk == backDestination, "cached revisit displays %s" % str(backDestination))
		_check(map.generationStartCount == buildsBeforeRevisit, "cached revisit into %s starts no build" % str(backDestination))
		_check(discoveryEvents.size() == discoveryEventsBeforeRevisit.size(), "cached revisit into %s emits no discovery" % str(backDestination))
		cursor -= 1
	for index in range(1, route.chunks.size() - 1):
		var destination: Vector2i = route.chunks[index + 1]
		var direction: String = route.directions[index]
		var before := arrivalEvents.size()
		if !_check(await _physicalCrossing(map, direction, destination), "cached return crosses %s into %s" % [direction, str(destination)]):
			return
		_check(arrivalEvents.size() == before + 1 and arrivalEvents.back() == destination, "cached return into %s emits one arrival" % str(destination))
		_check(map.currentChunk == destination, "cached return displays %s" % str(destination))
		_check(map.generationStartCount == buildsBeforeRevisit, "cached return into %s starts no build" % str(destination))
		_check(discoveryEvents.size() == discoveryEventsBeforeRevisit.size(), "cached return into %s emits no discovery" % str(destination))
	await _nextFrames(2)
	var revisitCrossings: int = 2 * (route.chunks.size() - 2)
	_check(arrivalEvents.size() == arrivalsBeforeRevisit + revisitCrossings, "cached revisits emit exactly one arrival per crossing with no second crossings after fades")
	_check(discoveryEvents == discoveryEventsBeforeRevisit, "cached revisits emit no discovery signals")
	_check(session.discoveredChunks == discoveredBeforeRevisit, "cached revisits keep discovery unchanged")
	_check(map.generationStartCount == buildsBeforeRevisit, "cached revisits start no builds")
	_check(map.buildStats.size() == statsBeforeRevisit, "cached revisits add no build statistics")
	_check(map.isGenerationIdle(), "cached revisits leave generation idle")
	_check(_recordDigests(map.generatedChunks, route.chunks) == routeRecordsBeforeRevisit, "cached revisits do not overwrite map records")
	_check(_sessionRecordDigests(session, route.chunks) == sessionRecordsBeforeRevisit, "cached revisits do not overwrite session records")
	_check(map.currentChunk == route.chunks[route.chunks.size() - 1], "the route returns to the farthest chunk before saving")


	print("\n--- Save and Continue at the farthest chunk ---")
	var recordedChunk: Vector2i = map.currentChunk
	var recordedPosition: Vector2 = map.getPlayer().position
	var recordedSessionId: String = session.instanceId
	var recordedSeed: int = session.sessionSeed
	var recordedLayout: Array = session.layoutChunks.duplicate()
	var recordedDiscovered: Dictionary = session.discoveredChunks.duplicate()
	var recordedFarthestDigest := _recordDigest(map.generatedChunks.get(recordedChunk, {}))
	_check(Locations.captureResumeCheckpoint("wfc_location", recordedPosition), "a safe boundary captures the generated resume at the farthest chunk")
	_check(SaveGame.save().success, "the exploration checkpoint saves")
	var resumeContext: Dictionary = Locations.getResumeContext()
	_check(str(resumeContext.get("sceneKey", "")) == "wfc_location", "the exploration checkpoint resumes the generated Location")
	var savedContext: Dictionary = resumeContext.get("context", {})
	_check(str(savedContext.get("generatedSessionId", "")) == recordedSessionId, "the checkpoint records the exploration session id")
	_check(savedContext.get("currentChunk", null) == recordedChunk, "the checkpoint records the farthest chunk")

	_check(sceneManager.continueGame(), "Continue accepts the exploration checkpoint")
	var resumed = await _awaitCurrentScene()
	if !_check(resumed != null and await _awaitReady(resumed), "the resumed exploration Location becomes ready"):
		return
	await _awaitTransitionEnd()
	map = resumed
	arrivalEvents.clear()
	session = resumed.session
	if !_check(session != null, "Continue restores an owned generated session"):
		return
	_check(resumed.currentChunk == recordedChunk, "Continue restores the farthest chunk")
	_check(session.currentChunk == recordedChunk, "the restored session records the farthest chunk")
	_check(session.instanceId == recordedSessionId, "Continue restores the same generated session id")
	_check(session.sessionSeed == recordedSeed, "Continue restores the same session seed")
	_check(session.layoutChunks == recordedLayout, "Continue restores the same logical layout")
	_check(session.discoveredChunks == recordedDiscovered, "Continue restores the exact persisted discovery")
	_check(session.isDiscovered(recordedChunk), "the farthest chunk is discovered after Continue")
	_check(_cellOf(resumed, recordedPosition) == _cellOf(resumed, resumed.getPlayer().position), "Continue restores the recorded player cell")
	_check(resumed.getPlayer().position.is_equal_approx(recordedPosition), "Continue restores the recorded player position")
	_check(resumed.generatedChunks.has(recordedChunk), "Continue generates the recorded farthest chunk")
	_check(
		_recordDigest(resumed.generatedChunks.get(recordedChunk, {})) == recordedFarthestDigest,
		"Continue regenerates the same farthest chunk record"
	)
	var resumedNeighbors := _logicalNeighborhood(session, recordedChunk)
	var resumedExpected := 1 + resumedNeighbors.size()
	if !_check(await _awaitGenerationIdle(resumed, GENERATION_TIMEOUT_MSEC), "resumed neighborhood generation settles"):
		return
	_check(resumed.generatedChunks.size() == resumedExpected, "Continue idle generation covers only the restored chunk and its neighbors (%d of %d)" % [
		resumed.generatedChunks.size(), resumedExpected,
	])
	_check(resumed.generatedChunks.size() < session.layoutChunks.size(), "Continue does not eagerly generate the full layout")
	print("exploration completed: depth=%d chunks=%s directions=%s generated_at_resume=%d" % [
		int(route.depth), str(route.chunks), str(route.directions), resumed.generatedChunks.size(),
	])


func _bfsRoute(sessionValue, minimumDepth: int) -> Dictionary:
	var start: Vector2i = sessionValue.entryChunk
	var depths := { start: 0 }
	var parents := {}
	var queue: Array = [start]
	var head := 0
	while head < queue.size():
		var current: Vector2i = queue[head]
		head += 1
		for direction in BORDER_ORDER:
			var neighbor: Vector2i = current + HelperVariables.cardinalDirections[direction]
			if !sessionValue.hasChunk(neighbor) or depths.has(neighbor):
				continue
			depths[neighbor] = int(depths[current]) + 1
			parents[neighbor] = { "from": current, "direction": direction }
			queue.append(neighbor)
	var candidates := []
	for chunkValue in depths:
		var chunk: Vector2i = chunkValue
		var depth := int(depths[chunk])
		if depth < minimumDepth:
			continue
		var directions := []
		var cursor := chunk
		while cursor != start:
			var parent: Dictionary = parents[cursor]
			directions.push_front(str(parent.direction))
			cursor = parent.from
		var unique := {}
		for direction in directions:
			unique[direction] = true
		candidates.append({
			"chunk": chunk,
			"depth": depth,
			"directions": directions,
			"distinct": unique.size(),
		})
	if candidates.is_empty():
		return { "chunks": [], "directions": [], "depth": -1 }
	candidates.sort_custom(func(a, b):
		if int(a.depth) != int(b.depth):
			return int(a.depth) < int(b.depth)
		var aPositive: int = 0 if str(a.directions[0]) in ["right", "bottom"] else 1
		var bPositive: int = 0 if str(b.directions[0]) in ["right", "bottom"] else 1
		if aPositive != bPositive:
			return aPositive < bPositive
		if int(a.distinct) != int(b.distinct):
			return int(a.distinct) > int(b.distinct)
		if a.chunk.x != b.chunk.x:
			return a.chunk.x < b.chunk.x
		return a.chunk.y < b.chunk.y
	)
	var best: Dictionary = candidates[0]
	var chunks := [start]
	var cursor: Vector2i = start
	for direction in best.directions:
		cursor += HelperVariables.cardinalDirections[str(direction)]
		chunks.append(cursor)
	return { "chunks": chunks, "directions": best.directions, "depth": int(best.depth) }


func _logicalNeighborhood(sessionValue, chunk: Vector2i) -> Array:
	var neighbors := []
	var open: Dictionary = sessionValue.openNeighbors(chunk)
	for border in BORDER_ORDER:
		var neighbor = open.get(border, null)
		if neighbor is Vector2i:
			neighbors.append(neighbor)
	return neighbors


func _buildCounts(mapValue) -> Dictionary:
	var counts := {}
	for sample in mapValue.buildStats:
		var chunk: Vector2i = sample.get("chunk", Vector2i(-999, -999))
		counts[chunk] = int(counts.get(chunk, 0)) + 1
	return counts


func _recordDigest(record: Dictionary) -> String:
	if record.is_empty():
		return ""
	return Characterization.digest(record)


func _recordDigests(records: Dictionary, chunks: Array) -> Dictionary:
	var digests := {}
	for chunkValue in chunks:
		var chunk: Vector2i = chunkValue
		digests[str(chunk)] = _recordDigest(records.get(chunk, {}))
	return digests


func _sessionRecordDigests(sessionValue, chunks: Array) -> Dictionary:
	var digests := {}
	for chunkValue in chunks:
		var chunk: Vector2i = chunkValue
		digests[str(chunk)] = _recordDigest(sessionValue.getChunkRecord(chunk))
	return digests


func _onChunkDiscovered(chunk: Vector2i) -> void:
	discoveryEvents.append(chunk)
	if map == null or !is_instance_valid(map):
		return
	discoveryObservations.append({
		"chunk": chunk,
		"current": map.currentChunk,
		"state": map.getTransitionState(),
		"generated": map.generatedChunks.has(chunk),
		"cells": map.get_node("Map").get_used_cells(0).size(),
	})


func _physicalCrossing(mapValue, direction: String, destination: Vector2i) -> bool:
	var origin: Vector2i = mapValue.currentChunk
	var directionVector: Vector2i = HelperVariables.cardinalDirections[direction]
	if !_check(destination == origin + directionVector, "crossing %s leads to expected destination %s" % [direction, str(destination)]):
		return false
	var openBorder = mapValue.generatedChunks.get(origin, {}).get("openBorders", {}).get(direction, null)
	if !_check(openBorder != null, "chunk %s authors a %s opening" % [str(origin), direction]):
		return false
	var actionName := str(MOVEMENT_ACTIONS[direction])
	var wasDiscovered: bool = mapValue.session.isDiscovered(destination)
	var player = mapValue.getPlayer()
	player.position = mapValue._map().map_to_local(openBorder.halfwayTile)
	player.paused = false
	await get_tree().physics_frame
	await get_tree().physics_frame
	var transition = mapValue.get_node_or_null("ChunkTransition")
	var releaseHeldMovement := func():
		Input.action_release(actionName)
	if transition != null:
		transition.fade_in_finished.connect(releaseHeldMovement, CONNECT_ONE_SHOT)
	Input.action_press(actionName)
	var deadline := Time.get_ticks_msec() + CROSSING_TIMEOUT_MSEC
	var prematureDiscovery := false
	while mapValue.currentChunk == origin and Time.get_ticks_msec() < deadline:
		await get_tree().physics_frame
		if !wasDiscovered and mapValue.session.isDiscovered(destination):
			prematureDiscovery = true
	if mapValue.currentChunk != destination:
		Input.action_release(actionName)
		if transition != null and transition.fade_in_finished.is_connected(releaseHeldMovement):
			transition.fade_in_finished.disconnect(releaseHeldMovement)
		print("CROSSING FAILED direction=%s origin=%s destination=%s current=%s state=%d paused=%s" % [
			direction, str(origin), str(destination), str(mapValue.currentChunk),
			mapValue.getTransitionState(), str(player.paused),
		])
		return false
	while mapValue.getTransitionState() != LocationMapBase.TransitionState.ACTIVE and Time.get_ticks_msec() < deadline:
		await get_tree().physics_frame
	Input.action_release(actionName)
	if transition != null and transition.fade_in_finished.is_connected(releaseHeldMovement):
		transition.fade_in_finished.disconnect(releaseHeldMovement)
	if !_check(!prematureDiscovery, "destination %s stays undiscovered until its display commits" % str(destination)):
		return false
	if !_check(mapValue.currentChunk == destination, "the player settles in %s" % str(destination)):
		return false
	if !_check(mapValue.getTransitionState() == LocationMapBase.TransitionState.ACTIVE and !player.paused, "the real crossing into %s restores control" % str(destination)):
		return false
	return true


func _trackMap(trackedMap) -> void:
	map = trackedMap
	arrivalEvents.clear()
	if trackedMap != null and is_instance_valid(trackedMap) and trackedMap.has_signal("chunkArrived"):
		trackedMap.chunkArrived.connect(_onChunkArrived)


func _onChunkArrived(chunk: Vector2i) -> void:
	arrivalEvents.append(chunk)


func _awaitScene():
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		var scene: Node = sceneManager.get_current_scene() if sceneManager != null else null
		if scene != null and scene.has_method("isResumeReady"):
			return scene
		await get_tree().process_frame
	return null


func _awaitReady(activeMap) -> bool:
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline and is_instance_valid(activeMap) and !activeMap.isResumeReady():
		await get_tree().process_frame
	return is_instance_valid(activeMap) and activeMap.isResumeReady()


func _awaitCurrentScene():
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		if sceneManager != null and !sceneManager.transitioning:
			var scene: Node = sceneManager.get_current_scene()
			if scene != null and scene.has_method("isResumeReady"):
				return scene
	return null


func _awaitTransitionEnd() -> void:
	var deadline := Time.get_ticks_msec() + 10000
	while sceneManager != null and sceneManager.transitioning and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame


func _awaitGenerationIdle(activeMap, timeoutMsec: int) -> bool:
	var deadline := Time.get_ticks_msec() + timeoutMsec
	while is_instance_valid(activeMap) and !activeMap.isGenerationIdle() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return is_instance_valid(activeMap) and activeMap.isGenerationIdle()


func _nextFrames(count: int) -> void:
	for index in count:
		await get_tree().process_frame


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


func _cellOf(activeMap, position: Vector2) -> Vector2i:
	return activeMap.get_node("Map").local_to_map(position)


func _cleanup() -> void:
	map = null
	if sceneManager != null and is_instance_valid(sceneManager):
		var manager = sceneManager
		manager.queue_free()
		if manager.is_inside_tree():
			await manager.tree_exited
	GeneratedLocations.releaseAllStaticSessions()
	SaveGame.deleteSave()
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


func _check(condition: bool, message: String) -> bool:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
	return condition
