extends TileMap

@onready var cutsceneTriggerScene = preload("res://Nodes/Cutscene/LocationCutsceneTrigger.tscn")
@onready var trailReturnScene = preload("res://UI/Trail Return/TrailReturn.tscn")
const FLOATING_ICON_SCENE := preload("res://Nodes/Floating Icon/FloatingIcon.tscn")
const EXPEDITION_ENTRANCE_ICON := preload("res://Assets/Icons/ClearwaterGroveIcon.png")
const SpawnDataScript = preload("res://Data/Overworld/SpawnData.gd")
const SpawnDirectorScript = preload("res://Overworld/OverworldSpawnDirector.gd")
const VISUAL_ACTOR_SCENE := preload("res://Actors/Overworld/OverworldActor.tscn")

## Trail Return screen instance while the expedition loot is pending.
var _trailReturnScreen = null
## Dynamic visual party state (Docs/System Design/Overworld Spawns.md).
var _visualSpawnDirector = null
var _spawnClock := 0.0
var _visualPartiesById := {}
var _presentLocalTilesByChunk := {}
var _reservedLocalTilesByChunk := {}

var currentChunk = null
var currentlyLoadedChunks = []
var loadingChunk = true

# Chunk scene / cell cache, background-parse bookkeeping and the budgeted
# merged-layer write queue (see OverworldChunkStreamCache.gd; extracted so the
# streaming logic is testable without a scene tree).
var streamCache := OverworldChunkStreamCache.new()

# Shared chunk/cell decoding (extracted; see OverworldChunkReader.gd and
# OverworldCoordinates.gd). Built lazily because _process's init() is the
# live entry point.
var _coordinates: OverworldCoordinates = null
var _chunkReader: OverworldChunkReader = null


func _getCoordinates() -> OverworldCoordinates:
	if _coordinates == null:
		_coordinates = OverworldCoordinates.new(self, $OverworldTileChunkTemplate)
	return _coordinates


func _getChunkReader() -> OverworldChunkReader:
	if _chunkReader == null:
		_chunkReader = OverworldChunkReader.new(_getCoordinates())
	return _chunkReader


func _process(delta):
	if _visualSpawnDirector != null:
		_spawnClock += delta
		_updateVisualParties(_spawnClock)
	if currentChunk == null:
		init()
	pollChunkScenes()
	processPendingChunkLoads()
	processCellOps()
	if !loadingChunk and local_to_map(to_local($Actors/PlayerOverworldActor.position)) != currentChunk:
		loadingChunk = true
		currentChunk = local_to_map($Actors/PlayerOverworldActor.position)
		var newCurrentlyLoadedChunks = getAdjacentChunks()
		setAdjacentChunks(newCurrentlyLoadedChunks)
		currentlyLoadedChunks = newCurrentlyLoadedChunks
		removeFarawayObjects()
		# Zone change check after entering the new chunk.
		MusicPlayer.on_overworld_chunk(currentChunk)
		# Parse the chunk scenes the next crossing will need on a background
		# thread, then drop the caches for the chunks far behind the player.
		preloadChunkScenes()
		pruneChunkCaches()
		reconcileExpeditionLocations()
		loadingChunk = false

func init() -> void:
	# The Overworld is not a Town context: clear a stale Town flag so no Trail
	# can be started from a scene without a departure interaction.
	Locations.enterOverworld()
	currentChunk = Overworld.spawnChunk
	if !setChunk() and !streamCache.pendingChunkLoads.has(currentChunk):
		streamCache.pendingChunkLoads.append(currentChunk)
	var newCurrentlyLoadedChunks = getAdjacentChunks()
	setAdjacentChunks(newCurrentlyLoadedChunks)
	currentlyLoadedChunks = newCurrentlyLoadedChunks
	# Use canonical shared-coordinate placement so map projection, actor spawn
	# and coordinate conversion agree.
	$Actors/PlayerOverworldActor.position = _getCoordinates().chunkTileToWorld(Overworld.spawnChunk, Overworld.spawnTile)
	# Live player state for the Journal map; the placement also initializes
	# the autoload's last-known position (see Globals/Overworld.gd).
	Overworld.registerLivePlayer($Actors/PlayerOverworldActor)
	loadingChunk = false
	# Zone music for the chunk the player spawns in (MusicPlayer decides by
	# the zone bands in Data/Music/MusicData.gd; only zone changes restart).
	MusicPlayer.on_overworld_chunk(currentChunk)
	# Parse nearby chunk scenes ahead of time on a background thread.
	preloadChunkScenes()
	pruneChunkCaches()
	# Expedition Locations are dynamic: reconcile them on every Overworld init and
	# whenever the expedition changes (departure, reseed, Trail end).
	var expedition = get_node_or_null("/root/TrailExpedition")
	if expedition != null and expedition.has_signal("expeditionChanged"):
		var callback := Callable(self, "reconcileExpeditionLocations")
		if !expedition.is_connected("expeditionChanged", callback):
			expedition.connect("expeditionChanged", callback)
	reconcileExpeditionLocations()
	_initializeVisualSpawner()
	_planVisualSpawnTick()


func _exit_tree() -> void:
	_disposeVisualSpawner()
	var expedition = get_node_or_null("/root/TrailExpedition")
	if expedition != null and expedition.has_signal("expeditionChanged"):
		var callback := Callable(self, "reconcileExpeditionLocations")
		if expedition.is_connected("expeditionChanged", callback):
			expedition.disconnect("expeditionChanged", callback)
	# Any transition that destroys the Overworld (enterLocation included)
	# snapshots the exact player position first: Journal map last-known state
	# and re-entry seeding stay in sync (see Globals/Overworld.gd).
	Overworld.clearLivePlayer()
	# Drain background chunk parses and release the streaming caches so the
	# scene does not leave loaders/resources behind.
	streamCache.dispose()
	streamCache = null
	if _coordinates != null:
		_coordinates.dispose()
		_coordinates = null
	_chunkReader = null


#######################
### Chunk functions ###
#######################

func setChunk(chunkLocation: Vector2i = currentChunk) -> bool:
	# Returns false when the chunk scene is still parsing on the background
	# loader; the caller retries later (see pendingChunkLoads).
	if !isChunkSceneReady(chunkLocation):
		return false
	var chunkScene = getChunkScene(chunkLocation)
	if chunkScene == null:
		push_warning("No chunk for x: {x}, y: {y}".format({ "x": chunkLocation.x, "y": chunkLocation.y }))
		# Mark missing chunks as handled so they are not retried every frame.
		streamCache.loadedChunkCells[chunkLocation] = true
		return true
	var chunkRead = _getChunkReader().readChunk(chunkLocation, chunkScene)
	if !chunkRead["errors"].is_empty():
		for error in chunkRead["errors"]:
			push_error(str(error))
		# Do not render a partial chunk or retry malformed data every frame.
		streamCache.loadedChunkCells[chunkLocation] = true
		return true
	var cellData: PackedInt32Array = chunkRead["cells"]
	streamCache.chunkCellDataCache[chunkLocation] = cellData
	streamCache.loadedChunkCells[chunkLocation] = true
	if !streamCache.presentChunkCells.has(chunkLocation):
		queueCellOp(chunkLocation, cellData, true)
	# Per-chunk data scripts (locations) are read by the shared chunk reader on
	# a bare script instance; the scene never enters the tree.
	var locations = chunkRead["locations"]
	_cacheChunkSpawnTiles(chunkLocation, cellData, locations)
	for location in locations:
		if !isOverworldObjectLoaded(location, "Locations"):
			createLocation(location, chunkLocation, locations[location].tiles, bool(locations[location].get("pregenerated", false)), bool(locations[location].get("isTown", false)), str(locations[location].get("secret_id", "")), locations[location])
	var triggers = chunkRead.get("triggers", {})
	for triggerName in triggers:
		if !isOverworldObjectLoaded(triggerName, "Triggers"):
			createTrigger(triggerName, chunkLocation, triggers[triggerName])
	reconcileExpeditionLocations()
	return true

func setAdjacentChunks(newAdjacentChunks: Array) -> void:
	# Erase every merged chunk that is neither the player's chunk nor one of
	# its neighbours (also covers chunks left over from earlier positions,
	# e.g. the spawn chunk).
	for loadedChunkLocation in streamCache.loadedChunkCells.keys():
		if !OverworldChunkStreamCache.isKept(loadedChunkLocation, currentChunk, newAdjacentChunks):
			unloadChunk(loadedChunkLocation)
	for currentAdjacentChunk in newAdjacentChunks:
		if streamCache.loadedChunkCells.has(currentAdjacentChunk):
			continue
		# Chunks whose scene is still parsing load on a later frame instead
		# of blocking this one.
		if !setChunk(currentAdjacentChunk) and !streamCache.pendingChunkLoads.has(currentAdjacentChunk):
			streamCache.pendingChunkLoads.append(currentAdjacentChunk)

func getAdjacentChunks() -> Array:
	var adjacentChunks = []
	for adjacentChunkDirection in HelperVariables.adjacentDirections:
		var adjacentChunkLocation = currentChunk + adjacentChunkDirection
		adjacentChunks.append(adjacentChunkLocation)
	return adjacentChunks

# The chunk's first cell on the shared template grid.
func getChunkBaseCell(chunkLocation: Vector2i) -> Vector2i:
	return _getCoordinates().chunkToBaseCell(chunkLocation)

# The chunk's tiles as shared template-grid cells, decoded once from the
# scene's baked tile_data and cached. Chunks without a scene decode empty.
func getChunkCellData(chunkLocation: Vector2i) -> PackedInt32Array:
	if streamCache.chunkCellDataCache.has(chunkLocation):
		return streamCache.chunkCellDataCache[chunkLocation]
	var cellData = PackedInt32Array()
	var chunkScene = streamCache.chunkScenes.get(chunkLocation, null)
	if chunkScene != null:
		cellData = _getChunkReader().readCells(chunkLocation, chunkScene)
	streamCache.chunkCellDataCache[chunkLocation] = cellData
	return cellData

# Queues a write/erase of the chunk's cells, processed a slice per frame by
# processCellOps(). Any already queued op for the same chunk is replaced (a
# fully rewritten chunk is harmless; erasing absent cells is a no-op).
func queueCellOp(chunkLocation: Vector2i, cellData: PackedInt32Array, write: bool) -> void:
	streamCache.queueCellOp(chunkLocation, cellData, write)

# Runs queued cell writes/erases, at most OverworldChunkStreamCache.CELL_OP_BUDGET
# cells per frame, so a chunk transition's work spreads over a few frames.
func processCellOps() -> void:
	streamCache.processCellOps($MergedTiles)

# Keeps the scene/cell caches bounded around the player: the current chunk plus
# the preload ring. Chunks still present in the merged layer always keep their
# cells, because unloading needs them to erase.
func pruneChunkCaches() -> void:
	streamCache.prune(OverworldChunkStreamCache.keptChunks(currentChunk))

###################################
### Chunk scene loading (async) ###
###################################

func getChunkPath(chunkLocation: Vector2i) -> String:
	return WorldData.getChunkPath(chunkLocation)

# Parses a chunk scene on a background thread before it is needed, so
# first-time chunk loads don't stall a frame on disk I/O and scene parsing.
func requestChunkScene(chunkLocation: Vector2i) -> void:
	streamCache.requestScene(chunkLocation, getChunkPath(chunkLocation))

# Moves finished background parses into the chunk scene cache.
func pollChunkScenes() -> void:
	streamCache.pollScenes()

# True when getChunkScene() can return the chunk's scene right away: cached
# (loaded or missing), not requested, or its background parse is finished.
func isChunkSceneReady(chunkLocation: Vector2i) -> bool:
	return streamCache.isSceneReady(chunkLocation, getChunkPath(chunkLocation))

# Returns the PackedScene for a chunk (from the cache, a finished background
# parse, or a direct load), or null when there is no chunk scene file. Call
# isChunkSceneReady() first: a still-parsing path would wait for the whole
# loader queue here.
func getChunkScene(chunkLocation: Vector2i) -> PackedScene:
	return streamCache.getScene(chunkLocation, getChunkPath(chunkLocation))

# Loads chunks whose background parse finished after they were needed.
func processPendingChunkLoads() -> void:
	if streamCache.pendingChunkLoads.is_empty():
		return
	# Drop chunks the player has moved away from.
	var adjacentChunks = getAdjacentChunks()
	var stillWanted = []
	for chunkLocation in streamCache.pendingChunkLoads:
		if OverworldChunkStreamCache.isKept(chunkLocation, currentChunk, adjacentChunks):
			stillWanted.append(chunkLocation)
	streamCache.pendingChunkLoads = stillWanted
	for chunkLocation in streamCache.pendingChunkLoads.duplicate():
		if streamCache.loadedChunkCells.has(chunkLocation):
			streamCache.pendingChunkLoads.erase(chunkLocation)
			continue
		if setChunk(chunkLocation):
			streamCache.pendingChunkLoads.erase(chunkLocation)

# Preloads every chunk scene within two chunks of the player, nearest first,
# so the chunks needed on the next boundary crossing are already parsed.
func preloadChunkScenes() -> void:
	# Headless test runs quit without joining ResourceLoader's background
	# tasks, which leaves loader objects behind at exit. Preloading is a
	# runtime-only optimization, so skip it in headless mode.
	if DisplayServer.get_name() == "headless":
		return
	for radius in range(1, OverworldChunkStreamCache.PRELOAD_RADIUS + 1):
		for x in range(currentChunk.x - radius, currentChunk.x + radius + 1):
			for y in range(currentChunk.y - radius, currentChunk.y + radius + 1):
				requestChunkScene(Vector2i(x, y))

func unloadChunk(chunk: Vector2i) -> void:
	# Unload by erasing the chunk's cached cells from the merged layer
	# (queued; processed a slice per frame).
	streamCache.unload(chunk)
	_presentLocalTilesByChunk.erase(chunk)
	_reservedLocalTilesByChunk.erase(chunk)
	

##########################
### Location functions ###
##########################

## Reconciles the active expedition's dynamic generated-Location areas. They are
## never part of the map manifest or Journal: each saved descriptor spawns one
## area at its deterministic Overworld anchor while its chunk is streamed in, and
## the area is removed when the expedition ends, the anchor streams out or the
## descriptor changes.
func reconcileExpeditionLocations() -> void:
	var expedition = get_node_or_null("/root/TrailExpedition")
	var descriptors: Array = []
	if expedition != null and expedition.has_method("getLocationDescriptors"):
		descriptors = expedition.getLocationDescriptors()
	var wanted := {}
	var ordered := []
	var streamReady: bool = currentChunk != null and typeof(currentChunk) == TYPE_VECTOR2I
	for value in descriptors:
		if !(value is Dictionary):
			continue
		var descriptor: Dictionary = value
		var signature := _expeditionDescriptorSignature(descriptor)
		if signature.is_empty():
			continue
		var chunk = descriptor.get("anchor_chunk", null)
		if !streamReady or !OverworldChunkStreamCache.isKept(chunk, currentChunk, currentlyLoadedChunks):
			continue
		var locationId := str(descriptor.location_id)
		if wanted.has(locationId):
			continue
		wanted[locationId] = signature
		ordered.append(descriptor)
	var present := {}
	for location in $Locations.get_children():
		if !location.is_in_group("expedition_locations"):
			continue
		var locationId := str(location.name)
		var signature := str(wanted.get(locationId, ""))
		if signature.is_empty() or str(location.get_meta("expedition_signature", "")) != signature:
			_removeExpeditionArea(location)
			continue
		present[locationId] = true
	for value in ordered:
		var descriptor: Dictionary = value
		var locationId := str(descriptor.location_id)
		if present.has(locationId):
			continue
		_createExpeditionArea(descriptor, str(wanted[locationId]))
		present[locationId] = true


## Canonical identity of one dynamic entrance. Empty when the descriptor cannot
## produce a valid streamed area. Cache changes must change the signature.
## param: descriptor Dictionary with the generated Location fields.
func _expeditionDescriptorSignature(descriptor: Dictionary) -> String:
	var locationId := str(descriptor.get("location_id", "")).strip_edges()
	var definitionId := str(descriptor.get("definition_id", "")).strip_edges()
	var inputSetId := str(descriptor.get("input_set_id", "")).strip_edges()
	var sessionId := str(descriptor.get("session_id", "")).strip_edges()
	var scenePath := str(descriptor.get("scene_path", "")).strip_edges()
	var chunk = descriptor.get("anchor_chunk", null)
	var tile = descriptor.get("anchor_tile", null)
	if locationId.is_empty() or definitionId.is_empty() or inputSetId.is_empty() or sessionId.is_empty() or scenePath.is_empty():
		return ""
	if typeof(chunk) != TYPE_VECTOR2I or typeof(tile) != TYPE_VECTOR2I:
		return ""
	return "%s|%s|%s|%s|%d,%d|%d,%d|%s" % [
		locationId, definitionId, inputSetId, sessionId,
		(chunk as Vector2i).x, (chunk as Vector2i).y,
		(tile as Vector2i).x, (tile as Vector2i).y,
		scenePath,
	]


## Creates one dynamic entrance bound to its saved descriptor and signature.
## param: descriptor Dictionary; signature String from _expeditionDescriptorSignature.
func _createExpeditionArea(descriptor: Dictionary, signature: String) -> void:
	var locationId := str(descriptor.location_id)
	var chunk: Vector2i = descriptor.anchor_chunk
	var tile: Vector2i = descriptor.anchor_tile
	var area := Area2D.new()
	area.name = locationId
	area.position = _getCoordinates().chunkTileToWorld(chunk, tile)
	area.add_to_group("expedition_locations")
	area.set_meta("expedition_descriptor", descriptor.duplicate(true))
	area.set_meta("expedition_signature", signature)
	area.set_meta("entry_armed", false)
	area.add_child(_localTileDiamond(chunk, tile))
	# The player's collision shape sits above its origin, so a one-tile
	# entrance needs a second diamond at the body level to trigger while the
	# wagon is standing on the marked tile.
	var bodyOffset := _playerBodyOffset()
	if !bodyOffset.is_zero_approx():
		area.add_child(_localTileDiamond(chunk, tile, bodyOffset))
	var marker := FLOATING_ICON_SCENE.instantiate()
	marker.name = "Marker"
	marker.position = Vector2(0, -30)
	marker.scale = Vector2(1.5, 1.5)
	marker.z_index = 20
	marker.icon = EXPEDITION_ENTRANCE_ICON
	area.add_child(marker)
	area.body_entered.connect(_enterExpeditionLocation.bind(descriptor, area))
	area.body_exited.connect(_armExpeditionArea.bind(area))
	$Locations.add_child(area)
	_armExpeditionAreaWhenClear(area)


## New entrances created around the returning player must not fire until the
## player leaves the marked tile once; entrances created elsewhere arm at once.
func _armExpeditionAreaWhenClear(area: Area2D) -> void:
	for _frame in 2:
		await get_tree().physics_frame
	if !is_instance_valid(area) or !area.is_inside_tree():
		return
	var player = get_node_or_null("Actors/PlayerOverworldActor")
	if player != null and (player.position.distance_to(area.position) <= 1.0 or area.overlaps_body(player)):
		return
	area.set_meta("entry_armed", true)


func _armExpeditionArea(_body: Node2D, area: Area2D) -> void:
	if is_instance_valid(area):
		area.set_meta("entry_armed", true)


## Detaches an obsolete entrance before queueing its destruction so a same-id
## replacement can use the exact Location node name immediately.
func _removeExpeditionArea(area: Node) -> void:
	if area.get_parent() == $Locations:
		$Locations.remove_child(area)
	area.queue_free()


## The authored diamond of one Overworld tile, relative to the area's position.
## The shape's points are already local to the collision node; only the node
## position moves from world space to the area's origin plus an optional offset.
func _localTileDiamond(chunk: Vector2i, tile: Vector2i, offset := Vector2.ZERO) -> CollisionShape2D:
	var shape: CollisionShape2D = createCollisionWithPosition(tile, chunk)
	shape.position = offset
	return shape


## The Overworld player's collision-shape offset from its origin. Expedition
## entrances use it so the hitbox reaches the wagon body standing on the tile.
func _playerBodyOffset() -> Vector2:
	var shape = get_node_or_null("Actors/PlayerOverworldActor/CollisionShape2D")
	return shape.position if shape is CollisionShape2D else Vector2.ZERO


## Enters one expedition Location with its explicit definition/session context.
## The Overworld autoload keeps the exact entrance anchor, so the generated
## Location's explicit exit returns to this tile.
func _enterExpeditionLocation(body: Node2D, descriptor: Dictionary, sourceArea: Area2D = null) -> void:
	if body.name != "PlayerOverworldActor":
		return
	if sourceArea != null and (!is_instance_valid(sourceArea) or !bool(sourceArea.get_meta("entry_armed", false))):
		return
	var locationId := str(descriptor.get("location_id", ""))
	var expedition = get_node_or_null("/root/TrailExpedition")
	if expedition == null or !expedition.hasLocation(locationId):
		return
	if !Locations.canAccessLocation(false):
		push_warning("Overworld: '%s' requires an active Trail." % locationId)
		return
	Locations.enterNonTownLocation(locationId)
	expedition.markLocationVisited(locationId)
	HelperFunctions.changeSceneWhenReady("wfc_location", {
		"location": locationId,
		"definitionId": str(descriptor.get("definition_id", "")),
		"inputSetId": str(descriptor.get("input_set_id", "")),
		"generatedSessionId": str(descriptor.get("session_id", "")),
		"scenePath": str(descriptor.get("scene_path", "")),
	})

func enterLocation(body: Node2D, locationName: String, pregenerated: bool, isTown: bool, secretId := "", arrival := {}):
	if body.name != "PlayerOverworldActor":
		return
	# Trail eligibility first: Off-Trail secrets cannot be entered
	# or claimed. The player stays on the Overworld; leaving and re-entering
	# the Location area retries after a Trail starts.
	if !Locations.canAccessLocation(isTown):
		push_warning("Overworld: '%s' is a non-town Location and requires an active Trail." % locationName)
		return
	if secretId != "":
		_enterSecretCache(locationName, secretId)
		return
	# An entry that authors `encounter` is a cutscene hand-off, not an enterable
	# Location: the beat plays on the anchor and its `nextEncounter` launches the
	# Shootout, which completes the objective and returns to this tile.
	if arrival.has("encounter"):
		_enterEncounterLocation(arrival)
		return
	# A Town may author a one-shot arrival beat; every approach then plays it
	# before the town loads, instead of depending on one approach tile.
	if _tryArrivalBeat(arrival):
		return
	# The expedition's loot is converted at the Trail boundary, before the Town
	# entry ends the Trail. Confirming applies it exactly once.
	if _shouldOfferTrailReturn(locationName, isTown):
		_openTrailReturn(locationName, pregenerated, isTown, arrival.get("entryBeats", []))
		return
	# An entry beat replaces the initial Location load: the cutscene plays first
	# and its nextLocation lands the party in the Location.
	if _tryEntryBeats(arrival):
		return
	_enterDestination(locationName, pregenerated, isTown)


## Plays the first authored entry beat from a chunk Location entry, before the
## Location loads. Returns true when a beat took over the entry.
func _tryEntryBeats(entry: Dictionary) -> bool:
	return bool(Cutscene.playEntryBeat(entry.get("entryBeats", [])).get("played", false))


## Plays the authored Town arrival cutscene once, when its gate passes. The
## cutscene's own hand-off then loads the Town.
func _tryArrivalBeat(arrival: Dictionary) -> bool:
	var cutsceneName := str(arrival.get("arrivalCutscene", "")).strip_edges()
	if cutsceneName.is_empty():
		return false
	if !Cutscene.canPlayCutscene(cutsceneName):
		return false
	if !Cutscene.canTrigger({
		"requiresQuestCompleted": str(arrival.get("arrivalRequiresQuestCompleted", "")),
	}):
		return false
	Cutscene.cutsceneArc = str(arrival.get("arrivalArc", "Pistoleros Regroup"))
	Cutscene.cutsceneName = cutsceneName
	HelperFunctions.changeSceneWhenReady("cutscene")
	return true


func _enterDestination(locationName: String, pregenerated: bool, isTown: bool) -> void:
	if isTown:
		Locations.enterTown(locationName)
	else:
		Locations.enterNonTownLocation(locationName)
	if pregenerated:
		HelperFunctions.changeScene("pregenerated_location", { "location": locationName })
	else:
		HelperFunctions.changeScene("wfc_location", { "location": locationName })


## Cutscene hand-off entry:
## `{ "encounter": { questId, objectiveId, encounterPath, zoneId }, "entryBeats": [...] }`.
## The objective identity gates the entry, so an unstarted branch or a completed
## one never starts a fight. Once the beat is played the anchor arms the authored
## encounter directly, which is how the branch is retried after a loss.
## @param entry Dictionary the authored chunk `locations` entry
func _enterEncounterLocation(entry: Dictionary) -> void:
	var encounterValue = entry.get("encounter", {})
	if !(encounterValue is Dictionary):
		return
	var encounter: Dictionary = encounterValue
	var questId := str(encounter.get("questId", ""))
	var objectiveId := str(encounter.get("objectiveId", ""))
	if !Quests.isObjectiveAvailable(questId, objectiveId):
		return
	if _tryEntryBeats(entry):
		return
	var sceneManager := HelperFunctions.sceneManagerNode()
	if sceneManager == null or !sceneManager.has_method("launchShootout"):
		push_warning("Overworld: SceneManager is unavailable.")
		return
	var options: Dictionary = EncounterRequest.questOptions(
		questId,
		objectiveId,
		str(encounter.get("encounterPath", "")),
		str(encounter.get("zoneId", "")),
		str(encounter.get("band", "early"))
	)
	if !bool(sceneManager.call("launchShootout", options)):
		push_warning("Overworld: '%s:%s' encounter was rejected." % [questId, objectiveId])


## A Trail Return is offered at the expedition's own return Town while its loot
## is pending, or at any Town while carried Party resources await conversion.
## The check runs before the Town load, so resource conversion precedes vendors.
func _shouldOfferTrailReturn(locationName: String, isTown: bool) -> bool:
	if !isTown or _trailReturnScreen != null:
		return false
	if !Locations.isOnTrail():
		return false
	if TrailExpedition.hasPendingLoot() and TrailExpedition.getReturnTownId() == locationName:
		return true
	return TrailExpedition.hasPartyResources()


## @param entryBeats authored entry beats passed through to the confirmed Town load
func _openTrailReturn(locationName: String, pregenerated: bool, isTown: bool, entryBeats: Array = []) -> void:
	_trailReturnScreen = trailReturnScene.instantiate()
	_trailReturnScreen.townId = locationName
	add_child(_trailReturnScreen)
	get_tree().paused = true
	_trailReturnScreen.resolved.connect(_on_trail_return_resolved.bind(locationName, pregenerated, isTown, entryBeats), CONNECT_ONE_SHOT)


func _on_trail_return_resolved(success: bool, locationName: String, pregenerated: bool, isTown: bool, entryBeats: Array = []) -> void:
	_trailReturnScreen = null
	get_tree().paused = false
	if !success:
		return
	if bool(Cutscene.playEntryBeat(entryBeats).get("played", false)):
		return
	_enterDestination(locationName, pregenerated, isTown)


## A revealed secret cache is claimed in place: the Discovery
## service validates the one-shot claim and grants its authored reward through
## the Party inventory; the player stays on the Overworld. An unrevealed cache
## is hidden — walking onto it does nothing until its map reveals it.
func _enterSecretCache(locationName: String, secretId: String) -> void:
	var discovery = get_node_or_null("/root/Discovery")
	if discovery == null or !discovery.has_method("claimSecretTarget"):
		push_warning("Overworld: Discovery is unavailable; the '%s' cache cannot be claimed." % locationName)
		return
	if !discovery.has_method("isRevealed") or !discovery.isRevealed(secretId):
		return
	var claim: Dictionary = discovery.claimSecretTarget(secretId)
	if bool(claim.get("success", false)):
		print("Overworld: the '%s' cache is looted (%s)." % [locationName, str(claim.get("reward", ""))])
	else:
		push_warning("Overworld: the '%s' cache refuses: %s" % [locationName, str(claim.get("reason", ""))])


func createLocation(locationName: String, chunkPosition: Vector2i, tiles: Array, pregenerated: bool, isTown := false, secretId := "", arrival := {}):
	var area = Area2D.new()
	area.name = locationName
	$Locations.add_child(area)
	
	for tile in tiles:
		area.add_child(createCollisionWithPosition(tile, chunkPosition))
	
	area.body_entered.connect(enterLocation.bind(locationName, pregenerated, isTown, secretId, arrival))


## Authored Overworld cutscene trigger (Bank Robbery arrival beat). The chunk
## script supplies the anchor tile, the cutscene and its gate; the trigger itself
## is the same node type Towns use, so the gate contract is identical.
func createTrigger(triggerName: String, chunkPosition: Vector2i, entry: Dictionary) -> void:
	var tiles = entry.get("tiles", PackedVector2Array())
	if tiles.is_empty():
		push_warning("Overworld: trigger '%s' has no anchor tile." % triggerName)
		return
	var trigger = cutsceneTriggerScene.instantiate()
	trigger.name = triggerName
	trigger.position = _getCoordinates().chunkTileToWorld(chunkPosition, Vector2i(tiles[0]))
	trigger.cutsceneName = str(entry.get("cutscene", ""))
	trigger.cutsceneArc = str(entry.get("arc", "Bank Robbery"))
	trigger.requiresQuestCompleted = str(entry.get("requiresQuestCompleted", ""))
	trigger.requiresQuest = str(entry.get("requiresQuest", ""))
	trigger.requiresCutscene = str(entry.get("requiresCutscene", ""))
	trigger.requiresObjectiveCompleted = str(entry.get("requiresObjectiveCompleted", ""))
	trigger.onlyOnTrail = bool(entry.get("onlyOnTrail", false))
	$Triggers.add_child(trigger)

func isOverworldObjectLoaded(objectName, objectType):
	for object in get_node("{objectType}".format({ "objectType": objectType })).get_children():
		if object.name.find(objectName) != -1:
			return true
	return false

func removeFarawayObjects():
	for location in $Locations.get_children():
		if location.is_in_group("expedition_locations"):
			continue
		var locationArea = location.get_child(0)
		if !OverworldChunkStreamCache.isKept(local_to_map(locationArea.position), currentChunk, currentlyLoadedChunks):
			location.queue_free()
	_despawnVisualPartiesOutsideLoaded()

########################
### Helper functions ###
########################

# The collision diamond for one location tile: centred on the tile's shared
# world anchor (chunkTileToWorld) with the tile's own half-extents, so the area
# covers exactly the tile it was authored for.
func createCollisionWithPosition(collisionPosition: Vector2i, chunkPosition: Vector2i):
	var coordinates = _getCoordinates()
	var tileCenter = coordinates.chunkTileToWorld(chunkPosition, collisionPosition)
	var u = coordinates.cellToWorld(coordinates.chunkTileToCell(chunkPosition, collisionPosition) + Vector2i.RIGHT) - tileCenter
	var v = coordinates.cellToWorld(coordinates.chunkTileToCell(chunkPosition, collisionPosition) + Vector2i.DOWN) - tileCenter
	var areaShape = CollisionShape2D.new()
	var areaShapeCollision = ConvexPolygonShape2D.new()
	areaShapeCollision.set_point_cloud(PackedVector2Array([
		-u * 0.5 - v * 0.5,
		u * 0.5 - v * 0.5,
		u * 0.5 + v * 0.5,
		-u * 0.5 + v * 0.5
	]))
	areaShape.name = str(chunkPosition) + str(collisionPosition)
	areaShape.position = tileCenter
	areaShape.shape = areaShapeCollision
	areaShape.z_index = 1
	return areaShape

#############################
### Visual party functions ###
#############################

func _initializeVisualSpawner() -> void:
	if _visualSpawnDirector != null:
		return
	_visualSpawnDirector = SpawnDirectorScript.new(SpawnDataScript.new().data, OverworldZoneCatalog.new())
	for error in _visualSpawnDirector.errors:
		push_warning("Overworld visual spawns: %s" % str(error))
	_spawnClock = 0.0
	_visualPartiesById.clear()
	var timer = get_node_or_null("Timers/VisualSpawnTimer")
	if timer != null:
		timer.wait_time = maxf(0.05, _visualSpawnDirector.tickSeconds())
		timer.stop()
		timer.start()


func _disposeVisualSpawner() -> void:
	var timer = get_node_or_null("Timers/VisualSpawnTimer")
	if timer != null:
		timer.stop()
	for partyId in _visualPartiesById.keys():
		_despawnVisualParty(partyId)
	_visualPartiesById.clear()
	_visualSpawnDirector = null


func _on_visual_spawn_timer_timeout() -> void:
	_planVisualSpawnTick()
	var timer = get_node_or_null("Timers/VisualSpawnTimer")
	if timer != null:
		timer.start()


func _planVisualSpawnTick() -> void:
	if _visualSpawnDirector == null or currentChunk == null:
		return
	var presentChunks := _presentSpawnChunks()
	if presentChunks.is_empty():
		return
	var plans: Array = _visualSpawnDirector.planTick(
		presentChunks,
		_visualPartyRecords(),
		_spawnClock,
		_buildSpawnPlacementContext(presentChunks)
	)
	for plan in plans:
		_applyVisualPartyPlan(plan)


func _cacheChunkSpawnTiles(chunkLocation: Vector2i, cellData: PackedInt32Array, locations: Dictionary) -> void:
	var coordinates := _getCoordinates()
	var tiles := {}
	var index := 0
	while index + 5 < cellData.size():
		var cell := Vector2i(cellData[index], cellData[index + 1])
		var local: Dictionary = coordinates.cellToChunkTile(cell)
		if local.chunk == chunkLocation:
			tiles[local.tile] = true
		index += 6
	_presentLocalTilesByChunk[chunkLocation] = tiles
	var reserved := {}
	for locationName in locations:
		var entry = locations[locationName]
		if !(entry is Dictionary):
			continue
		for tileValue in entry.get("tiles", PackedVector2Array()):
			reserved[Vector2i(tileValue)] = true
	_reservedLocalTilesByChunk[chunkLocation] = reserved


func _presentSpawnChunks() -> Array:
	var chunks := []
	var seen := {}
	for value in [currentChunk] + currentlyLoadedChunks:
		if !(value is Vector2i) or seen.has(value):
			continue
		if !streamCache.presentChunkCells.has(value):
			continue
		if (_presentLocalTilesByChunk.get(value, {}) as Dictionary).is_empty():
			continue
		seen[value] = true
		chunks.append(value)
	chunks.sort_custom(func(a, b): return a.x < b.x or (a.x == b.x and a.y < b.y))
	return chunks


func _buildSpawnPlacementContext(presentChunks: Array) -> Dictionary:
	var chunkTiles := {}
	var reservedTiles := {}
	for chunk in presentChunks:
		chunkTiles[chunk] = _presentLocalTilesByChunk.get(chunk, {})
		reservedTiles[chunk] = _reservedLocalTilesByChunk.get(chunk, {})
	return {
		"chunk_size": HelperVariables.overworldChunkSize,
		"chunk_tiles": chunkTiles,
		"reserved_tiles": reservedTiles,
		"visible_rect": _visibleWorldRect(),
		"player_position": _playerWorldPosition(),
		"coordinates": _getCoordinates(),
	}


func _visibleWorldRect() -> Rect2:
	var viewport := get_viewport()
	if viewport == null:
		return Rect2()
	var screenRect := viewport.get_visible_rect()
	var inverse := viewport.get_canvas_transform().affine_inverse()
	var topLeft: Vector2 = inverse * screenRect.position
	var bottomRight: Vector2 = inverse * (screenRect.position + screenRect.size)
	return Rect2(topLeft, bottomRight - topLeft).abs()


func _playerWorldPosition() -> Vector2:
	var player = get_node_or_null("Actors/PlayerOverworldActor")
	return player.global_position if player is Node2D else Vector2.ZERO


func _visualPartyRecords() -> Array:
	var records := []
	for recordValue in _visualPartiesById.values():
		if !(recordValue is Dictionary):
			continue
		var record: Dictionary = recordValue
		records.append({
			"definitionId": str(record.get("definitionId", "")),
			"zone": str(record.get("zone", "")),
			"chunk": record.get("chunk", Vector2i.ZERO),
			"actorCount": int(record.get("actorCount", 1)),
			"expiresAt": float(record.get("expiresAt", INF)),
			"despawnWhenHidden": bool(record.get("despawnWhenHidden", false)),
		})
	return records


func _applyVisualPartyPlan(plan: Dictionary) -> bool:
	if !(plan is Dictionary) or plan.is_empty():
		return false
	var chunk = plan.get("chunk", null)
	if !(chunk is Vector2i) or !OverworldChunkStreamCache.isKept(chunk, currentChunk, currentlyLoadedChunks):
		return false
	var spawnRoot = get_node_or_null("Actors/VisualSpawns")
	if spawnRoot == null:
		return false
	var partyId := int(plan.get("partyId", 0))
	if partyId <= 0 or _visualPartiesById.has(partyId):
		return false
	var members: Array = plan.get("members", [])
	if members.is_empty():
		return false
	var partyRoot := Node2D.new()
	partyRoot.name = "VisualParty%d" % partyId
	partyRoot.position = plan.get("anchor", Vector2.ZERO)
	partyRoot.y_sort_enabled = true
	for memberValue in members:
		if !(memberValue is Dictionary):
			partyRoot.free()
			return false
		var member: Dictionary = memberValue
		var actor = VISUAL_ACTOR_SCENE.instantiate()
		var actorName := str(member.get("name", ""))
		var actorType := str(member.get("type", ""))
		if !actor.initOverworldActor(actorName, actorType, member.get("offset", Vector2.ZERO)):
			actor.free()
			partyRoot.free()
			push_warning("Overworld: visual party '%s' rolled back; no animations for member '%s'." % [str(plan.get("definitionId", "")), actorName])
			return false
		actor.name = "%s%d" % [actorName.replace(" ", ""), Overworld.overworldActorIdCount]
		Overworld.overworldActorIdCount += 1
		partyRoot.add_child(actor)
	spawnRoot.add_child(partyRoot)
	_visualPartiesById[partyId] = {
		"definitionId": str(plan.get("definitionId", "")),
		"zone": str(plan.get("zone", "")),
		"chunk": chunk,
		"actorCount": members.size(),
		"expiresAt": float(plan.get("expiresAt", INF)),
		"despawnWhenHidden": false,
		"node": partyRoot,
	}
	return true


func _updateVisualParties(nowSeconds: float) -> void:
	for partyId in _visualPartiesById.keys():
		var record = _visualPartiesById.get(partyId, null)
		if !(record is Dictionary) or !is_instance_valid(record.get("node", null)):
			_visualPartiesById.erase(partyId)
			continue
		if !bool(record.get("despawnWhenHidden", false)) and float(record.get("expiresAt", INF)) <= nowSeconds:
			record["despawnWhenHidden"] = true
		if bool(record.get("despawnWhenHidden", false)) and !_visualPartyVisible(record.node):
			_despawnVisualParty(partyId)


func _visualPartyVisible(partyRoot: Node2D) -> bool:
	var viewport := get_viewport()
	if viewport == null:
		return false
	var margin := float(_visualSpawnDirector.offscreenMarginPixels()) if _visualSpawnDirector != null else 0.0
	var visibleRect := viewport.get_visible_rect().grow(margin)
	for child in partyRoot.get_children():
		if child is CanvasItem and visibleRect.has_point((child as CanvasItem).get_global_transform_with_canvas().origin):
			return true
	return false


func _despawnVisualParty(partyId) -> void:
	var record = _visualPartiesById.get(partyId, null)
	_visualPartiesById.erase(partyId)
	if !(record is Dictionary):
		return
	var node = record.get("node", null)
	if is_instance_valid(node):
		var parent = node.get_parent()
		if parent != null:
			parent.remove_child(node)
		node.queue_free()


func _despawnVisualPartiesOutsideLoaded() -> void:
	for partyId in _visualPartiesById.keys():
		var record = _visualPartiesById.get(partyId, null)
		if !(record is Dictionary) or !is_instance_valid(record.get("node", null)):
			_visualPartiesById.erase(partyId)
			continue
		var chunk = record.get("chunk", null)
		if !(chunk is Vector2i) or !OverworldChunkStreamCache.isKept(chunk, currentChunk, currentlyLoadedChunks):
			_despawnVisualParty(partyId)
