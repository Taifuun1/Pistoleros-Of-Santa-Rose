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

const EXIT_SCENE := preload("res://Location/Entities/Interactable/GeneratedLocationExit.tscn")
const INTERACTABLE_SCENE := preload("res://Location/Entities/Interactable/Interactable.tscn")
const HERB_INTERACTABLE_SCENE := preload("res://Location/Entities/Interactable/HerbInteractable.tscn")
const HERB_PICKING_SCENE := preload("res://Minigames/Herb Picking/HerbPicking.tscn")
const HERB_DATA := preload("res://Data/Herbs/HerbData.gd")
const BORDERS := ["left", "right", "top", "bottom"]
const ARRIVAL_INWARD_TILES := 2
const ARRIVAL_SEARCH_RADIUS := 6

enum TransitionState { ACTIVE, WAITING_FOR_GENERATION, COMMITTING }

const OUTDOOR_OBJECT_SCENE := preload("res://Location/Outdoor Object/OutdoorObject.tscn")
const TREE_SPRITE_OFFSET := Vector2(0, -36)

var emptyChunks = []
var currentlyGeneratingChunks = []
var idleGenerators = ["Gen1", "Gen2", "Gen3"]
var chunkPriority = null

var generatedChunks = {}

var session = null
## Authored generation definition id and shared WFC input set.
var definitionId := ""
var inputSetId := ""
var chunkSize := Vector2i(24, 48)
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
## The open Clean Cut overlay, or null. Only one harvest may be in flight.
var _harvestOverlay: Node = null
## The tile the last arrival/initial placement used, for tests and diagnostics.
var lastArrivalTile := Vector2i.ZERO


func _ready():
	set_process(false)
	call_deferred("_startInitialization")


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


## Called by the generator nodes through call_thread_safe when a chunk record is
## complete on the main thread.
func chunkFinished(generatedChunk: Vector2i, data: Dictionary, idleGenerator: String) -> void:
	idleGenerators.append(idleGenerator)
	generatedChunks[generatedChunk] = data
	if session != null and session.has_method("setChunkRecord"):
		session.setChunkRecord(generatedChunk, data)
	if _state == TransitionState.WAITING_FOR_GENERATION:
		set_process(true)
	generateNewChunk()


## Overridden by the WFC map, which owns the idle generator pool.
func generateNewChunk() -> void:
	pass


func setChunkPriority(chunk: Vector2i) -> void:
	chunkPriority = chunk


func isResumeReady() -> bool:
	return _resumeReady


func getTransitionState() -> int:
	return _state


func getPlayer() -> Node2D:
	return get_node_or_null("Entities/Actors/PlayerActor")


func getCurrentSession():
	return session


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
		player.position = _map().map_to_local(_initialSpawnTile())
	_commitCurrentChunk()
	_markExpeditionVisited()
	await get_tree().physics_frame
	_setSensorsEnabled(true)
	await get_tree().physics_frame
	_resumeReady = true
	_state = TransitionState.ACTIVE
	resumeReady.emit()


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
func _commitCurrentChunk() -> void:
	movedDirection = _requestedDirection if _requestedDirection != "" else movedDirection
	if session == null:
		return
	session.currentChunk = currentChunk
	session.discover(currentChunk)
	# Static sessions additionally update the owner's bookkeeping; expedition
	# sessions are owned exclusively by TrailExpedition.
	var generated = get_node_or_null("/root/GeneratedLocations")
	if generated != null and generated.has_method("getStaticSession") and generated.getStaticSession(session.locationId) == session:
		generated.setCurrentChunk(session.locationId, currentChunk)


func _displayCurrentChunk() -> void:
	resetChunk()
	var record: Dictionary = generatedChunks.get(currentChunk, {})
	_renderTerrain(record)
	_renderVegetation(record)
	_renderInteractables(record)
	_addExits(record)
	_addLocationExit(record)
	_applyCameraLimits()


func _renderTerrain(record: Dictionary) -> void:
	if record.is_empty():
		return
	var tileTypes := transformWFCTilesToMapTiles(record.get("tiles", {}))
	var tilesetIndex: int = int(generationVariables.get("tileset", 0))
	_map().setTerrainTiles(tileTypes.ground, tilesetIndex, 0)
	_map().setTerrainTiles(tileTypes.water, tilesetIndex, 1)
	_map().setTerrainTiles(tileTypes.trees, tilesetIndex, 2)
	_map().setTerrainTiles(tileTypes.walls, tilesetIndex, 3)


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
	if _state == TransitionState.WAITING_FOR_GENERATION and generatedChunks.has(_requestedChunk):
		_commitArrival()



## Vegetation is rendered from the chunk record; nothing is drawn randomly here.
func _renderVegetation(record: Dictionary) -> void:
	var vegetation: Array = record.get("vegetation", [])
	if vegetation.is_empty():
		return
	var vegetationRules: Dictionary = generationVariables.get("vegetation", {})
	var treeRules: Dictionary = vegetationRules.get("trees", {})
	var spriteType := str(treeRules.get("type", "Outdoor Objects"))
	var revealController = get_node_or_null("Entities/PlayerRevealController")
	for entryValue in vegetation:
		var entry: Dictionary = entryValue
		var spriteName := str(entry.get("sprite", ""))
		if spriteName.is_empty():
			continue
		var tile: Vector2i = entry.get("tile", Vector2i.ZERO)
		var tree = OUTDOOR_OBJECT_SCENE.instantiate()
		tree.texture = load("res://Assets/%s/%s.png" % [spriteType, spriteName])
		tree.spriteOffset = TREE_SPRITE_OFFSET
		tree.collisionOffset = Vector2.ZERO
		tree.get_node("CollisionShape2D").shape = _treeCollisionShape()
		tree.hitboxEnabled = bool(entry.get("blocking", true))
		tree.collision_layer = 2
		tree.collision_mask = 7
		$Entities/OutdoorObjects.add_child(tree)
		tree.position = _map().map_to_local(tile)
		tree.name = "%s_%d_%d" % [currentChunk, tile.x, tile.y]
		tree.add_to_group("revealable")
		if revealController != null and revealController.has_method("_apply_material_to_node"):
			revealController._apply_material_to_node(tree)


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
	var herbId := str(generationVariables.get("herbId", "golden_alexander"))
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
			newInteractable.herbId = herbId
			newInteractable.locationMap = self
		else:
			newInteractable.used.connect(_onInteractableUsed)
		newInteractable.add_to_group("revealable")
		if revealController != null and revealController.has_method("_apply_material_to_node"):
			revealController._apply_material_to_node(newInteractable)
		$Entities/Interactables.add_child(newInteractable)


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
	if interactable == null or !is_instance_valid(interactable) or _harvestOverlay != null:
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
	return _harvestOverlay != null and is_instance_valid(_harvestOverlay)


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
	if !_resumeReady or _state != TransitionState.ACTIVE:
		return false
	if session == null or !session.hasChunk(currentChunk + HelperVariables.cardinalDirections[direction]):
		return false
	var player := getPlayer()
	if player == null or player.paused:
		return false
	var openBorder = generatedChunks.get(currentChunk, {}).get("openBorders", {}).get(direction, null)
	if openBorder == null:
		return false
	_requestedDirection = direction
	_requestedChunk = currentChunk + HelperVariables.cardinalDirections[direction]
	_state = TransitionState.WAITING_FOR_GENERATION if !generatedChunks.has(_requestedChunk) else TransitionState.COMMITTING
	player.paused = true
	_setSensorsEnabled(false)
	if _state == TransitionState.WAITING_FOR_GENERATION:
		chunkPriority = _requestedChunk
		set_process(true)
		generateNewChunk()
	else:
		call_deferred("_commitArrival")
	return true


## Commits the requested crossing. The lock is released only after the player is
## placed inside the playable area and the sensors have settled on a physics
## frame; a timeout is never the mechanism that makes placement correct.
func _commitArrival() -> void:
	if _state != TransitionState.COMMITTING and _state != TransitionState.WAITING_FOR_GENERATION:
		return
	_state = TransitionState.COMMITTING
	set_process(false)
	if !generatedChunks.has(_requestedChunk):
		# The destination vanished between the request and the commit; stay put.
		_state = TransitionState.WAITING_FOR_GENERATION
		set_process(true)
		return
	currentChunk = _requestedChunk
	await showArrivalChunk(_requestedDirection)
	await get_tree().physics_frame
	_setSensorsEnabled(true)
	await get_tree().physics_frame
	var player := getPlayer()
	if player != null:
		player.paused = false
	_requestedDirection = ""
	_requestedChunk = Vector2i.ZERO
	_state = TransitionState.ACTIVE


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
	match border:
		"left":
			return Vector2i(1, 0)
		"right":
			return Vector2i(-1, 0)
		"top":
			return Vector2i(0, 1)
		"bottom":
			return Vector2i(0, -1)
	return Vector2i.ZERO


func _borderMidpoint(border: String) -> Vector2i:
	match border:
		"left":
			return Vector2i(0, chunkSize.y / 2)
		"right":
			return Vector2i(chunkSize.x - 1, chunkSize.y / 2)
		"top":
			return Vector2i(chunkSize.x / 2, 1)
		"bottom":
			return Vector2i(chunkSize.x / 2, chunkSize.y - 2)
	return Vector2i.ZERO


func _oppositeBorder(border: String) -> String:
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


## Camera limits use the playable tile footprint at the current zoom, expanded by
## the half-tile footprint, and reset smoothing so a previous chunk's bounds can
## never drag the camera.
func _applyCameraLimits() -> void:
	var map := _map()
	var camera: Camera2D = null
	var player := getPlayer()
	if player != null:
		camera = player.get_node_or_null("Camera2D")
	if map == null or map.tile_set == null or camera == null:
		return
	var halfTile := Vector2(map.tile_set.tile_size) * 0.5
	var minimum := Vector2(INF, INF)
	var maximum := Vector2(-INF, -INF)
	for cell in [
		Vector2i(0, 0),
		Vector2i(chunkSize.x - 1, 0),
		Vector2i(0, chunkSize.y - 1),
		Vector2i(chunkSize.x - 1, chunkSize.y - 1),
	]:
		var point := Vector2(map.map_to_local(cell))
		minimum = Vector2(minf(minimum.x, point.x - halfTile.x), minf(minimum.y, point.y - halfTile.y))
		maximum = Vector2(maxf(maximum.x, point.x + halfTile.x), maxf(maximum.y, point.y + halfTile.y))
	camera.limit_left = floori(minimum.x)
	camera.limit_top = floori(minimum.y)
	camera.limit_right = ceili(maximum.x)
	camera.limit_bottom = ceili(maximum.y)
	camera.reset_smoothing()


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

