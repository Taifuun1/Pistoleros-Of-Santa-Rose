extends Node2D
class_name LocationMapBase

## Session-driven generated Location
## (Docs/System Design/Iterative/Generated Location Polish.md §5, §7, §8).
##
## The map owns rendering and transitions; the GeneratedLocationSession owns
## deterministic content, discovery and depletion. Generation starts deferred so
## `_ready()` can never read a stale Location context, and the map reports
## resumeReady only after terrain, player, camera and discovery are in place.

signal resumeReady
## Emitted after a displayed chunk commits as the current arrival.
signal chunkArrived(chunk: Vector2i)

const EXIT_SCENE := preload("res://Location/Entities/Interactable/GeneratedLocationExit.tscn")
const INTERACTABLE_SCENE := preload("res://Location/Entities/Interactable/Interactable.tscn")
const HERB_INTERACTABLE_SCENE := preload("res://Location/Entities/Interactable/HerbInteractable.tscn")
const HERB_PICKING_SCENE := preload("res://Minigames/Herb Picking/HerbPicking.tscn")
const HERB_DATA := preload("res://Data/Herbs/HerbData.gd")
const CHUNK_ENTRANCE_SCENE := preload(
	"res://Location/Entities/Chunk Entrance/LocationChunkEntranceIndicator.tscn"
)
const LocationEventPlannerScript = preload("res://Location/Location Generation/LocationEventPlanner.gd")
const LocationEncounterRequestBuilderScript = preload("res://Location/Location Generation/LocationEncounterRequestBuilder.gd")
const EncounterPoolDataScript = preload("res://Data/Shootout/EncounterPoolData.gd")
const ZoneCatalogScript = preload("res://Overworld/OverworldZoneCatalog.gd")
const Geometry = preload("res://Location/Location Generation/Chunk Generation/ChunkGeometry.gd")
const BORDERS := ["left", "right", "top", "bottom"]
const ARRIVAL_INWARD_TILES := 2
const ARRIVAL_SEARCH_RADIUS := 6

enum TransitionState { ACTIVE, FADING_OUT, WAITING_FOR_GENERATION, COMMITTING, FADING_IN }

const OUTDOOR_OBJECT_SCENE := preload("res://Location/Outdoor Object/OutdoorObject.tscn")
const DEFAULT_VEGETATION_PRESENTATION := {
	"spriteType": "Outdoor Objects",
	"spriteOffset": Vector2.ZERO,
	"collider": "none",
	"reveal": false,
}

var idleGenerators = ["Gen1", "Gen2", "Gen3"]
## Runtime-only production build timing samples, one per successful chunk.
var buildStats: Array[Dictionary] = []

var generatedChunks = {}

var session = null
## Authored generation definition id and shared WFC input set.
var definitionId := ""
var inputSetId := ""
var chunkSize := Vector2i.ZERO
var entryChunk := Vector2i.ZERO
var entryBorder := "top"
var generationVariables := {}
var currentChunk := Vector2i.ZERO
var movedDirection := "bottom"

var _state := TransitionState.ACTIVE
var _requestedChunk := Vector2i.ZERO
var _requestedDirection := ""
var _initializationStarted := false
var _initialDisplayStarted := false
var _pendingContext := {}
var _resumeReady := false
## True only when the latest committed arrival inserted its chunk into discovery.
var _lastCommitWasFirstDiscovery := false
var _crossingOriginChunk := Vector2i.ZERO
var _crossingPausedPlayer := false
var _crossingSuspendedDirector := false
var _crossingFailed := false
## Active Location event identity, or empty when this map owns no event session.
var _locationEventRuntime: Dictionary = {}
## Active direct-Shootout launch identity, or empty when none is in flight.
var _directShootoutRuntime: Dictionary = {}
var _encounterPools = null
## The open Clean Cut overlay, or null. Only one harvest may be in flight.
var _harvestOverlay: Node = null
## The reusable overview bound to this Location, when its scene instantiates one.
var _overviewMap: Node = null
var _overviewOpen := false
## True only when opening the overview actually changed the player's pause state.
var _overviewPausedPlayer := false
## Cached visible-alpha bottom offsets for large-bush presentation alignment.
var _largeBushOffsets: Dictionary = {}
## The tile the last arrival/initial placement used, for tests and diagnostics.
var lastArrivalTile := Vector2i.ZERO


func _ready():
	set_process(false)
	var events = get_node_or_null("/root/Events")
	if events != null and events.has_signal("closed"):
		var closedCallback := Callable(self, "_on_location_event_closed")
		if !events.is_connected("closed", closedCallback):
			events.closed.connect(closedCallback)
	var manager = get_node_or_null("/root/SceneManager")
	if manager != null and manager.has_signal("scene_changed"):
		var changedCallback := Callable(self, "_on_scene_changed_for_location_event")
		if !manager.is_connected("scene_changed", changedCallback):
			manager.scene_changed.connect(changedCallback)
	call_deferred("_startInitialization")


func _exit_tree() -> void:
	var events = get_node_or_null("/root/Events")
	if events != null and events.has_signal("closed"):
		var closedCallback := Callable(self, "_on_location_event_closed")
		if events.is_connected("closed", closedCallback):
			events.disconnect("closed", closedCallback)
	var manager = get_node_or_null("/root/SceneManager")
	if manager != null and manager.has_signal("scene_changed"):
		var changedCallback := Callable(self, "_on_scene_changed_for_location_event")
		if manager.is_connected("scene_changed", changedCallback):
			manager.disconnect("scene_changed", changedCallback)
	_locationEventRuntime = {}
	_directShootoutRuntime = {}


## Stores the Scene Manager context; generation always starts deferred.
func initScene(context: Dictionary) -> void:
	_pendingContext = context.duplicate(true)
	call_deferred("_startInitialization")


func _startInitialization() -> void:
	if _initializationStarted:
		return
	_initializationStarted = true
	_beginGeneration()


## Subclasses resolve their definition/session and start generating here.
func _beginGeneration() -> void:
	push_error("LocationMapBase: _beginGeneration() must be implemented.")


## Records one successful worker-build timing sample for diagnostics and benchmarks.
func recordBuildStats(generatedChunk: Vector2i, stats: Dictionary) -> void:
	var sample := stats.duplicate()
	sample["chunk"] = generatedChunk
	buildStats.append(sample)


## Called by the generator nodes through call_thread_safe when a chunk record is
## complete on the main thread.
func chunkFinished(generatedChunk: Vector2i, data: Dictionary, idleGenerator: String) -> void:
	if data.is_empty() or int(data.get("generationVersion", -1)) != GeneratedLocationSession.GENERATION_VERSION:
		chunkFailed(generatedChunk, ["invalid_or_stale_record"], idleGenerator)
		return
	if !idleGenerators.has(idleGenerator):
		idleGenerators.append(idleGenerator)
	generatedChunks[generatedChunk] = data
	if session != null and session.has_method("setChunkRecord"):
		session.setChunkRecord(generatedChunk, data)
	if _state == TransitionState.WAITING_FOR_GENERATION:
		set_process(true)
	generateNewChunk()


## A failed worker build is never cached. A crossing that was waiting on it
## returns control to the still-visible current chunk instead of locking.
func chunkFailed(generatedChunk: Vector2i, errors, idleGenerator: String) -> void:
	if !idleGenerators.has(idleGenerator):
		idleGenerators.append(idleGenerator)
	push_error("LocationMap: chunk %s build failed: %s" % [str(generatedChunk), str(errors)])
	if _requestedChunk == generatedChunk and (_state == TransitionState.WAITING_FOR_GENERATION or _state == TransitionState.FADING_OUT):
		_crossingFailed = true
		_requestedChunk = Vector2i.ZERO
		_requestedDirection = ""
		var player := getPlayer()
		if player != null:
			player.position = _map().map_to_local(_failureSafeTile())
		if _state == TransitionState.WAITING_FOR_GENERATION:
			_state = TransitionState.FADING_IN
			call_deferred("_finishFailedCrossing")
	generateNewChunk()


func _failureSafeTile() -> Vector2i:
	if _isValidArrivalTile(lastArrivalTile, true):
		return lastArrivalTile
	var fallback := _arrivalTile(entryBorder)
	return fallback


func _finishFailedCrossing() -> void:
	if _state == TransitionState.FADING_OUT:
		var transition = _chunkTransition()
		if transition != null and !transition.is_opaque():
			await transition.fade_out_finished
			if !is_inside_tree():
				return
	var player := getPlayer()
	if player != null:
		player.position = _map().map_to_local(_failureSafeTile())
	await get_tree().physics_frame
	if !is_inside_tree():
		return
	_setSensorsEnabled(true)
	await get_tree().physics_frame
	if !is_inside_tree():
		return
	_state = TransitionState.FADING_IN
	var transition = _chunkTransition()
	if transition != null:
		transition.fade_in()
		await transition.fade_in_finished
		if !is_inside_tree():
			return
	_crossingFailed = false
	_state = TransitionState.ACTIVE
	_restoreCrossingControls()


## Overridden by the WFC map, which owns the idle generator pool.
func generateNewChunk() -> void:
	pass


## Requests one logical chunk from the demand scheduler.
func requestChunk(_chunk: Vector2i, _prioritize: bool = false) -> bool:
	return false


## Queues the existing logical neighbors of a displayed chunk.
func requestChunkNeighborhood(_center: Vector2i, _prioritizeCenter: bool = false) -> void:
	pass


func isResumeReady() -> bool:
	return _resumeReady


func getTransitionState() -> int:
	return _state


func getPlayer() -> Node2D:
	return get_node_or_null("Entities/Actors/PlayerActor")


func getCurrentSession():
	return session


## Live WFC hand-off context for Shootout origin capture. Plain data only; the
## map/session remain owned by their existing services while the Shootout runs.
func getShootoutOriginContext() -> Dictionary:
	if session == null:
		return {}
	var player := getPlayer()
	if player == null or !is_instance_valid(player):
		return {}
	var origin := {
		"sceneKey": "wfc_location",
		"location": str(session.locationId),
		"definitionId": definitionId if definitionId != "" else str(session.definitionId),
		"inputSetId": inputSetId if inputSetId != "" else str(session.inputSetId),
		"generatedSessionId": str(session.instanceId),
		"scenePath": str(scene_file_path),
		"currentChunk": currentChunk,
		"playerPosition": player.global_position,
	}
	if isExpeditionOwned():
		var expedition = get_node_or_null("/root/TrailExpedition")
		if expedition != null and expedition.has_method("getLocationDescriptor"):
			var descriptor: Dictionary = expedition.getLocationDescriptor(str(session.locationId))
			if !descriptor.is_empty():
				origin["descriptor"] = descriptor.duplicate(true)
				if str(origin.scenePath).is_empty():
					origin["scenePath"] = str(descriptor.get("scene_path", ""))
	return origin


func _initialSpawnPosition() -> Vector2:
	var saved = _vectorFrom(_pendingContext.get("playerPosition", null))
	if saved != null and _isInsidePlayableArea(saved):
		var cell := _map().local_to_map(saved)
		if _isValidArrivalTile(cell, true):
			return saved
	return _map().map_to_local(_initialSpawnTile())


## True while this map owns an active Location event session.
func isLocationEventOpen() -> bool:
	if _locationEventRuntime.is_empty() or session == null:
		return false
	if str(session.instanceId) != str(_locationEventRuntime.get("session_id", "")) or currentChunk != _locationEventRuntime.get("chunk", Vector2i.ZERO):
		return false
	var events = get_node_or_null("/root/Events")
	if events == null or !events.has_method("isActive") or !bool(events.isActive()):
		return false
	var view: Dictionary = events.getView()
	return str(view.get("surface", "")) == "location" and str(view.get("event_id", "")) == str(_locationEventRuntime.get("event_id", ""))


func isDirectShootoutPending() -> bool:
	return !_directShootoutRuntime.is_empty()


func canOfferLocationEvent() -> bool:
	if !_resumeReady or _state != TransitionState.ACTIVE:
		return false
	if session == null or !session.hasChunk(currentChunk) or session.currentChunk != currentChunk:
		return false
	if isExpeditionOwned():
		var expedition = get_node_or_null("/root/TrailExpedition")
		if expedition == null or !expedition.has_method("getSession") or expedition.getSession(str(session.locationId)) != session:
			return false
	else:
		var generated = get_node_or_null("/root/GeneratedLocations")
		if generated == null or !generated.has_method("getStaticSession") or generated.getStaticSession(str(session.locationId)) != session:
			return false
	if _harvestOverlay != null and is_instance_valid(_harvestOverlay):
		return false
	if _overviewOpen or isLocationEventOpen() or !_directShootoutRuntime.is_empty():
		return false
	var locations = get_node_or_null("/root/Locations")
	if locations == null or !locations.has_method("isOnTrail") or !bool(locations.isOnTrail()):
		return false
	var events = get_node_or_null("/root/Events")
	if events == null or !events.has_method("isActive") or bool(events.isActive()):
		return false
	var manager = get_node_or_null("/root/SceneManager")
	if manager != null:
		if bool(manager.get("transitioning")):
			return false
		if manager.has_method("hasPendingShootout") and bool(manager.hasPendingShootout()):
			return false
		if manager.has_method("get_current_scene"):
			var current = manager.get_current_scene()
			if current != null and current != self:
				return false
		if manager.has_method("isJournalOpen") and bool(manager.isJournalOpen()):
			return false
		if manager.has_method("isEventOpen") and bool(manager.isEventOpen()):
			return false
		if manager.has_method("isQuestDebugOpen") and bool(manager.isQuestDebugOpen()):
			return false
		var vendor = manager.get("vendorMenu")
		if vendor != null and bool(vendor.get("isOpen")):
			return false
	var context := _locationEventPoolContext(events)
	return !str(context.get("zone", "")).is_empty() and !(context.get("pool", {}) as Dictionary).is_empty()


func _locationEventZone() -> String:
	var overworld = get_node_or_null("/root/Overworld")
	if overworld == null:
		return ""
	var anchor = overworld.get("spawnChunk")
	if typeof(anchor) != TYPE_VECTOR2I:
		return ""
	var zoneCatalog = ZoneCatalogScript.new()
	var zone := str(zoneCatalog.zoneForChunk(anchor))
	if zone.is_empty() or !zoneCatalog.hasZone(zone):
		return ""
	return zone


func _locationEventPoolContext(events) -> Dictionary:
	var zone := _locationEventZone()
	if zone.is_empty() or events == null:
		return { "zone": "", "pool": {} }
	var catalog = events.get("catalog")
	if catalog == null or !catalog.has_method("getPool"):
		return { "zone": zone, "pool": {} }
	var pool: Dictionary = catalog.getPool("location", zone)
	return { "zone": zone, "pool": pool }


## Entry point after a settled arrival. firstDiscovery is true only when that
## arrival inserted the chunk into discovery; a pending record always resumes.
func _offerLocationEvent(firstDiscovery: bool) -> void:
	if !_resumeReady or session == null:
		return
	if currentChunk == session.entryChunk:
		return
	if !isLocationEventOpen() and !canOfferLocationEvent():
		return
	var events = get_node_or_null("/root/Events")
	var poolContext := _locationEventPoolContext(events)
	var zone := str(poolContext.get("zone", ""))
	var pool: Dictionary = poolContext.get("pool", {})
	if zone.is_empty():
		return
	var state: Dictionary = session.getChunkEventState(currentChunk)
	if !state.is_empty():
		if bool(state.get("resolved", false)):
			return
		var action := str(state.get("arrival_action", ""))
		if action == "shootout":
			_startDirectChunkShootout(state)
			return
		if action != "event" or pool.is_empty():
			return
		_startPlannedLocationEvent(state, pool, zone)
		return
	if !firstDiscovery:
		return
	var rules = generationVariables.get("events", {})
	if !(rules is Dictionary):
		rules = {}
	var plan: Dictionary = LocationEventPlannerScript.plan(
		session,
		currentChunk,
		rules,
		pool,
		zone)
	if plan.has("reason"):
		push_error("LocationMap: location event planning failed (%s)." % str(plan.get("reason", "")))
		return
	var append: Dictionary = session.setChunkEventState(currentChunk, plan)
	if !bool(append.get("success", false)):
		push_warning("LocationMap: chunk arrival plan was not recorded (%s)." % str(append.get("reason", "")))
		return
	var recorded: Dictionary = session.getChunkEventState(currentChunk)
	if bool(recorded.get("resolved", false)):
		return
	match str(recorded.get("arrival_action", "")):
		"event":
			if !pool.is_empty():
				_startPlannedLocationEvent(recorded, pool, zone)
		"shootout":
			_startDirectChunkShootout(recorded)


func _startPlannedLocationEvent(state: Dictionary, pool: Dictionary, zone: String) -> void:
	if session == null or currentChunk != session.currentChunk:
		return
	var eventId := str(state.get("event_id", ""))
	if eventId.is_empty():
		return
	var allowsShootout := bool(state.get("allows_shootout", false))
	var events = get_node_or_null("/root/Events")
	var definitionValue = pool.get(eventId, null)
	if !(definitionValue is Dictionary):
		push_warning("LocationMap: recorded Location event '%s' is unavailable." % eventId)
		return
	var definition: Dictionary = (definitionValue as Dictionary).duplicate(true)
	var sourceId := "%s:%s:%s" % [
		str(session.locationId),
		GeneratedLocationSession.cellKey(currentChunk),
		eventId,
	]
	var origin := getShootoutOriginContext()
	var request := {
		"surface": "location",
		"event_id": eventId,
		"zone_id": zone,
		"source_id": sourceId,
		"origin": origin,
		"definition": definition,
		"runtime_context": {
			"zoneId": zone,
			"origin": origin,
			"progression": {},
		},
	}
	var runtime := {
		"session_id": str(session.instanceId),
		"location_id": str(session.locationId),
		"chunk": currentChunk,
		"event_id": eventId,
		"allows_shootout": allowsShootout,
		"source_id": sourceId,
	}
	_setSensorsEnabled(false)
	var director = _interactionDirector()
	if director != null and director.has_method("setSuspended"):
		director.setSuspended(true)
	var started: Dictionary = events.start(request) if events != null and events.has_method("start") else {}
	if !bool(started.get("success", false)):
		_restoreLocationEventControl()
		return
	_locationEventRuntime = runtime


func _startDirectChunkShootout(state: Dictionary) -> Dictionary:
	if !_directShootoutRuntime.is_empty():
		return { "success": false, "reason": "already_pending" }
	if session == null or currentChunk != session.currentChunk or bool(state.get("resolved", false)):
		return { "success": false, "reason": "invalid_state" }
	if str(state.get("arrival_action", "")) != "shootout" or !str(state.get("event_id", "")).is_empty() or !bool(state.get("allows_shootout", false)):
		return { "success": false, "reason": "invalid_state" }
	var zone := _locationEventZone()
	if zone.is_empty():
		push_warning("LocationMap: direct Shootout zone is unavailable.")
		return { "success": false, "reason": "zone_unavailable" }
	var sourceId := "%s:%s:direct_shootout" % [
		str(session.locationId),
		GeneratedLocationSession.cellKey(currentChunk),
	]
	var origin := getShootoutOriginContext()
	if origin.is_empty():
		return { "success": false, "reason": "invalid_origin" }
	if _encounterPools == null:
		_encounterPools = EncounterPoolDataScript.new()
		_encounterPools.loadProductionPools()
	var built: Dictionary = LocationEncounterRequestBuilderScript.build(
		session,
		currentChunk,
		zone,
		sourceId,
		origin,
		_encounterPools,
		ZoneCatalogScript.new(),
		get_node_or_null("/root/Locations"))
	if !bool(built.get("success", false)):
		push_warning("LocationMap: direct Shootout request failed (%s)." % str(built.get("reason", "invalid_request")))
		return { "success": false, "reason": str(built.get("reason", "invalid_request")) }
	var runtime := {
		"session_id": str(session.instanceId),
		"location_id": str(session.locationId),
		"chunk": currentChunk,
		"source_id": sourceId,
	}
	_directShootoutRuntime = runtime
	_setSensorsEnabled(false)
	var director = _interactionDirector()
	if director != null and director.has_method("setSuspended"):
		director.setSuspended(true)
	var player := getPlayer()
	var pausedPlayer := false
	if player != null and !player.paused:
		player.paused = true
		pausedPlayer = true
	var manager = get_node_or_null("/root/SceneManager")
	var launched := false
	if manager != null and manager.has_method("launchShootout"):
		launched = bool(manager.launchShootout(built.request))
	if !launched:
		_directShootoutRuntime = {}
		if pausedPlayer and player != null and is_instance_valid(player):
			player.paused = false
		_restoreLocationEventControl()
		return { "success": false, "reason": "launch_failed" }
	session.markChunkArrivalResolved(currentChunk, "shootout")
	return { "success": true, "reason": "", "runtime": runtime }


func _restoreLocationEventControl() -> void:
	if _state != TransitionState.ACTIVE:
		return
	_setSensorsEnabled(true)
	var director = _interactionDirector()
	if director != null and director.has_method("setSuspended"):
		director.setSuspended(false)


func _restore_location_event_control_after_transition() -> void:
	var manager = get_node_or_null("/root/SceneManager")
	while is_inside_tree() and manager != null and bool(manager.get("transitioning")):
		await get_tree().process_frame
	if !is_inside_tree():
		return
	if manager != null and manager.has_method("get_current_scene") and manager.get_current_scene() != self:
		return
	_restoreLocationEventControl()


func _on_scene_changed_for_location_event(_sceneKey: String) -> void:
	if !_resumeReady or session == null:
		return
	var manager = get_node_or_null("/root/SceneManager")
	if manager != null and manager.has_method("get_current_scene") and manager.get_current_scene() != self:
		return
	if manager != null and bool(manager.get("transitioning")):
		return
	if manager != null and manager.has_method("hasPendingShootout") and bool(manager.hasPendingShootout()):
		return
	_offerLocationEvent(_lastCommitWasFirstDiscovery)


func _on_location_event_closed(result: Dictionary) -> void:
	if _locationEventRuntime.is_empty():
		return
	var runtime := _locationEventRuntime
	_locationEventRuntime = {}
	var resolution := str(result.get("resolution", ""))
	if resolution == "encounter_launched":
		_restore_location_event_control_after_transition()
	else:
		_restoreLocationEventControl()
	if !bool(result.get("success", false)):
		return
	if !["committed", "reward_abandoned", "encounter_launched"].has(resolution):
		return
	if str(result.get("source_id", "")) != str(runtime.get("source_id", "")):
		return
	if session == null or str(session.instanceId) != str(runtime.get("session_id", "")):
		return
	if currentChunk != runtime.get("chunk", Vector2i.ZERO):
		return
	var state: Dictionary = session.getChunkEventState(currentChunk)
	if state.is_empty() or bool(state.get("resolved", false)):
		return
	if str(state.get("event_id", "")) != str(runtime.get("event_id", "")):
		return
	session.markChunkEventResolved(currentChunk, str(runtime.get("event_id", "")))


## Initial display: entry placement, camera, discovery, then the transition lock
## settles before border sensors become active.
func _showInitialChunk() -> void:
	if _initialDisplayStarted or _resumeReady:
		return
	_initialDisplayStarted = true
	_state = TransitionState.COMMITTING
	_displayCurrentChunk()
	await get_tree().physics_frame
	var player := getPlayer()
	if player != null:
		player.position = _initialSpawnPosition()
	_commitCurrentChunk(true)
	_markExpeditionVisited()
	await get_tree().physics_frame
	_setSensorsEnabled(true)
	await get_tree().physics_frame
	_resumeReady = true
	_state = TransitionState.ACTIVE
	_offerLocationEvent(_lastCommitWasFirstDiscovery)
	emit_signal("resumeReady")
	requestChunkNeighborhood(currentChunk)


## Arrival display for a border crossing: inward validated placement first, then
## the destination sensors.
func showArrivalChunk(direction: String) -> Vector2i:
	_displayCurrentChunk()
	await get_tree().physics_frame
	var arrivalBorder := _oppositeBorder(direction)
	var arrivalTile := _arrivalTile(arrivalBorder)
	lastArrivalTile = arrivalTile
	var player := getPlayer()
	if player != null:
		player.position = _map().map_to_local(arrivalTile)
	_commitCurrentChunk()
	return arrivalTile


## Marks the displayed chunk as the session's current chunk and discovery.
## First-display hydration and the entry chunk never feed Supply trodden
## discovery; only a real border crossing to a newly discovered chunk does.
func _commitCurrentChunk(isInitialLoad := false) -> void:
	_lastCommitWasFirstDiscovery = false
	movedDirection = _requestedDirection if _requestedDirection != "" else movedDirection
	if session == null:
		return
	session.currentChunk = currentChunk
	_lastCommitWasFirstDiscovery = bool(session.discover(currentChunk))
	if !isInitialLoad and _lastCommitWasFirstDiscovery and currentChunk != session.entryChunk:
		_notifySupplyChunkDiscovery(currentChunk)
	chunkArrived.emit(currentChunk)
	# Static sessions additionally update the owner's bookkeeping; expedition
	# sessions are owned exclusively by TrailExpedition.
	var generated = get_node_or_null("/root/GeneratedLocations")
	if generated != null and generated.has_method("getStaticSession") and generated.getStaticSession(session.locationId) == session:
		generated.setCurrentChunk(session.locationId, currentChunk)


## Forwards real first-discovery events to the Supply trodden-tile ledger,
## combined with the generated static session owner when present.
func _notifySupplyChunkDiscovery(chunk: Vector2i) -> void:
	if session == null:
		return
	var supplies = get_node_or_null("/root/Supplies")
	if supplies == null or !supplies.has_method("onChunkFirstDiscovered"):
		return
	var sessionId := str(session.instanceId).strip_edges()
	if sessionId.is_empty():
		return
	supplies.onChunkFirstDiscovered(sessionId, "%d,%d" % [chunk.x, chunk.y])


func _displayCurrentChunk() -> void:
	resetChunk()
	var record: Dictionary = generatedChunks.get(currentChunk, {})
	_renderTerrain(record)
	_renderVegetation(record)
	_renderInteractables(record)
	_addExits(record)
	_renderChunkEntrances(record)
	_addLocationExit(record)
	_applyCameraLimits(record)


func _renderTerrain(record: Dictionary) -> void:
	if record.is_empty():
		return
	var tileTypes := transformWFCTilesToMapTiles(_renderableTerrainRecordTiles(record.get("tiles", {})))
	var tilesetIndex: int = int(generationVariables.get("tileset", 0))
	_map().setTerrainTiles(tileTypes.ground, tilesetIndex, 0)
	_map().setTerrainTiles(tileTypes.water, tilesetIndex, 1)
	_map().setTerrainTiles(tileTypes.trees, tilesetIndex, 2)
	_map().setTerrainTiles(tileTypes.walls, tilesetIndex, 3)


## Padding contains enforced trees plus carved ground opening corridors.
func _renderableTerrainRecordTiles(tiles: Dictionary) -> Dictionary:
	var playable := {}
	var padding: Dictionary = Geometry.paddingBounds(chunkSize)
	var minimum: Vector2i = padding.minimum
	var maximum: Vector2i = padding.maximum
	for cellValue in tiles:
		if !(cellValue is Vector2i):
			continue
		var cell: Vector2i = cellValue
		if Geometry.isInside(cell, chunkSize) or (
			cell.x >= minimum.x and cell.y >= minimum.y and
			cell.x <= maximum.x and cell.y <= maximum.y
		):
			playable[cell] = tiles[cell]
	return playable


## Semantic WFC ids map to the same terrain layers for every generated biome.
func transformWFCTilesToMapTiles(tiles: Dictionary) -> Dictionary:
	var mapTiles := {
		"water": [],
		"ground": [],
		"trees": [],
		"walls": []
	}
	for tile in tiles:
		match int(tiles[tile]):
			0:
				mapTiles.water.append(tile)
			1:
				mapTiles.ground.append(tile)
			2:
				mapTiles.trees.append(tile)
			3:
				mapTiles.walls.append(tile)
	return mapTiles

	return session


func _process(_delta):
	if !_resumeReady:
		if _state == TransitionState.ACTIVE and generatedChunks.has(currentChunk):
			_showInitialChunk()
		return
	if _state == TransitionState.WAITING_FOR_GENERATION and _requestedDirection != "" and generatedChunks.has(_requestedChunk):
		_commitArrival()



## Vegetation is rendered from the chunk record; nothing is drawn randomly here.
func _renderVegetation(record: Dictionary) -> void:
	var vegetation: Array = record.get("vegetation", [])
	if vegetation.is_empty():
		return
	var revealController = get_node_or_null("Entities/PlayerRevealController")
	var generationType := str(record.get("generationType", ""))
	for entryValue in vegetation:
		var entry: Dictionary = entryValue
		var spriteName := str(entry.get("sprite", ""))
		if spriteName.is_empty():
			continue
		var kind := str(entry.get("kind", "tree"))
		var presentation := _vegetationPresentation(generationType, kind)
		var blocking := bool(entry.get("blocking", true))
		var tile: Vector2i = entry.get("tile", Vector2i.ZERO)
		if !Geometry.isInside(tile, chunkSize):
			continue
		var object = OUTDOOR_OBJECT_SCENE.instantiate()
		object.texture = load("res://Assets/%s/%s.png" % [
			str(presentation.spriteType), spriteName,
		])
		object.spriteOffset = _vegetationSpriteOffset(presentation, kind, object.texture)
		object.collisionOffset = Vector2.ZERO
		object.get_node("CollisionShape2D").shape = _treeCollisionShape()
		object.hitboxEnabled = blocking and str(presentation.collider) != "none"
		object.collision_layer = 2
		object.collision_mask = 7
		$Entities/OutdoorObjects.add_child(object)
		object.position = _map().map_to_local(tile)
		object.name = "%s_%s_%d_%d" % [currentChunk, kind, tile.x, tile.y]
		object.set_meta("vegetation_kind", kind)
		if bool(presentation.reveal):
			object.add_to_group("revealable")
			if revealController != null and revealController.has_method("_apply_material_to_node"):
				revealController._apply_material_to_node(object)


## Resolves biome defaults plus optional archetype-specific presentation rules.
func _vegetationPresentation(generationType: String, kind: String) -> Dictionary:
	var rules: Dictionary = generationVariables.get("vegetationPresentation", {}).get(kind, {})
	var byArchetype: Dictionary = generationVariables.get("vegetationPresentationByArchetype", {})
	var overrides: Dictionary = byArchetype.get(generationType, {}).get(kind, {})
	var presentation := DEFAULT_VEGETATION_PRESENTATION.duplicate(true)
	for key in rules:
		presentation[key] = rules[key]
	for key in overrides:
		presentation[key] = overrides[key]
	return presentation


## The universal tree hull is unchanged; only the large-bush presentation offset
## uses the sprite's visible alpha bottom so its base sits on the tile origin.
func _vegetationSpriteOffset(presentation: Dictionary, kind: String, texture: Texture2D) -> Vector2:
	if kind != "large_bush" or texture == null:
		return presentation.spriteOffset
	var key := texture.resource_path
	if _largeBushOffsets.has(key):
		return Vector2(0.0, float(_largeBushOffsets[key]))
	var image := texture.get_image()
	var bottom := -1
	for y in range(image.get_height() - 1, -1, -1):
		for x in range(image.get_width()):
			if image.get_pixel(x, y).a > 0.0:
				bottom = y
				break
		if bottom >= 0:
			break
	var offsetY := float(presentation.spriteOffset.y)
	if bottom >= 0:
		offsetY = float(texture.get_height()) * 0.5 - float(bottom)
	_largeBushOffsets[key] = offsetY
	return Vector2(0.0, offsetY)
func _tileCollisionShape() -> ConvexPolygonShape2D:
	var tileSize: Vector2i = _map().tile_set.tile_size
	var halfTile := Vector2(tileSize) * 0.5
	var polygon := ConvexPolygonShape2D.new()
	polygon.points = PackedVector2Array([
		Vector2.ZERO,
		Vector2(-halfTile.x, halfTile.y),
		Vector2(0, tileSize.y),
		Vector2(halfTile.x, halfTile.y),
	])
	return polygon


## Preserve the original generated-tree convex hull, centering it horizontally
## and aligning its vertical center with the tile's ground surface.
func _treeCollisionShape() -> ConvexPolygonShape2D:
	var polygon := ConvexPolygonShape2D.new()
	var points := PackedVector2Array()
	var origin := _map().map_to_local(Vector2i.ZERO)
	var alignmentOffset := (_map().map_to_local(Vector2i(1, 0)) - origin) * 0.5
	alignmentOffset.y += _map().tile_set.tile_size.y * 0.5
	for offset in [Vector2i(0, 0), Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(-1, 1)]:
		points.append(_map().map_to_local(offset) - origin + alignmentOffset)
	polygon.set_point_cloud(points)
	return polygon


## Interactables come from recorded, stable source ids; harvested ones stay gone.
## Herbs use the persistent proximity target that launches Clean Cut, so the
## world node survives the minigame and is removed only after the owner accepts.
func _renderInteractables(record: Dictionary) -> void:
	var placements: Dictionary = record.get("interactables", {})
	if placements.is_empty():
		return
	var revealController = get_node_or_null("Entities/PlayerRevealController")
	var fallbackHerbId := str(generationVariables.get("herbId", "golden_alexander"))
	for sourceValue in placements:
		var sourceId := str(sourceValue)
		if session != null and session.isHarvested(sourceId):
			continue
		var entry: Dictionary = placements[sourceValue]
		var isHerb := str(entry.get("type", "")) == "Herbs"
		var scene := HERB_INTERACTABLE_SCENE if isHerb else INTERACTABLE_SCENE
		var newInteractable = scene.instantiate()
		newInteractable.init(entry.get("type", ""), entry.get("name", ""), Vector2i(_map().map_to_local(entry.get("tile", Vector2i.ZERO))))
		newInteractable.sourceId = sourceId
		if isHerb:
			var entryHerbId := str(entry.get("herbId", "")).strip_edges()
			newInteractable.herbId = fallbackHerbId if entryHerbId.is_empty() else entryHerbId
			newInteractable.locationMap = self
		else:
			newInteractable.used.connect(_onInteractableUsed)
		$Entities/Interactables.add_child(newInteractable)
		if !isHerb:
			newInteractable.add_to_group("revealable")
			if revealController != null and revealController.has_method("_apply_material_to_node"):
				revealController._apply_material_to_node(newInteractable)


## Commits one persistent plant's depletion. Reward ownership arrives in B3.5b;
## this only records that the source is spent.
func _onInteractableUsed(sourceId: String) -> void:
	if session == null or sourceId.is_empty():
		return
	session.markHarvested(sourceId)


## Marks an expedition-owned Location visited once its entry chunk is displayed.
func _markExpeditionVisited() -> void:
	if !isExpeditionOwned():
		return
	var expedition = get_node_or_null("/root/TrailExpedition")
	if expedition != null and expedition.has_method("markLocationVisited"):
		expedition.markLocationVisited(session.locationId)


## True when this Location's session is owned by the active Trail expedition.
func isExpeditionOwned() -> bool:
	if session == null:
		return false
	var expedition = get_node_or_null("/root/TrailExpedition")
	if expedition == null or !expedition.has_method("getSession"):
		return false
	return expedition.getSession(str(session.locationId)) == session


## The active harvest owner for this Location, or null when no owner can accept a
## result (ordinary herbs remain unavailable until the Phase D resource owner).
func _harvestOwner():
	if !isExpeditionOwned():
		return null
	return get_node_or_null("/root/TrailExpedition")


## Opens Clean Cut for one recorded herb source. The plant is untouched until the
## owner accepts the result; a cancelled or refused harvest leaves it available.
func requestHerbHarvest(interactable) -> bool:
	if _overviewOpen or isLocationEventOpen() or isDirectShootoutPending() or _state != TransitionState.ACTIVE or interactable == null or !is_instance_valid(interactable) or _harvestOverlay != null:
		return false
	var owner = _harvestOwner()
	if owner == null:
		push_warning("LocationMap: gathering_unavailable (no active herb owner).")
		return false
	var host := get_node_or_null("Minigame")
	if host == null:
		push_warning("LocationMap: no Minigame host for herb picking.")
		return false
	var data = HERB_DATA.new()
	var herb: Dictionary = data.getHerb(str(interactable.herbId))
	data.free()
	if herb.is_empty():
		push_warning("LocationMap: unknown herb '%s'." % str(interactable.herbId))
		return false
	var overlay = HERB_PICKING_SCENE.instantiate()
	overlay.configure({
		"sourceId": str(interactable.sourceId),
		"sessionId": str(session.instanceId),
		"herbId": str(interactable.herbId),
		"questId": owner.getExpeditionQuestId(),
		"seed": HERB_DATA.sourceSeed(str(session.instanceId), str(interactable.sourceId)),
		"baseYield": int(herb.get("baseYield", 4)),
		"maximumQualityBonus": int(herb.get("maximumQualityBonus", 8)),
	})
	host.add_child(overlay)
	_harvestOverlay = overlay
	var player := getPlayer()
	if player != null:
		player.paused = true
	overlay.finished.connect(_onHerbHarvestFinished.bind(interactable))
	overlay.cancelled.connect(_onHerbHarvestCancelled)
	overlay.resultDismissed.connect(_onHerbHarvestResultDismissed)
	return true


func _onHerbHarvestFinished(result: Dictionary, interactable) -> void:
	if session == null:
		_presentHarvestRefusal("missing_session")
		return
	if str(result.get("sourceId", "")) != str(interactable.sourceId) or str(result.get("sessionId", "")) != str(session.instanceId):
		push_warning("LocationMap: herb result does not belong to this source.")
		_presentHarvestRefusal("source_mismatch")
		return
	var owner = _harvestOwner()
	if owner == null:
		_presentHarvestRefusal("gathering_unavailable")
		return
	var outcome: Dictionary = owner.commitHerbHarvest(session.locationId, result)
	if !bool(outcome.get("success", false)):
		push_warning("LocationMap: herb harvest refused (%s)." % str(outcome.get("reason", "")))
		_presentHarvestRefusal(str(outcome.get("reason", "harvest_refused")))
		return
	if is_instance_valid(interactable):
		interactable.queue_free()
	_markClearedIfDepleted()
	_presentHarvestResult(outcome)


## Owner acceptance moves the overlay into its held, readable result state.
func _presentHarvestResult(outcome: Dictionary) -> void:
	if _harvestOverlay != null and is_instance_valid(_harvestOverlay) and _harvestOverlay.has_method("presentResult"):
		_harvestOverlay.presentResult(outcome)


## Refused completions stay readable and leave the plant available.
func _presentHarvestRefusal(reason: String) -> void:
	if _harvestOverlay != null and is_instance_valid(_harvestOverlay) and _harvestOverlay.has_method("presentRefusal"):
		_harvestOverlay.presentRefusal(reason)


func _onHerbHarvestCancelled() -> void:
	_closeHarvestOverlay()


func _onHerbHarvestResultDismissed() -> void:
	_closeHarvestOverlay()


## True while Clean Cut holds the player for the result/refusal acknowledgement.
func blocksJournal() -> bool:
	return _state != TransitionState.ACTIVE or (_harvestOverlay != null and is_instance_valid(_harvestOverlay)) or _overviewOpen or isLocationEventOpen() or isDirectShootoutPending()


## Binds the reusable discovered-chunk overview. The overlay is a child of the
## generated Location scene and shares its lifecycle.
func setOverviewMap(overview: Node) -> void:
	if _overviewMap != null and is_instance_valid(_overviewMap) and _overviewMap.has_signal("closed"):
		var oldCallback := Callable(self, "_onOverviewClosed")
		if _overviewMap.is_connected("closed", oldCallback):
			_overviewMap.disconnect("closed", oldCallback)
	if _overviewOpen:
		closeOverview()
	_overviewMap = overview
	if _overviewMap != null and _overviewMap.has_signal("closed"):
		_overviewMap.closed.connect(_onOverviewClosed)


## Binds the overview to this map's session; Step 19 calls this after session
## resolution during Location initialization.
func bindOverview() -> void:
	if _overviewMap != null and is_instance_valid(_overviewMap) and _overviewMap.has_method("bindLocation"):
		_overviewMap.bindLocation(self)


func getOverviewMap() -> Node:
	return _overviewMap


func isOverviewOpen() -> bool:
	return _overviewOpen


## Overview entry is available only from a settled, interactive Location with no
## other modal owning input.
func canOpenOverview() -> bool:
	if _overviewOpen or !_resumeReady or _state != TransitionState.ACTIVE or isLocationEventOpen() or isDirectShootoutPending():
		return false
	if _harvestOverlay != null and is_instance_valid(_harvestOverlay):
		return false
	var manager = get_node_or_null("/root/SceneManager")
	if manager != null and manager.has_method("isJournalOpen") and bool(manager.isJournalOpen()):
		return false
	if manager != null and manager.has_method("isEventOpen") and bool(manager.isEventOpen()):
		return false
	return true


func openOverview() -> bool:
	if !canOpenOverview():
		return false
	if _overviewMap == null or !is_instance_valid(_overviewMap) or !_overviewMap.has_method("open"):
		return false
	if !bool(_overviewMap.open()):
		return false
	_overviewOpen = true
	_overviewPausedPlayer = false
	var player := getPlayer()
	if player != null and !player.paused:
		player.paused = true
		_overviewPausedPlayer = true
	var director = _interactionDirector()
	if director != null and director.has_method("setSuspended"):
		director.setSuspended(true)
	_setSensorsEnabled(false)
	return true


func closeOverview() -> void:
	if !_overviewOpen:
		return
	if _overviewMap != null and is_instance_valid(_overviewMap) and _overviewMap.has_method("close"):
		_overviewMap.close()
		if _overviewOpen:
			_finishOverviewClose()
		return
	_finishOverviewClose()


func toggleOverview() -> bool:
	if _overviewOpen:
		closeOverview()
		return true
	return openOverview()


func _onOverviewClosed() -> void:
	if !_overviewOpen:
		return
	_finishOverviewClose()


## Restores only the controls this overview acquired.
func _finishOverviewClose() -> void:
	_overviewOpen = false
	if _overviewPausedPlayer:
		var player := getPlayer()
		if player != null:
			player.paused = false
		_overviewPausedPlayer = false
	var director = _interactionDirector()
	if director != null and director.has_method("setSuspended"):
		director.setSuspended(false)
	if _state == TransitionState.ACTIVE:
		_setSensorsEnabled(true)


func _interactionDirector():
	return get_node_or_null("Entities/LocationInteractionDirector")


func _closeHarvestOverlay() -> void:
	if _harvestOverlay != null and is_instance_valid(_harvestOverlay):
		_harvestOverlay.queue_free()
	_harvestOverlay = null
	var player := getPlayer()
	if player != null:
		player.paused = false


## The expedition marks a Location cleared only after every authored source in
## every generated chunk has been depleted.
func _markClearedIfDepleted() -> void:
	if session == null:
		return
	var owner = _harvestOwner()
	if owner == null:
		return
	if generatedChunks.size() < session.layoutChunks.size():
		return
	for chunk in generatedChunks:
		var placements: Dictionary = generatedChunks[chunk].get("interactables", {})
		for sourceValue in placements:
			if !session.isHarvested(str(sourceValue)):
				return
	owner.markLocationCleared(session.locationId)


func _addExits(record: Dictionary) -> void:
	var openBorders: Dictionary = record.get("openBorders", {})
	for border in BORDERS:
		var openBorder = openBorders.get(border, null)
		if openBorder == null:
			continue
		var area := Area2D.new()
		area.name = "%s_%s" % [currentChunk, border]
		area.monitoring = false
		area.body_entered.connect(checkIfChangeChunk.bind(border, HelperVariables.cardinalDirections[border]))
		$Entities/Exits.add_child(area)
		for tileValue in openBorder.tiles:
			var sensorTile: Vector2i = tileValue
			match border:
				"left":
					sensorTile.x -= 1
				"right":
					sensorTile.x += 1
				"top":
					sensorTile.y = -1
				"bottom":
					sensorTile.y = chunkSize.y
			area.add_child(_sensorCollision(sensorTile))


## @param record generated chunk record for the displayed chunk.
func _renderChunkEntrances(record: Dictionary) -> void:
	if session == null:
		return
	var container := get_node_or_null("Entities/ChunkEntrances")
	if container == null:
		return
	var openBorders: Dictionary = record.get("openBorders", {})
	for border in BORDERS:
		if !_isLogicalChunkExit(border):
			continue
		var openBorder = openBorders.get(border, null)
		if openBorder == null:
			continue
		for tileValue in openBorder.get("tiles", []):
			var tile: Vector2i = tileValue
			var indicator = CHUNK_ENTRANCE_SCENE.instantiate()
			indicator.configure(tile, border)
			container.add_child(indicator)
			indicator.position = _map().map_to_local(tile)
			indicator.name = "%s_%s_%d_%d" % [currentChunk, border, tile.x, tile.y]


## @param border border name in BORDERS.
func _isLogicalChunkExit(border: String) -> bool:
	if session == null:
		return false
	var direction = HelperVariables.cardinalDirections.get(border, null)
	if !(direction is Vector2i):
		return false
	return session.hasChunk(currentChunk + direction)


## Sorted opening tiles of the indicators currently present under the map.
func getEntranceIndicatorTiles() -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	var container := get_node_or_null("Entities/ChunkEntrances")
	if container == null:
		return tiles
	for child in container.get_children():
		var tileValue = child.get_meta("tile", null)
		if tileValue is Vector2i:
			tiles.append(tileValue)
	tiles.sort_custom(func(a: Vector2i, b: Vector2i):
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x
	)
	return tiles


## Thin outward sensor shape; it never covers the playable tile under the player.
## Polygon points are relative to the sensor's own origin, not map coordinates.
func _sensorCollision(collisionPosition: Vector2i) -> CollisionShape2D:
	var areaShape := CollisionShape2D.new()
	areaShape.name = str(collisionPosition)
	areaShape.position = _map().map_to_local(collisionPosition)
	areaShape.shape = _tileCollisionShape()
	return areaShape


## Explicit Overworld exit: one interaction target just inside the entry border.
func _addLocationExit(record: Dictionary) -> void:
	if currentChunk != entryChunk or record.is_empty():
		return
	var exit = EXIT_SCENE.instantiate()
	exit.position = _map().map_to_local(_arrivalTile(entryBorder))
	$Entities/Interactables.add_child(exit)


## Border sensor callback. Only one crossing may exist; the request is ignored
## while waiting, committing, or when this border has no authored opening.
func checkIfChangeChunk(body, direction: String, _directionRelative = Vector2i.ZERO) -> void:
	if body == null or body.name != "PlayerActor":
		return
	requestChunkCrossing(direction)


func requestChunkCrossing(direction: String) -> bool:
	if _overviewOpen or isLocationEventOpen() or isDirectShootoutPending() or !_resumeReady or _state != TransitionState.ACTIVE:
		return false
	if session == null or !session.hasChunk(currentChunk + HelperVariables.cardinalDirections[direction]):
		return false
	var player := getPlayer()
	if player == null or player.paused:
		return false
	var openBorder = generatedChunks.get(currentChunk, {}).get("openBorders", {}).get(direction, null)
	if openBorder == null:
		return false
	_crossingOriginChunk = currentChunk
	_crossingFailed = false
	_requestedDirection = direction
	_requestedChunk = currentChunk + HelperVariables.cardinalDirections[direction]
	_crossingPausedPlayer = false
	_crossingSuspendedDirector = false
	if !player.paused:
		player.paused = true
		_crossingPausedPlayer = true
	var director = _interactionDirector()
	if director != null and director.has_method("setSuspended") and !bool(director.get("suspended")):
		director.setSuspended(true)
		_crossingSuspendedDirector = true
	_setSensorsEnabled(false)
	_state = TransitionState.FADING_OUT
	if !generatedChunks.has(_requestedChunk):
		requestChunk(_requestedChunk, true)
	var transition = _chunkTransition()
	if transition != null:
		transition.fade_out()
	_continueCrossingAfterFadeOut()
	return true


func _continueCrossingAfterFadeOut() -> void:
	if _state != TransitionState.FADING_OUT:
		return
	var transition = _chunkTransition()
	if transition != null and !transition.is_opaque():
		await transition.fade_out_finished
	if !is_inside_tree() or _state != TransitionState.FADING_OUT:
		return
	if _crossingFailed:
		_finishFailedCrossing()
		return
	if generatedChunks.has(_requestedChunk):
		_state = TransitionState.COMMITTING
		_commitArrival()
	else:
		_state = TransitionState.WAITING_FOR_GENERATION
		set_process(true)


## Commits the requested crossing behind the opaque fade. Placement and sensors
## settle before fade-in; control and arrival actions restore only afterward.
func _commitArrival() -> void:
	if _state != TransitionState.COMMITTING and _state != TransitionState.WAITING_FOR_GENERATION:
		return
	_state = TransitionState.COMMITTING
	set_process(false)
	if !generatedChunks.has(_requestedChunk):
		_state = TransitionState.WAITING_FOR_GENERATION
		set_process(true)
		return
	currentChunk = _requestedChunk
	await showArrivalChunk(_requestedDirection)
	if !is_inside_tree():
		return
	await get_tree().physics_frame
	if !is_inside_tree():
		return
	_setSensorsEnabled(true)
	await get_tree().physics_frame
	if !is_inside_tree():
		return
	_state = TransitionState.FADING_IN
	var transition = _chunkTransition()
	if transition != null:
		transition.fade_in()
		await transition.fade_in_finished
		if !is_inside_tree():
			return
	_requestedDirection = ""
	_requestedChunk = Vector2i.ZERO
	_crossingFailed = false
	_state = TransitionState.ACTIVE
	_restoreCrossingControls()
	requestChunkNeighborhood(currentChunk)
	_offerLocationEvent(_lastCommitWasFirstDiscovery)


func _restoreCrossingControls() -> void:
	var director = _interactionDirector()
	if _crossingSuspendedDirector and director != null and director.has_method("setSuspended"):
		director.setSuspended(false)
	_crossingSuspendedDirector = false
	if _crossingPausedPlayer:
		var player := getPlayer()
		if player != null:
			player.paused = false
	_crossingPausedPlayer = false


func _chunkTransition():
	return get_node_or_null("ChunkTransition")


func _setSensorsEnabled(enabled: bool) -> void:
	var exits := get_node_or_null("Entities/Exits")
	if exits == null:
		return
	for area in exits.get_children():
		if area is Area2D:
			area.set_deferred("monitoring", enabled)



## The arrival tile is the opposite border's halfway tile moved inward two tiles;
## an unwalkable result falls back to a deterministic bounded search.
func _arrivalTile(border: String) -> Vector2i:
	var record: Dictionary = generatedChunks.get(currentChunk, {})
	var recordedArrival = record.get("arrivalTiles", {}).get(border, null)
	if recordedArrival is Vector2i and _isValidArrivalTile(recordedArrival, true):
		return recordedArrival
	var openBorder = record.get("openBorders", {}).get(border, null)
	# The authored open border is the guaranteed entry; fall back to the border
	# midpoint only when the record has no opening.
	var start: Vector2i = openBorder.get("halfwayTile", _borderMidpoint(border)) if openBorder != null else _borderMidpoint(border)
	var inward := _inwardStep(border)
	var candidate: Vector2i = start + inward * ARRIVAL_INWARD_TILES
	if _isValidArrivalTile(candidate, true):
		return candidate
	for radius in range(1, ARRIVAL_SEARCH_RADIUS + 1):
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if absi(dx) != radius and absi(dy) != radius:
					continue
				var searchTile := candidate + Vector2i(dx, dy)
				if _isValidArrivalTile(searchTile, true):
					return searchTile
	# Seeds whose border band is entirely forest/water still need a real interior
	# tile: take the nearest walkable one to the intended arrival instead of
	# spawning inside a wall or a one-tile pocket.
	var fallback := _nearestWalkableInteriorTile(candidate)
	return fallback if fallback.x >= 0 else candidate


## Deterministic whole-chunk scan for the walkable interior tile closest to a
## target cell (Manhattan distance, then row/column order). Returns (-1,-1) when
## no interior tile with clearance is walkable.
func _nearestWalkableInteriorTile(target: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var bestDistance := 1 << 30
	for y in range(ARRIVAL_INWARD_TILES, chunkSize.y - ARRIVAL_INWARD_TILES):
		for x in range(ARRIVAL_INWARD_TILES, chunkSize.x - ARRIVAL_INWARD_TILES):
			var cell := Vector2i(x, y)
			if !_isValidArrivalTile(cell, true):
				continue
			var distance := absi(cell.x - target.x) + absi(cell.y - target.y)
			if distance < bestDistance:
				bestDistance = distance
				best = cell
	return best


## A valid arrival is a walkable interior tile with at least two walkable
## cardinal neighbours, so a fresh seed can never strand the player in a
## one-tile pocket.
func _isValidArrivalTile(cell: Vector2i, physicsClearance: bool = false) -> bool:
	if cell.x < ARRIVAL_INWARD_TILES or cell.y < ARRIVAL_INWARD_TILES:
		return false
	if cell.x > chunkSize.x - 1 - ARRIVAL_INWARD_TILES or cell.y > chunkSize.y - 1 - ARRIVAL_INWARD_TILES:
		return false
	if !_isWalkableTile(cell):
		return false
	if physicsClearance and !_hasArrivalBodyClearance(cell):
		return false
	var openNeighbours := 0
	for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var neighbour: Vector2i = cell + direction
		if neighbour.x >= ARRIVAL_INWARD_TILES and neighbour.y >= ARRIVAL_INWARD_TILES and neighbour.x <= chunkSize.x - 1 - ARRIVAL_INWARD_TILES and neighbour.y <= chunkSize.y - 1 - ARRIVAL_INWARD_TILES and _isWalkableTile(neighbour):
			openNeighbours += 1
	return openNeighbours >= 2


func _hasArrivalBodyClearance(cell: Vector2i) -> bool:
	var playerShape := CircleShape2D.new()
	playerShape.radius = 5.0
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = playerShape
	query.transform = Transform2D(0, _map().map_to_local(cell))
	query.collision_mask = 3
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var player := getPlayer()
	if player != null:
		query.exclude = [player.get_rid()]
	return get_world_2d().direct_space_state.intersect_shape(query).is_empty()


func _initialSpawnTile() -> Vector2i:
	var saved = _vectorFrom(_pendingContext.get("playerPosition", null))
	if saved != null and _isInsidePlayableArea(saved):
		var cell := _map().local_to_map(saved)
		if _isValidArrivalTile(cell, true):
			return cell
	return _arrivalTile(entryBorder)


func _isWalkableTile(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= chunkSize.x or cell.y >= chunkSize.y:
		return false
	var tiles: Dictionary = generatedChunks.get(currentChunk, {}).get("tiles", {})
	if tiles.is_empty():
		return false
	return int(tiles.get(cell, -1)) == 1


func _isInsidePlayableArea(worldPosition: Vector2) -> bool:
	var cell := _map().local_to_map(worldPosition)
	return cell.x >= 0 and cell.y >= 0 and cell.x < chunkSize.x and cell.y < chunkSize.y


func _inwardStep(border: String) -> Vector2i:
	return Geometry.inwardDirection(border)


func _borderMidpoint(border: String) -> Vector2i:
	return Geometry.borderMidpoint(border, chunkSize)


func _oppositeBorder(border: String) -> String:
	return Geometry.oppositeBorder(border)


## @param record generated chunk record.
func _applyCameraLimits(record: Dictionary = {}) -> void:
	var map := _map()
	var camera: Camera2D = null
	var player := getPlayer()
	if player != null:
		camera = player.get_node_or_null("Camera2D")
	if map == null or map.tile_set == null or camera == null:
		return
	var bounds: Rect2 = Geometry.playableWorldBounds(map, chunkSize)
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return
	camera.limit_left = floori(bounds.position.x)
	camera.limit_top = floori(bounds.position.y)
	camera.limit_right = ceili(bounds.end.x)
	camera.limit_bottom = ceili(bounds.end.y + _bottomTreeSpriteOverhang(record))
	camera.reset_smoothing()


func _bottomTreeSpriteOverhang(record: Dictionary) -> float:
	var map := _map()
	if map == null or map.tile_set == null:
		return 0.0
	var halfTileHeight := float(map.tile_set.tile_size.y) * 0.5
	var generationType := str(record.get("generationType", ""))
	var overhang := 0.0
	for entryValue in record.get("vegetation", []):
		var entry: Dictionary = entryValue
		if !bool(entry.get("blocking", true)):
			continue
		var tile: Vector2i = entry.get("tile", Vector2i.ZERO)
		if !Geometry.isInside(tile, chunkSize) or tile.y < chunkSize.y - 2:
			continue
		var spriteName := str(entry.get("sprite", ""))
		if spriteName.is_empty():
			continue
		var kind := str(entry.get("kind", "tree"))
		var presentation := _vegetationPresentation(generationType, kind)
		var texture: Texture2D = load("res://Assets/%s/%s.png" % [str(presentation.spriteType), spriteName])
		if texture == null:
			continue
		var spriteOffset: Vector2 = presentation.get("spriteOffset", Vector2.ZERO)
		var bottom: float = spriteOffset.y + float(texture.get_height()) * 0.5 - halfTileHeight
		overhang = maxf(overhang, bottom)
	return overhang


func _map() -> TileMap:
	return get_node_or_null("Map") as TileMap


func _vectorFrom(value):
	if value is Vector2:
		return value
	if value is Vector2i:
		return Vector2(value)
	return null


## Frees the previous display. The player is the only persistent entity.
func resetChunk() -> void:
	var map := _map()
	if map != null:
		map.clear()
	var player := getPlayer()
	for entityNode in $Entities.get_children():
		for node in entityNode.get_children():
			if node == player or node.name == "PlayerActor":
				continue
			entityNode.remove_child(node)
			node.queue_free()

