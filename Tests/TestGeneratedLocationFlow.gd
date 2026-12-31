extends Node

## Scene-run proof of the generated-Location flow
## (Docs/System Design/Iterative/Generated Location Polish.md §15 Phase 1 exit gate).
##
## Covers deferred initialization, checkpoint readiness, discovery, camera
## limits, repeated safe crossings, persistent depletion, the explicit Overworld
## exit and Continue into the recorded chunk. Run as TestGeneratedLocationFlow.tscn.

const SceneManagerScene = preload("res://Nodes/Scene Manager/SceneManager.tscn")
const Characterization = preload("res://Location/Location Generation/Test/GenerationCharacterization.gd")
const GeometryScript = preload("res://Location/Location Generation/Chunk Generation/ChunkGeometry.gd")
const TestStorage = preload("res://Tests/Support/TestStorage.gd")
const LOCATION := "Clearwater Grove"
const SESSION_SEED := 424242
const CHUNK_SIZE := Vector2i(32, 64)
## A small authored layout keeps the flow test fast; generation content is still
## identical to the production definition.
const LAYOUT := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1)]
const CROSSINGS := 20

var failures := 0
var sceneManager: Node
var session = null
var discoveryEvents := []
var storage = null


func _ready() -> void:
	storage = TestStorage.new("TestGeneratedLocationFlow")
	storage.configure(SaveGame)
	_check(storage.isIsolated(SaveGame), "generated location flow uses the isolated test storage root")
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
	session.chunkDiscovered.connect(func(chunk): discoveryEvents.append(chunk))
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
	_check(map.chunkSize == CHUNK_SIZE and map.session.chunkSize == CHUNK_SIZE, "the production scene uses the new 32x64 session size")
	var overview = map.get_node_or_null("LocationOverviewMap")
	_check(overview != null and map.getOverviewMap() == overview, "the generated scene binds its overview layer")
	_check(overview != null and overview.session == session, "the overview reads the same session")
	if overview == null:
		return
	_check(overview != null and overview.graph.visibleNodeCount() == 1, "the overview starts with only the displayed entry chunk")
	var openedRecord := Characterization.digest(map.generatedChunks.get(map.currentChunk, {}))
	var openedDiscovery: Dictionary = session.discoveredChunks.duplicate()
	await _press_action("TOGGLE_LOCATION_MAP")
	_check(map.isOverviewOpen() and overview.isOpen, "TOGGLE_LOCATION_MAP opens the production overview")
	_check(map.getPlayer().paused and map.blocksJournal(), "the production overview owns modal control")
	await _press_action("ui_cancel")
	_check(!map.isOverviewOpen() and !overview.isOpen and !map.getPlayer().paused, "closing the production overview restores control")
	_check(sceneManager.currentSceneKey == "wfc_location", "ui_cancel closes only the overview, not the Location")
	_check(Characterization.digest(map.generatedChunks.get(map.currentChunk, {})) == openedRecord, "opening the overview never changes the displayed chunk record")
	_check(session.discoveredChunks == openedDiscovery, "opening the overview never changes discovery")

	var resume: Dictionary = Locations.getResumeContext()
	_check(str(resume.get("sceneKey", "")) == "wfc_location", "the checkpoint resumes the generated Location")
	var resumeContext: Dictionary = resume.get("context", {})
	_check(str(resumeContext.get("generatedSessionId", "")) == session.instanceId, "the checkpoint records the session id")
	_check(resumeContext.get("currentChunk", null) == map.currentChunk, "the checkpoint records the current chunk")
	_check(session.isDiscovered(map.currentChunk), "the entry chunk is discovered by display")
	_check(discoveryEvents == [map.currentChunk], "the entry display emits exactly one discovery signal")
	_check(!session.isDiscovered(Vector2i(1, 0)), "an unvisited neighbor stays undiscovered")
	_check(_hasLocationExit(map), "the entry chunk offers the explicit Overworld exit")
	_check(_entranceIndicatorsValid(map), "the entry chunk displays one looping indicator on every playable opening tile")
	_check(_cameraMatchesFootprint(map), "camera limits match the playable tile footprint")
	_check(_renderedTerrainCoversCamera(map), "non-tree padding is clipped and the outer tree band covers the camera")
	_check(await _demandSchedulingCheck(map), "demand generation stays local at idle")
	_check(discoveryEvents == [map.currentChunk], "neighbor generation emits no discovery signal")
	_check(await _uncachedCrossingCheck(map), "an uncached crossing prepares its destination and neighborhood")
	_check(await _invalidBackgroundResultCheck(map), "an invalid background result does not corrupt the displayed chunk")
	_check(await _fadeSequenceCheck(map, "right", false), "a cached crossing fades out and in around a settled arrival")
	if !_check(await _cross(map, "left"), "the cached fade proof returns to the entry chunk"):
		return
	_check(await _failedCrossingCheck(map), "a failed destination build recovers the origin and restores control")

	print("\n--- Repeated safe crossings ---")
	_check(await _physicalCrossing(map, "right"), "the real player body crosses through the right border sensor")
	_check(await _physicalCrossing(map, "left"), "the real player body crosses back through the left border sensor")
	_check(await _physicalCrossing(map, "bottom"), "the real player body crosses through the bottom border sensor")
	_check(await _physicalCrossing(map, "top"), "the real player body crosses back through the top border sensor")
	_check(await _crossingCycle(map, CROSSINGS), "%d repeated crossings each commit exactly one transition" % CROSSINGS)
	_check(await _deterministicArrivalCheck(map), "repeated A->B and B->A crossings select the same tiles and map_to_local positions")
	_check(_entranceIndicatorsValid(map), "revisiting the entry chunk reconstructs the exact entrance indicators")

	print("\n--- Discovery and depletion ---")
	var target := await _displayedHarvestable(map)
	if !_check(!target.is_empty(), "a generated interactable exists to deplete"):
		return
	var sourceId := str(target.source)
	_check(await _crossTo(map, Vector2i.ZERO), "the party returns to the entry chunk")
	_check(session.isDiscovered(Vector2i(1, 0)), "crossed chunks are discovered")
	var vegetationBeforeRevisit := _vegetationSnapshot(map)
	var interactable = _worldInteractable(map, sourceId)
	_check(interactable != null, "the source is displayed before it is used")
	if interactable != null:
		interactable.used.emit(sourceId)
	_check(session.isHarvested(sourceId), "using a source depletes its stable id")
	_check(await _crossingCycle(map, 2), "the party leaves and returns after depleting")
	_check(_vegetationSnapshot(map) == vegetationBeforeRevisit, "depleting and revisiting a chunk reproduces its exact vegetation")
	var revisited = _worldInteractable(map, sourceId)
	_check(revisited == null, "a depleted source is not displayed again")


	print("\n--- Recorded resume and explicit Overworld exit ---")
	await _waitForLayout(map)
	_check(_chunkHasRecord(map, GeneratedLocationSession.cellKey(target.chunk)), "the harvested chunk keeps its generated record")
	var vegetationBeforeResume := _vegetationSnapshot(map)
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
	_check(_entranceIndicatorsValid(resumed), "Continue reconstructs the recorded chunk's entrance indicators")
	_check(_renderedTerrainCoversCamera(resumed), "Continue restores clipped terrain inside its covering tree border")
	_check(_cellOf(resumed, recordedPosition) == _cellOf(resumed, resumed.getPlayer().position), "Continue restores the player cell")
	_check(resumed.session.isHarvested(sourceId), "depletion survives the reload")
	_check(resumed.session.sessionSeed == SESSION_SEED, "the restored session keeps its seed")
	_check(resumed.session.layoutChunks.size() == LAYOUT.size(), "the restored session keeps its authored layout")
	await _waitForLayout(resumed)
	_check(_vegetationSnapshot(resumed) == vegetationBeforeResume, "Continue reproduces the exact vegetation after a scene restart")
	resumed = await _returnToEntryAndLeave(resumed, vegetationBeforeResume)


## Leaves through the explicit Overworld exit and proves the return is not an
## automatic re-entry.
func _returnToEntryAndLeave(map, expectedVegetation: Dictionary):
	_check(await _crossTo(map, Vector2i.ZERO), "the party returns to the entry chunk for the exit")
	var spawnChunk: Vector2i = Overworld.spawnChunk
	var spawnTile: Vector2i = Overworld.spawnTile
	_check(await _activateExit(map), "the explicit exit leaves the Location")
	_check(sceneManager.currentSceneKey == "overworld", "the exit loads the Overworld")
	await _nextFrames(10)
	_check(sceneManager.currentSceneKey == "overworld", "returning does not immediately re-enter the Location")
	_check(Overworld.spawnChunk == spawnChunk and Overworld.spawnTile == spawnTile, "the Overworld return anchor is unchanged")
	await _awaitTransitionEnd()
	Locations.currentLocation = LOCATION
	sceneManager.change_scene("wfc_location", { "location": LOCATION })
	var reentered = await _awaitScene()
	if !_check(reentered != null and await _awaitReady(reentered), "the Location re-enters through the production scene path"):
		return map
	await _waitForLayout(reentered)
	_check(_entranceIndicatorsValid(reentered), "re-entering the Location reconstructs the entrance indicators")
	_check(_vegetationSnapshot(reentered) == expectedVegetation, "re-entering the Location reproduces the exact vegetation")
	return reentered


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
	var transition = map.get_node_or_null("ChunkTransition")
	var releaseHeldMovement := func():
		Input.action_release(actionName)
	if transition != null:
		transition.fade_in_finished.connect(releaseHeldMovement, CONNECT_ONE_SHOT)
	Input.action_press(actionName)
	var deadline := Time.get_ticks_msec() + 4000
	while map.currentChunk == origin and Time.get_ticks_msec() < deadline:
		await get_tree().physics_frame
	if map.currentChunk != destination:
		Input.action_release(actionName)
		print("PHYSICAL CROSSING FAILED direction=", direction, " position=", player.position, " cell=", map._map().local_to_map(player.position))
		for area in map.get_node("Entities/Exits").get_children():
			print("  sensor=", area.name, " monitoring=", area.monitoring, " overlap=", area.overlaps_body(player))
		return false
	var heldLockValid := true
	while map.getTransitionState() != 0 and Time.get_ticks_msec() < deadline:
		await get_tree().physics_frame
		if map.getTransitionState() != 0 and !player.paused:
			heldLockValid = false
	Input.action_release(actionName)
	if transition != null and transition.fade_in_finished.is_connected(releaseHeldMovement):
		transition.fade_in_finished.disconnect(releaseHeldMovement)
	if map.getTransitionState() != 0 or player.paused or !heldLockValid:
		print("PHYSICAL CROSSING DID NOT SETTLE direction=", direction, " chunk=", map.currentChunk, " state=", map.getTransitionState(), " paused=", player.paused, " held_lock=", heldLockValid, " requested=", map._requestedChunk)
		return false
	if !_renderedTerrainCoversCamera(map):
		printerr("FAIL: rendered terrain/tree border does not cover the camera after crossing to ", map.currentChunk)
		return false
	if !_entranceIndicatorsValid(map):
		printerr("FAIL: destination chunk does not display the exact playable entrance indicators after crossing to ", map.currentChunk)
		return false
	return true


## Alternates real held-movement crossings between the entry chunk and its
## right neighbor, asserting one committed transition per request.
func _crossingCycle(map, cycles: int) -> bool:
	var origin: Vector2i = map.currentChunk
	for index in cycles:
		var direction := "right" if origin == Vector2i.ZERO else "left"
		var destination: Vector2i = origin + HelperVariables.cardinalDirections[direction]
		if !_check(await _physicalCrossing(map, direction), "crossing %d enters %s" % [index + 1, str(destination)]):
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
	if !_renderedTerrainCoversCamera(map):
		printerr("FAIL: rendered terrain/tree border does not cover the camera after crossing to ", destination)
		return false
	if !_entranceIndicatorsValid(map):
		printerr("FAIL: destination chunk does not display the exact playable entrance indicators after crossing to ", destination)
		return false
	return true


func _deterministicArrivalCheck(map) -> bool:
	if map.currentChunk != Vector2i.ZERO and !await _crossTo(map, Vector2i.ZERO):
		return false
	if !await _cross(map, "right"):
		return false
	var forwardTile: Vector2i = map.lastArrivalTile
	var forwardPosition: Vector2 = map.getPlayer().position
	if !await _cross(map, "left"):
		return false
	var backwardTile: Vector2i = map.lastArrivalTile
	var backwardPosition: Vector2 = map.getPlayer().position
	if !await _cross(map, "right"):
		return false
	if map.lastArrivalTile != forwardTile or !map.getPlayer().position.is_equal_approx(forwardPosition):
		return false
	if !await _cross(map, "left"):
		return false
	if map.lastArrivalTile != backwardTile or !map.getPlayer().position.is_equal_approx(backwardPosition):
		return false
	print("deterministic arrivals A->B tile=%s position=%s B->A tile=%s position=%s" % [
		str(forwardTile), str(forwardPosition), str(backwardTile), str(backwardPosition),
	])
	return (
		map.get_node("Map").map_to_local(forwardTile).is_equal_approx(forwardPosition) and
		map.get_node("Map").map_to_local(backwardTile).is_equal_approx(backwardPosition)
	)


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
	for chunk in LAYOUT:
		map.requestChunk(chunk)
	var deadline := Time.get_ticks_msec() + 20000
	while (map.generatedChunks.size() < LAYOUT.size() or !map.isGenerationIdle()) and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame


## Waits for exactly the entry chunk and its existing immediate neighbors, then
## proves a distant layout chunk remains ungenerated while the scheduler is idle.
func _demandSchedulingCheck(map) -> bool:
	var neighbors: Dictionary = map.session.openNeighbors(map.currentChunk)
	var expected := 1
	for neighborValue in neighbors.values():
		if neighborValue is Vector2i:
			expected += 1
	var deadline := Time.get_ticks_msec() + 10000
	while (map.generatedChunks.size() < expected or !map.isGenerationIdle()) and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(map.generatedChunks.size() == expected, "idle generation covers only the current chunk and its neighbors (%d of %d)" % [
		map.generatedChunks.size(), expected,
	])
	var distant := Vector2i(2, 0)
	_check(!map.generatedChunks.has(distant), "a distant chunk stays ungenerated at idle")
	return map.generatedChunks.size() == expected and !map.generatedChunks.has(distant)


## Evicts an immediate destination, crosses into it, and proves the request
## builds that chunk plus its neighbors. Repeated cached crossings build nothing.
func _uncachedCrossingCheck(map) -> bool:
	var destination := Vector2i(1, 0)
	map.generatedChunks.erase(destination)
	map.session.chunks.erase(destination)
	var buildsBefore: int = map.generationStartCount
	if !_check(await _fadeSequenceCheck(map, "right", true), "an uncached destination crossing commits only behind the opaque fade"):
		return false
	_check(map.generationStartCount > buildsBefore, "the uncached destination starts a build")
	if !_check(await _waitGenerationIdle(map), "destination neighborhood generation settles"):
		return false
	_check(map.generatedChunks.has(destination), "the crossed destination has a generated record")
	_check(map.generatedChunks.has(Vector2i(2, 0)), "arrival queues the new chunk's distant neighbor")
	_check(!map.session.isDiscovered(Vector2i(2, 0)), "generating a chunk does not discover it")

	var buildsAfterPrep: int = map.generationStartCount
	if !_check(await _cross(map, "left"), "the party crosses back into the cached entry"):
		return false
	if !_check(await _cross(map, "right"), "the party crosses into the cached destination"):
		return false
	_check(map.generationStartCount == buildsAfterPrep, "cached crossings start no duplicate builds")
	return await _cross(map, "left")


func _waitGenerationIdle(map) -> bool:
	var deadline := Time.get_ticks_msec() + 10000
	while !map.isGenerationIdle() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return map.isGenerationIdle()


## An empty or stale background result must not replace the displayed chunk.
func _fadeSequenceCheck(map, direction: String, uncached: bool) -> bool:
	var transition = map.get_node_or_null("ChunkTransition")
	if transition == null:
		return false
	var fadeRect: ColorRect = transition.get_node_or_null("FadeRect")
	var director = map.get_node_or_null("Entities/LocationInteractionDirector")
	var player = map.getPlayer()
	var animations = player.animations
	var animationPlayer: AnimationPlayer = animations.get_node("AnimationPlayer")
	var animationSprite: AnimatedSprite2D = animations.get_node("AnimationSprite")
	player._playAnimation("Run")
	var runAnimation: StringName = animationPlayer.current_animation
	var runFrame: int = animationSprite.frame
	var runPosition: float = animationPlayer.current_animation_position
	var animationFrozen := func() -> bool:
		return (
			animations.process_mode == Node.PROCESS_MODE_DISABLED and
			animationPlayer.current_animation == runAnimation and
			animationSprite.frame == runFrame and
			is_equal_approx(animationPlayer.current_animation_position, runPosition)
		)
	var origin: Vector2i = map.currentChunk
	var destination: Vector2i = origin + HelperVariables.cardinalDirections[direction]
	var events := []
	var fadeOutValid := [false]
	var arrivalValid := [false]
	var fadeInValid := [false]
	var blockedThroughout := [true]
	var onFadeOut := func():
		events.append("fade_out_finished")
		fadeOutValid[0] = (
			map.getTransitionState() == LocationMapBase.TransitionState.FADING_OUT and
			transition.is_opaque() and map.currentChunk == origin and
			fadeRect.mouse_filter == Control.MOUSE_FILTER_STOP and
			player.paused and map.blocksJournal() and !map.canOpenOverview() and
			!map.requestHerbHarvest(null) and !map.requestChunkCrossing(direction) and
			animationFrozen.call()
		)
	var onArrived := func(chunk: Vector2i):
		if chunk != destination:
			return
		events.append("chunk_arrived")
		arrivalValid[0] = (
			map.getTransitionState() == LocationMapBase.TransitionState.COMMITTING and
			transition.is_opaque() and fadeRect.mouse_filter == Control.MOUSE_FILTER_STOP and
			player.paused and map.blocksJournal() and !map.canOpenOverview() and
			!map.requestHerbHarvest(null) and !map.requestChunkCrossing(direction) and
			animationFrozen.call()
		)
	var onFadeIn := func():
		events.append("fade_in_finished")
		fadeInValid[0] = (
			map.getTransitionState() == LocationMapBase.TransitionState.FADING_IN and
			!transition.fading and fadeRect.mouse_filter == Control.MOUSE_FILTER_IGNORE and
			map.currentChunk == destination and player.paused and map.blocksJournal() and
			!map.canOpenOverview() and !map.requestHerbHarvest(null) and animationFrozen.call()
		)
	transition.fade_out_finished.connect(onFadeOut)
	map.chunkArrived.connect(onArrived)
	transition.fade_in_finished.connect(onFadeIn)
	var buildsBefore: int = map.generationStartCount
	var startedAt := Time.get_ticks_msec()
	var accepted: bool = map.requestChunkCrossing(direction)
	var immediateValid: bool = (
		accepted and map.getTransitionState() == LocationMapBase.TransitionState.FADING_OUT and
		player.paused and map.blocksJournal() and !map.canOpenOverview() and
		!map.requestHerbHarvest(null) and !map.requestChunkCrossing(direction) and
		transition.fading and !transition.is_opaque() and
		fadeRect.mouse_filter == Control.MOUSE_FILTER_STOP and
		director != null and director.suspended and animationFrozen.call()
	)
	var deadline := Time.get_ticks_msec() + 5000
	while map.getTransitionState() != LocationMapBase.TransitionState.ACTIVE and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		var state: int = map.getTransitionState()
		if state in [
			LocationMapBase.TransitionState.FADING_OUT,
			LocationMapBase.TransitionState.WAITING_FOR_GENERATION,
			LocationMapBase.TransitionState.COMMITTING,
		]:
			blockedThroughout[0] = blockedThroughout[0] and (
				player.paused and map.blocksJournal() and !map.canOpenOverview() and
				!map.requestChunkCrossing(direction) and director != null and director.suspended and
				animationFrozen.call()
			)
	var elapsed := float(Time.get_ticks_msec() - startedAt) / 1000.0
	transition.fade_out_finished.disconnect(onFadeOut)
	map.chunkArrived.disconnect(onArrived)
	transition.fade_in_finished.disconnect(onFadeIn)
	var durationConfigured := float(transition.FADE_SECONDS) > 0.0
	# The phase callbacks already prove order and completion; elapsed only guards
	# against completing unrealistically faster than the configured two fades.
	# Hangs are bounded by the deadline, not by a machine-sensitive upper bound.
	var timingValid := elapsed >= float(transition.FADE_SECONDS) * 2.0 - 0.1
	var finishedValid: bool = (
		map.getTransitionState() == LocationMapBase.TransitionState.ACTIVE and
		map.currentChunk == destination and !player.paused and
		director != null and !director.suspended and !map.blocksJournal() and
		map.canOpenOverview() and !transition.fading and !transition.is_opaque() and
		is_zero_approx(fadeRect.modulate.a) and
		fadeRect.mouse_filter == Control.MOUSE_FILTER_IGNORE and
		animations.process_mode == Node.PROCESS_MODE_INHERIT
	)
	var buildValid: bool = map.generationStartCount == buildsBefore if !uncached else map.generationStartCount > buildsBefore
	if !accepted or !immediateValid or !fadeOutValid[0] or !arrivalValid[0] or !fadeInValid[0] or !blockedThroughout[0]:
		printerr("FAIL: fade phase probe accepted=", accepted, " immediate=", immediateValid,
			" fade_out=", fadeOutValid[0], " arrival=", arrivalValid[0],
			" fade_in=", fadeInValid[0], " blocked=", blockedThroughout[0])
	if events != ["fade_out_finished", "chunk_arrived", "fade_in_finished"]:
		printerr("FAIL: fade event order=", events)
	print("fade sequence origin=%s destination=%s uncached=%s order=%s elapsed=%.2fs" % [
		str(origin), str(destination), str(uncached), str(events), elapsed,
	])
	return (
		accepted and immediateValid and fadeOutValid[0] and arrivalValid[0] and
		fadeInValid[0] and blockedThroughout[0] and durationConfigured and
		timingValid and finishedValid and buildValid and
		events == ["fade_out_finished", "chunk_arrived", "fade_in_finished"]
	)


func _failedCrossingCheck(map) -> bool:
	if map.currentChunk != Vector2i.ZERO and !await _crossTo(map, Vector2i.ZERO):
		return false
	var origin: Vector2i = map.currentChunk
	var destination: Vector2i = Vector2i(0, 1)
	var transition = map.get_node_or_null("ChunkTransition")
	var fadeRect: ColorRect = transition.get_node_or_null("FadeRect") if transition != null else null
	map.generatedChunks.erase(destination)
	map.session.chunks.erase(destination)
	map.idleGenerators.clear()
	var buildsBefore: int = map.generationStartCount
	var accepted: bool = map.requestChunkCrossing("bottom")
	var deadline := Time.get_ticks_msec() + 3000
	while map.getTransitionState() != LocationMapBase.TransitionState.WAITING_FOR_GENERATION and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	var waiting: bool = map.getTransitionState() == LocationMapBase.TransitionState.WAITING_FOR_GENERATION
	if waiting:
		map._generationQueue.erase(destination)
		map._queuedChunks.erase(destination)
		map.chunkFailed(destination, ["forced_crossing_failure"], "Gen1")
	deadline = Time.get_ticks_msec() + 3000
	while map.getTransitionState() != LocationMapBase.TransitionState.ACTIVE and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	var player = map.getPlayer()
	var director = map.get_node_or_null("Entities/LocationInteractionDirector")
	var safeTile: Vector2i = map.lastArrivalTile
	if !map._isValidArrivalTile(safeTile, true):
		safeTile = map._arrivalTile(map.entryBorder)
	var recovered: bool = (
		accepted and waiting and
		map.getTransitionState() == LocationMapBase.TransitionState.ACTIVE and
		map.currentChunk == origin and !map.generatedChunks.has(destination) and
		!map.session.isDiscovered(destination) and
		map.generationStartCount == buildsBefore and map.isGenerationIdle() and
		!player.paused and director != null and !director.suspended and
		!map.blocksJournal() and map.canOpenOverview() and
		player.animations.process_mode == Node.PROCESS_MODE_INHERIT and
		transition != null and !transition.fading and !transition.is_opaque() and
		is_zero_approx(fadeRect.modulate.a) and
		fadeRect.mouse_filter == Control.MOUSE_FILTER_IGNORE and
		player.position.is_equal_approx(Vector2(map.get_node("Map").map_to_local(safeTile)))
	)
	print("failed crossing recovered=%s waiting=%s state=%d origin=%s builds=%d" % [
		str(recovered), str(waiting), map.getTransitionState(), str(origin), map.generationStartCount,
	])
	map.requestChunk(destination)
	await _waitGenerationIdle(map)
	return recovered and map.generatedChunks.has(destination)


func _invalidBackgroundResultCheck(map) -> bool:
	var origin: Vector2i = map.currentChunk
	var position: Vector2 = map.getPlayer().position
	var buildsBefore: int = map.generationStartCount
	map.chunkFinished(Vector2i(99, 99), {}, "Gen1")
	await get_tree().process_frame
	_check(!map.generatedChunks.has(Vector2i(99, 99)), "an invalid background record is not cached")
	_check(map.currentChunk == origin, "an invalid background record does not change the chunk")
	_check(map.getPlayer().position == position, "an invalid background record does not move the player")
	_check(map.generationStartCount == buildsBefore, "an invalid background record starts no replacement build")
	return (
		!map.generatedChunks.has(Vector2i(99, 99)) and
		map.currentChunk == origin and
		map.getPlayer().position == position
	)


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


## Digest of every generated chunk's full vegetation record, so a revisit or
## scene restart can be compared without relying on presentation state.
func _vegetationSnapshot(map) -> Dictionary:
	var snapshot := {}
	for chunkValue in map.generatedChunks:
		var record: Dictionary = map.generatedChunks[chunkValue]
		snapshot[str(chunkValue)] = Characterization.digest(record.get("vegetation", []))
	return snapshot


func _renderedTerrainCoversCamera(map) -> bool:
	var tileMap: TileMap = map.get_node("Map")
	var camera: Camera2D = map.getPlayer().get_node_or_null("Camera2D")
	if tileMap == null or tileMap.tile_set == null or camera == null:
		return false
	var usedCells: Array = tileMap.get_used_cells(0)
	if usedCells.is_empty():
		return false
	var padding: Dictionary = GeometryScript.paddingBounds(map.chunkSize)
	var paddingMinimum: Vector2i = padding.minimum
	var paddingMaximum: Vector2i = padding.maximum
	var halfTile := Vector2(tileMap.tile_set.tile_size) * 0.5
	var minimum := Vector2(INF, INF)
	var maximum := Vector2(-INF, -INF)
	for cellValue in usedCells:
		var cell: Vector2i = cellValue
		if !_insideGrid(cell, map.chunkSize) and (
			cell.x < paddingMinimum.x or cell.y < paddingMinimum.y or
			cell.x > paddingMaximum.x or cell.y > paddingMaximum.y
		):
			return false
		var point := Vector2(tileMap.map_to_local(cell))
		minimum = Vector2(minf(minimum.x, point.x - halfTile.x), minf(minimum.y, point.y - halfTile.y))
		maximum = Vector2(maxf(maximum.x, point.x + halfTile.x), maxf(maximum.y, point.y + halfTile.y))
	var cameraRect := Rect2(
		float(camera.limit_left), float(camera.limit_top),
		float(camera.limit_right - camera.limit_left), float(camera.limit_bottom - camera.limit_top))
	return Rect2(minimum, maximum - minimum).encloses(cameraRect)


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
	var bottom := maximum.y
	for object in map.get_node("Entities/OutdoorObjects").get_children():
		if !object.hitboxEnabled:
			continue
		var tile: Vector2i = tileMap.local_to_map(object.position)
		if !_insideGrid(tile, map.chunkSize) or tile.y < map.chunkSize.y - 2:
			continue
		var sprite: Sprite2D = object.get_node_or_null("Sprite2D")
		if sprite == null or sprite.texture == null:
			continue
		bottom = maxf(bottom, object.position.y + sprite.offset.y + sprite.texture.get_height() * 0.5)
	return (
		camera.limit_left == floori(minimum.x) and camera.limit_top == floori(minimum.y) and
		camera.limit_right == ceili(maximum.x) and camera.limit_bottom == ceili(bottom)
	)


func _expectedEntranceTiles(map) -> Array[Vector2i]:
	var expected: Array[Vector2i] = []
	var record: Dictionary = map.generatedChunks.get(map.currentChunk, {})
	var openBorders: Dictionary = record.get("openBorders", {})
	for border in ["left", "right", "top", "bottom"]:
		var direction = HelperVariables.cardinalDirections.get(border, null)
		if !(direction is Vector2i) or !map.session.hasChunk(map.currentChunk + direction):
			continue
		var openBorder = openBorders.get(border, null)
		if openBorder == null:
			continue
		for tileValue in openBorder.get("tiles", []):
			var tile: Vector2i = tileValue
			expected.append(tile)
	expected.sort_custom(func(a: Vector2i, b: Vector2i):
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x
	)
	return expected


func _entranceIndicatorsValid(map) -> bool:
	if map == null or !map.has_method("getEntranceIndicatorTiles"):
		return false
	var container = map.get_node_or_null("Entities/ChunkEntrances")
	if container == null or container.z_index != 1:
		return false
	var expected := _expectedEntranceTiles(map)
	var actual: Array = map.getEntranceIndicatorTiles()
	if actual != expected or container.get_child_count() != expected.size():
		return false
	var tileMap: TileMap = map.get_node("Map")
	var record: Dictionary = map.generatedChunks.get(map.currentChunk, {})
	for child in container.get_children():
		if !(child is Node2D):
			return false
		var tileValue = child.get_meta("tile", null)
		var borderValue = child.get_meta("border", null)
		if !(tileValue is Vector2i) or typeof(borderValue) != TYPE_STRING:
			return false
		var tile: Vector2i = tileValue
		var border := str(borderValue)
		if !expected.has(tile):
			return false
		var openBorder = record.get("openBorders", {}).get(border, null)
		if openBorder == null or !openBorder.get("tiles", []).has(tile):
			return false
		if !child.position.is_equal_approx(Vector2(tileMap.map_to_local(tile))):
			return false
		if _hasCollisionNode(child):
			return false
		var sprite = child.get_node_or_null("AnimatedSprite2D")
		if !(sprite is AnimatedSprite2D) or sprite.sprite_frames == null:
			return false
		var frames: SpriteFrames = sprite.sprite_frames
		if !frames.has_animation("default") or !frames.get_animation_loop("default"):
			return false
		if frames.get_frame_count("default") != 8 or !is_equal_approx(frames.get_animation_speed("default"), 10.0):
			return false
		if sprite.animation != "default" or !sprite.is_playing():
			return false
		for index in 8:
			var frameTexture = frames.get_frame_texture("default", index)
			if !(frameTexture is AtlasTexture):
				return false
			var atlasTexture: AtlasTexture = frameTexture
			if atlasTexture.atlas == null or atlasTexture.atlas.resource_path != "res://Assets/Indicators/LocationChunkEntrance.png":
				return false
			if atlasTexture.region != Rect2(index * 24, 0, 24, 24):
				return false
	return true


func _hasCollisionNode(node: Node) -> bool:
	if node is CollisionObject2D or node is CollisionShape2D or node is CollisionPolygon2D:
		return true
	for child in node.get_children():
		if _hasCollisionNode(child):
			return true
	return false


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


func _press_action(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	await get_tree().process_frame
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

