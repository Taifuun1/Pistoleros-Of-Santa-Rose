extends Node

## End-to-end characterization of the production Clearwater Grove scene at the
## characterized 32x64 chunk size (Docs/System Design/Iterative/Generated Location
## Polish.md, Phase 0 and Phase E).
##
## Drives the real scene: WFC input extraction, the worker solve and
## post-processing, chunk display, exit sensors and one real border crossing.
## The run pins the session seed, compares the recorded facts with
## Tests/ClearwaterGroveSceneBaseline.json, and records non-asserted timings.
## Delete the fixture to record a new baseline after an intended generation
## change. The separate legacy scene test pins 24x48 session compatibility.

const INITIAL_CHUNK_TIMEOUT_SECONDS := 5.0
const BACKGROUND_GENERATION_TIMEOUT_SECONDS := 120.0
const MAX_FRAME_GAP_SECONDS := 0.1
const BASELINE_PATH := "res://Tests/ClearwaterGroveSceneBaseline.json"
const CHARACTERIZATION_SEED := 20261210
const CHARACTERIZED_CHUNK_SIZE := Vector2i(32, 64)
## Out-of-grid tiles are generated for terrain connection; this is the padding
## band the characterization bounds and records.
const TILE_PADDING := Vector2i(2, 4)
const TILE_IDS := [0, 1, 2, 3]
const BORDERS := ["left", "right", "top", "bottom"]
const ENTRY_CHUNK := Vector2i(0, 0)
const ENTRY_BORDER := "top"
const MAX_REPORTED_GEOMETRY_FAILURES := 10

const GenerationCharacterization = preload("res://Location/Location Generation/Test/GenerationCharacterization.gd")
const Reachability = preload("res://Location/Location Generation/Chunk Generation/ChunkReachability.gd")

var _map: Node
var _startedAtUsec := 0
var _lastProcessAtUsec := 0
var _initialChunkAtUsec := 0
var _entryNeighborhoodAtUsec := 0
var _initialUsedCells := 0
var _maxFrameGap := 0.0
var _allLayoutRequested := false
var _failures := 0
var _reportedGeometryFailures := 0


func _ready() -> void:
	_startedAtUsec = Time.get_ticks_usec()
	_lastProcessAtUsec = _startedAtUsec
	Locations.currentLocation = "Clearwater Grove"
	# The session seed is the only source of generation randomness, so pinning it
	# makes the whole characterization reproducible without touching the global RNG.
	GeneratedLocations.releaseAllStaticSessions()
	var session = GeneratedLocations.ensureStaticSession(
		"Clearwater Grove", "ClearwaterGrove", "Clearwater Grove", CHARACTERIZED_CHUNK_SIZE, ENTRY_CHUNK)
	if session == null:
		_fail("the static generated session could not be created")
		return
	session.sessionSeed = CHARACTERIZATION_SEED
	_map = load("res://Location/Location Generation/Clearwater Grove/ClearwaterGrove.tscn").instantiate()
	add_child(_map)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	# Use monotonic wall time rather than accumulated frame deltas. Godot clamps
	# delta after a long blocked frame, so frame-summed timing can hide the
	# startup freeze this test covers.
	var elapsed := (now - _startedAtUsec) / 1_000_000.0
	if _initialChunkAtUsec == 0 and elapsed >= INITIAL_CHUNK_TIMEOUT_SECONDS:
		_fail("timed out; generated=%d, pending=%d, idle=%s, models=%s" % [
			_map.generatedChunks.size(),
			_map.pendingGenerationCount(),
			str(_map.idleGenerators),
			str(WaveFunctionCollapse.models.keys())
		])
		return

	if _initialChunkAtUsec == 0 and _map.generatedChunks.has(Vector2i.ZERO):
		# Give LocationMapBase._process one more frame to display the initial chunk.
		set_process(false)
		await get_tree().process_frame
		var used_cells: int = _map.get_node("Map").get_used_cells(0).size()
		if used_cells <= 0:
			_fail("initial chunk generated but was not displayed")
			return
		_initialUsedCells = used_cells
		_initialChunkAtUsec = Time.get_ticks_usec()
		_lastProcessAtUsec = _initialChunkAtUsec
		set_process(true)
		return

	if _initialChunkAtUsec == 0:
		_lastProcessAtUsec = now
		return

	if _entryNeighborhoodAtUsec == 0 and _entryNeighborhoodGenerated() and _map.isGenerationIdle():
		_entryNeighborhoodAtUsec = now
		_checkNeighborhoodDemand()
		_requestWholeLayout()
		_allLayoutRequested = true

	var frameGap := (now - _lastProcessAtUsec) / 1_000_000.0
	_maxFrameGap = maxf(_maxFrameGap, frameGap)
	_lastProcessAtUsec = now
	if _maxFrameGap > MAX_FRAME_GAP_SECONDS:
		_fail("post-load frame gap %.3f s exceeded %.3f s while background chunks generated" % [
			_maxFrameGap, MAX_FRAME_GAP_SECONDS
		])
		return
	var backgroundElapsed := (now - _initialChunkAtUsec) / 1_000_000.0
	if backgroundElapsed >= BACKGROUND_GENERATION_TIMEOUT_SECONDS:
		_fail("background generation timed out; generated=%d, pending=%d, idle=%s" % [
			_map.generatedChunks.size(),
			_map.pendingGenerationCount(),
			str(_map.idleGenerators)
		])
		return
	if !_allLayoutRequested:
		return
	var layoutTiles: Array = _map.get_node("ChunkGenerators/LocationMapLayoutGeneration").tiles
	if _map.generatedChunks.size() < layoutTiles.size() or !_map.isGenerationIdle():
		return
	set_process(false)
	_finish(backgroundElapsed)


func _finish(backgroundElapsed: float) -> void:
	await _characterize(backgroundElapsed)
	if _failures > 0:
		print("CLEARWATER GROVE SCENE TEST: FAIL - %d check(s) failed" % _failures)
		get_tree().quit(1)
		return
	print("CLEARWATER GROVE SCENE TEST: PASS (%d chunks generated, %d displayed cells, initial %.2f s, neighborhood %.2f s, background %.2f s, max post-load frame gap %.3f s)" % [
		_map.generatedChunks.size(),
		_initialUsedCells,
		(_initialChunkAtUsec - _startedAtUsec) / 1_000_000.0,
		(_entryNeighborhoodAtUsec - _startedAtUsec) / 1_000_000.0,
		backgroundElapsed,
		_maxFrameGap
	])
	get_tree().quit(0)


func _check(condition: bool, message: String) -> bool:
	if !condition:
		_failures += 1
		printerr("FAIL: ", message)
	return condition


func _geometryFailure(message: String) -> void:
	_failures += 1
	_reportedGeometryFailures += 1
	if _reportedGeometryFailures <= MAX_REPORTED_GEOMETRY_FAILURES:
		printerr("FAIL: ", message)
	elif _reportedGeometryFailures == MAX_REPORTED_GEOMETRY_FAILURES + 1:
		printerr("FAIL: further chunk-geometry failures are not printed")


func _characterize(backgroundElapsed: float) -> void:
	var chunkSize: Vector2i = _map.session.chunkSize
	_check(chunkSize == CHARACTERIZED_CHUNK_SIZE, "the characterized chunk size is %s, now %s" % [
		str(CHARACTERIZED_CHUNK_SIZE), str(chunkSize)
	])
	_check(_map.session != null, "the map is bound to a session")
	var layoutTiles: Array = _map.get_node("ChunkGenerators/LocationMapLayoutGeneration").tiles
	_check(_map.generatedChunks.size() == layoutTiles.size(), "the whole logical layout generated (%d generated, %d laid out)" % [
		_map.generatedChunks.size(), layoutTiles.size()
	])
	_check(_map.isResumeReady(), "the entry chunk reports resume readiness")

	var chunkRecords := {}
	var treeTiles := 0
	var paddingTiles := 0
	for chunkPosition in _map.generatedChunks:
		var chunkRecord := _chunkRecord(chunkPosition, _map.generatedChunks[chunkPosition], chunkSize, layoutTiles)
		chunkRecords[str(chunkPosition)] = chunkRecord
		treeTiles += int(chunkRecord.get("forestTiles", 0))
		paddingTiles += int(chunkRecord.get("outsideTiles", 0))
	print("chunks: %d records characterized (%d forest tiles, %d out-of-grid tiles)" % [
		chunkRecords.size(), treeTiles, paddingTiles
	])

	var display = await _displayRecord()
	var transition := await _transitionRecord()
	var characterization := {
		"location": "Clearwater Grove",
		"chunkSize": "%dx%d" % [chunkSize.x, chunkSize.y],
		"sessionSeed": int(_map.session.sessionSeed),
		"sessionInstanceId": str(_map.session.instanceId),
		"layoutChunkCount": layoutTiles.size(),
		"chunks": chunkRecords,
		"display": display,
		"transition": transition,
	}
	var timings := {
		"initialChunkSeconds": snappedf((_initialChunkAtUsec - _startedAtUsec) / 1_000_000.0, 0.001),
		"entryNeighborhoodSeconds": snappedf((_entryNeighborhoodAtUsec - _startedAtUsec) / 1_000_000.0, 0.001),
		"backgroundGenerationSeconds": snappedf(backgroundElapsed, 0.001),
		"maxFrameGapSeconds": snappedf(_maxFrameGap, 0.001),
	}
	var buildTiming := _buildTimingStats()
	for key in buildTiming:
		timings[key] = buildTiming[key]
	print("worker build timings: %d samples, avg solve %.1f ms, post %.1f ms, total %.1f ms" % [
		int(buildTiming.buildSampleCount),
		float(buildTiming.averageSolveMs),
		float(buildTiming.averagePostProcessMs),
		float(buildTiming.averageBuildMs),
	])
	_compareBaseline(characterization, timings)


func _buildTimingStats() -> Dictionary:
	var solveTotal := 0.0
	var postTotal := 0.0
	var buildTotal := 0.0
	for sampleValue in _map.buildStats:
		var sample: Dictionary = sampleValue
		solveTotal += float(sample.get("solveMs", 0.0))
		postTotal += float(sample.get("postProcessMs", 0.0))
		buildTotal += float(sample.get("buildMs", 0.0))
	var count: int = _map.buildStats.size()
	return {
		"buildSampleCount": count,
		"averageSolveMs": snappedf(solveTotal / maxf(float(count), 1.0), 0.1),
		"averagePostProcessMs": snappedf(postTotal / maxf(float(count), 1.0), 0.1),
		"averageBuildMs": snappedf(buildTotal / maxf(float(count), 1.0), 0.1),
	}


## True once every existing immediate logical neighbor of the entry chunk has a
## generated record. Missing layout directions are ignored.
func _entryNeighborhoodGenerated() -> bool:
	if _map == null or _map.session == null:
		return false
	var neighbors: Dictionary = _map.session.openNeighbors(ENTRY_CHUNK)
	for neighborValue in neighbors.values():
		if neighborValue is Vector2i and !_map.generatedChunks.has(neighborValue):
			return false
	return true


## Assert that an idle scheduler generated only the entry chunk and its immediate
## logical neighbors before the characterization requests the full layout.
func _checkNeighborhoodDemand() -> void:
	var expected := { ENTRY_CHUNK: true }
	var neighbors: Dictionary = _map.session.openNeighbors(ENTRY_CHUNK)
	for neighborValue in neighbors.values():
		if neighborValue is Vector2i:
			expected[neighborValue] = true
	_check(_map.generatedChunks.size() == expected.size(), "idle generation covers only the entry neighborhood (%d of %d)" % [
		_map.generatedChunks.size(), expected.size(),
	])
	var layoutTiles: Array = _map.get_node("ChunkGenerators/LocationMapLayoutGeneration").tiles
	for chunkValue in layoutTiles:
		var chunk := Vector2i(chunkValue)
		if !expected.has(chunk):
			_check(!_map.generatedChunks.has(chunk), "distant chunk %s stays ungenerated at idle" % str(chunk))
			if _map.generatedChunks.has(chunk):
				break


func _requestWholeLayout() -> void:
	var layoutTiles: Array = _map.get_node("ChunkGenerators/LocationMapLayoutGeneration").tiles
	for chunkValue in layoutTiles:
		_map.requestChunk(Vector2i(chunkValue))


func _fail(message: String) -> void:
	print("CLEARWATER GROVE SCENE TEST: FAIL - ", message)
	get_tree().quit(1)


## @param record the production chunk record produced by the decomposition step.
func _chunkRecord(chunkPosition: Vector2i, record: Dictionary, chunkSize: Vector2i, layoutTiles: Array) -> Dictionary:
	var tiles: Dictionary = record.tiles
	var minimum := -TILE_PADDING
	var maximum: Vector2i = chunkSize - Vector2i.ONE + TILE_PADDING
	var counts := { "water": 0, "ground": 0, "forest": 0, "walls": 0 }
	var outsideTiles := 0
	for cell in tiles:
		var tile := int(tiles[cell])
		if !(tile in TILE_IDS):
			_geometryFailure("chunk %s has tile id %d at %s" % [str(chunkPosition), tile, str(cell)])
			continue
		var cellPosition: Vector2i = cell
		if _isOutside(cellPosition, chunkSize):
			outsideTiles += 1
			if (
				cellPosition.x < minimum.x or cellPosition.y < minimum.y or
				cellPosition.x > maximum.x or cellPosition.y > maximum.y
			):
				_geometryFailure("chunk %s generated %s outside the %s padding band" % [
					str(chunkPosition), str(cellPosition), str(TILE_PADDING)
				])
			continue
		match tile:
			0: counts.water += 1
			1: counts.ground += 1
			2: counts.forest += 1
			3: counts.walls += 1

	var complete := true
	for x in chunkSize.x:
		for y in chunkSize.y:
			if tiles.has(Vector2i(x, y)):
				continue
			complete = false
			_geometryFailure("chunk %s is missing cell %s" % [str(chunkPosition), str(Vector2i(x, y))])
			break
		if !complete:
			break

	var borders := {}
	for border in BORDERS:
		var openBorder = record.openBorders.get(border, null)
		var neighbor: Vector2i = chunkPosition + HelperVariables.cardinalDirections[border]
		var expected := layoutTiles.has(neighbor)
		if chunkPosition == ENTRY_CHUNK and border == ENTRY_BORDER:
			expected = true
		if expected and openBorder == null:
			_geometryFailure("chunk %s has no %s border although the layout has a neighbor there" % [
				str(chunkPosition), border
			])
		if !expected and openBorder != null:
			_geometryFailure("chunk %s has a %s border without a layout neighbor" % [str(chunkPosition), border])
		if openBorder == null:
			borders[border] = null
			continue
		borders[border] = {
			"firstOpenTile": str(openBorder.firstOpenTile),
			"lastOpenTile": str(openBorder.lastOpenTile),
			"halfwayTile": str(openBorder.halfwayTile),
			"tileCount": openBorder.tiles.size(),
		}
		_checkBorderTiles(chunkPosition, border, openBorder, chunkSize)

	var placements: Dictionary = record.get("interactables", {})
	var sourceIds := []
	for sourceValue in placements:
		sourceIds.append(str(sourceValue))
	sourceIds.sort()
	var vegetation: Array = record.get("vegetation", [])
	var vegetationDigest := []
	for entryValue in vegetation:
		var entry: Dictionary = entryValue
		var tile: Vector2i = entry.get("tile", Vector2i.ZERO)
		vegetationDigest.append("%s@%d,%d" % [str(entry.get("sprite", "")), tile.x, tile.y])
	vegetationDigest.sort()

	return {
		"tileDigest": GenerationCharacterization.digestTiles(tiles, minimum, maximum),
		"groundTiles": counts.ground,
		"forestTiles": counts.forest,
		"waterTiles": counts.water,
		"wallTiles": counts.walls,
		"outsideTiles": outsideTiles,
		"vegetationCount": vegetation.size(),
		"vegetationDigest": GenerationCharacterization.digest(vegetationDigest),
		"interactableCount": placements.size(),
		"interactableDigest": GenerationCharacterization.digest(sourceIds),
		"borders": borders,
	}


func _isOutside(cell: Vector2i, chunkSize: Vector2i) -> bool:
	return cell.x < 0 or cell.y < 0 or cell.x >= chunkSize.x or cell.y >= chunkSize.y


func _onBorderLine(cell: Vector2i, border: String, chunkSize: Vector2i) -> bool:
	match border:
		"left":
			return cell.x == 0
		"right":
			return cell.x == chunkSize.x - 1
		"top":
			return cell.y <= 1
		"bottom":
			return cell.y >= chunkSize.y - 2
	return false


func _checkBorderTiles(chunkPosition: Vector2i, border: String, openBorder: Dictionary, chunkSize: Vector2i) -> void:
	for tile in openBorder.tiles:
		var cell: Vector2i = tile
		if _isOutside(cell, chunkSize):
			_geometryFailure("chunk %s %s border tile %s is outside the grid" % [str(chunkPosition), border, str(cell)])
		elif !_onBorderLine(cell, border, chunkSize):
			_geometryFailure("chunk %s %s border tile %s is off the border line" % [str(chunkPosition), border, str(cell)])
	var halfway: Vector2i = openBorder.halfwayTile
	if _isOutside(halfway, chunkSize):
		_geometryFailure("chunk %s %s halfway tile %s is outside the grid" % [str(chunkPosition), border, str(halfway)])
	elif !_onBorderLine(halfway, border, chunkSize):
		_geometryFailure("chunk %s %s halfway tile %s is off the border line" % [str(chunkPosition), border, str(halfway)])


## The displayed entry chunk: exit sensors, initial placement, vegetation and
## interactable placement as the current renderer produces them.
func _displayRecord() -> Dictionary:
	var map: TileMap = _map.get_node("Map")
	var player: Node2D = _map.getPlayer()
	_check(_map.currentChunk == ENTRY_CHUNK, "the entry chunk is the displayed chunk")
	var openBorders: Dictionary = _map.generatedChunks[ENTRY_CHUNK].openBorders
	var openBorderCount := 0
	for border in openBorders:
		if openBorders[border] != null:
			openBorderCount += 1
	var exitSensors: int = _map.get_node("Entities/Exits").get_child_count()
	_check(exitSensors == openBorderCount, "the entry chunk installs one exit sensor per open border (%d of %d)" % [
		exitSensors, openBorderCount
	])
	_check(_entranceIndicatorsMatch(), "the entry chunk installs one looping indicator per playable opening tile")
	var indicatorBindings := _actualEntranceBindings()
	var tiles: Dictionary = _map.generatedChunks[ENTRY_CHUNK].tiles
	var playerCell := map.local_to_map(player.position)
	_check(_isInside(playerCell, CHARACTERIZED_CHUNK_SIZE), "the player spawns inside the playable grid")
	_check(int(tiles.get(playerCell, -1)) == 1, "the initial player tile is walkable")
	_check(!_isOnEntryBorderBand(playerCell), "the initial player does not spawn in a border band")

	var vegetation: Array = _map.generatedChunks[ENTRY_CHUNK].get("vegetation", [])
	var recordSprites := []
	var blockingRecords := 0
	for entryValue in vegetation:
		var entry: Dictionary = entryValue
		var tile: Vector2i = entry.get("tile", Vector2i.ZERO)
		if !_isInside(tile, CHARACTERIZED_CHUNK_SIZE):
			continue
		recordSprites.append(str(entry.get("sprite", "")))
		if bool(entry.get("blocking", false)):
			blockingRecords += 1
	recordSprites.sort()
	var activeBlockingColliders := 0
	var invalidBlockingColliders := 0
	var activeDecorativeColliders := 0
	var invalidPresentation := 0
	var revealKinds := ["tree", "large_bush", "mushroom", "rock"]
	var expectedOffsets := {
		"tree": Vector2(0, -36),
		"bush": Vector2(0, -8),
		"flower": Vector2.ZERO,
	}
	for object in _map.get_node("Entities/OutdoorObjects").get_children():
		var collision = object.get_node_or_null("CollisionShape2D")
		if object.hitboxEnabled:
			activeBlockingColliders += 1
			if collision == null or collision.disabled:
				invalidBlockingColliders += 1
		elif collision != null and !collision.disabled:
			activeDecorativeColliders += 1
		var kind := str(object.get_meta("vegetation_kind", ""))
		var sprite: Sprite2D = object.get_node_or_null("Sprite2D")
		if kind == "large_bush":
			if !_largeBushBaseAligned(sprite):
				invalidPresentation += 1
		elif expectedOffsets.has(kind):
			if sprite == null or sprite.offset != expectedOffsets[kind]:
				invalidPresentation += 1
		if object.is_in_group("revealable") != revealKinds.has(kind):
			invalidPresentation += 1
	_check(invalidBlockingColliders == 0, "every blocking vegetation record has an active collision shape")
	_check(activeDecorativeColliders == 0, "decorative vegetation has no active collision shape")
	_check(activeBlockingColliders == blockingRecords, "active vegetation colliders match blocking records (%d of %d)" % [
		activeBlockingColliders, blockingRecords,
	])
	_check(invalidPresentation == 0, "vegetation presentation offsets and reveal membership match their kinds")
	var treeSprites := _treeSpriteNames()
	_check(treeSprites.size() == recordSprites.size(), "the displayed in-grid vegetation matches the records (%d sprites, %d records)" % [
		treeSprites.size(), recordSprites.size()
	])
	_check(treeSprites == recordSprites, "the displayed sprites reproduce the recorded sprite identities")
	await _traverseEntryRoute(_map.generatedChunks[ENTRY_CHUNK], blockingRecords)
	var placements: Dictionary = _map.generatedChunks[ENTRY_CHUNK].get("interactables", {})
	var placedIds := _worldInteractableSourceIds()
	_check(placedIds.size() == placements.size(), "one world interactable per recorded source (%d of %d)" % [
		placedIds.size(), placements.size()
	])
	var interactablesOnGround := 0
	for sourceId in placedIds:
		var entry: Dictionary = placements.get(sourceId, {})
		var cell: Vector2i = entry.get("tile", Vector2i(-1, -1))
		if int(tiles.get(cell, -1)) == 1:
			interactablesOnGround += 1
		else:
			_geometryFailure("interactable %s at %s is not on a ground tile" % [sourceId, str(cell)])
	_check(interactablesOnGround == placedIds.size(), "every placed interactable stands on ground")
	_check(_hasLocationExit(), "the entry chunk offers an explicit Overworld exit")
	print("display: %d tree sprites, %d interactables, %d exit sensors" % [
		treeSprites.size(), placedIds.size(), exitSensors
	])
	var ids := placedIds.duplicate()
	ids.sort()
	return {
		"chunk": str(ENTRY_CHUNK),
		"playerCell": str(playerCell),
		"exitSensors": exitSensors,
		"hasOverworldExit": _hasLocationExit(),
		"entranceIndicatorCount": indicatorBindings.size(),
		"entranceIndicatorDigest": GenerationCharacterization.digest(indicatorBindings),
		"treeCount": treeSprites.size(),
		"treeSpriteDigest": GenerationCharacterization.digest(treeSprites),
		"interactableCount": ids.size(),
		"interactableDigest": GenerationCharacterization.digest(ids),
	}


## A large bush's visible alpha bottom, not its full texture height, must sit on
## the recorded tile origin.
func _largeBushBaseAligned(sprite: Sprite2D) -> bool:
	if sprite == null or sprite.texture == null:
		return false
	var image := sprite.texture.get_image()
	var bottom := -1
	for y in range(image.get_height() - 1, -1, -1):
		for x in range(image.get_width()):
			if image.get_pixel(x, y).a > 0.0:
				bottom = y
				break
		if bottom >= 0:
			break
	if bottom < 0:
		return false
	return is_equal_approx(sprite.offset.y - float(sprite.texture.get_height()) * 0.5 + float(bottom), 0.0)


## Sprite identity is recorded by generation and reproduced by the renderer; the
## digest verifies that recorded identity, not a display-time random choice.
func _treeSpriteNames() -> Array:
	var names := []
	for tree in _map.get_node("Entities/OutdoorObjects").get_children():
		var sprite: Sprite2D = tree.get_node_or_null("Sprite2D")
		var path := ""
		if sprite != null and sprite.texture != null:
			path = sprite.texture.resource_path
		names.append(path.get_file().get_basename())
	names.sort()
	return names


## Walks the real CharacterBody2D along the chunk's required corridor with every
## tree collider active. Sensors are disabled only while the body traverses the
## interior, then the player returns to the safe spawn before they resume.
func _traverseEntryRoute(record: Dictionary, blockingRecords: int) -> void:
	var spawn = record.get("entrySpawn", null)
	if !(spawn is Vector2i):
		var arrivals: Dictionary = record.get("arrivalTiles", {})
		var arrivalBorder := str(_map.entryBorder)
		if arrivals.get(arrivalBorder, null) is Vector2i:
			spawn = arrivals[arrivalBorder]
		elif !arrivals.is_empty():
			spawn = arrivals.values()[0]
	if !_check(spawn is Vector2i, "the entry chunk exposes a safe spawn (spawn=%s, keys=%s)" % [
		str(spawn), str(record.keys()),
	]):
		return
	var route := _safeTraversalRoute(record, Vector2i(spawn))
	if !_check(!route.is_empty(), "a clear generated route leads through the entry chunk"):
		return
	var tileMap: TileMap = _map.get_node("Map")
	var start: Vector2i = route.start
	var startPosition := Vector2(tileMap.map_to_local(start))
	var player = _map.getPlayer()
	_map._setSensorsEnabled(false)
	await get_tree().physics_frame
	player.position = startPosition
	player.paused = false
	await get_tree().physics_frame
	var reached := await _walkCells(tileMap, player, route.path)
	player.position = startPosition
	await get_tree().physics_frame
	_map._setSensorsEnabled(true)
	await get_tree().physics_frame
	_check(reached, "the real player traverses a generated 32x64 route")
	_check(_activeBlockingColliders() == blockingRecords, "the traversal keeps every blocking vegetation collider active (%d of %d)" % [
		_activeBlockingColliders(), blockingRecords,
	])


## Finds a route whose cells have body clearance from the original tree hulls.
## Tries a 5x5 footprint, then 3x3, then any ground component so the traversal
## still exercises the real body on dense seeds.
func _safeTraversalRoute(record: Dictionary, spawn: Vector2i) -> Dictionary:
	var tiles: Dictionary = record.get("tiles", {})
	var blocking := {}
	for entryValue in record.get("vegetation", []):
		var entry: Dictionary = entryValue
		if bool(entry.get("blocking", false)):
			blocking[entry.get("tile", Vector2i(-1, -1))] = true
	for radius in [2, 1, 0]:
		var safe := {}
		for tileValue in tiles:
			var cell := Vector2i(tileValue)
			if int(tiles[cell]) != 1 or blocking.has(cell):
				continue
			var clear := true
			for dx in range(-radius, radius + 1):
				for dy in range(-radius, radius + 1):
					var neighbor := cell + Vector2i(dx, dy)
					if int(tiles.get(neighbor, -1)) != 1 or blocking.has(neighbor):
						clear = false
						break
				if !clear:
					break
			if clear:
				safe[cell] = true
		if safe.is_empty():
			continue
		var ordered := safe.keys()
		ordered.sort_custom(func(a, b):
			return Vector2(a).distance_squared_to(Vector2(spawn)) < Vector2(b).distance_squared_to(Vector2(spawn))
		)
		for startValue in ordered:
			var start := Vector2i(startValue)
			var component := Reachability.reachableGround(safe, [start])
			if component.size() < 6:
				continue
			var target := start
			var targetDistance := -1.0
			for cellValue in component:
				var cell := Vector2i(cellValue)
				var distance := Vector2(cell).distance_squared_to(Vector2(start))
				if distance > targetDistance:
					targetDistance = distance
					target = cell
			var path := Reachability.groundPath(safe, start, target)
			if path.size() >= 6:
				return { "start": start, "target": target, "path": path }
	return {}


func _walkCells(tileMap: TileMap, player, path: Array) -> bool:
	for cellValue in path:
		var cell := Vector2i(cellValue)
		var targetPosition := Vector2(tileMap.map_to_local(cell))
		if player.position.distance_to(targetPosition) <= 2.0:
			continue
		var frames := 0
		while player.position.distance_to(targetPosition) > 2.0 and frames < 120:
			frames += 1
			var delta: Vector2 = targetPosition - player.position
			var pressed := []
			if delta.x > 1.0:
				pressed.append("MOVE_RIGHT")
			elif delta.x < -1.0:
				pressed.append("MOVE_LEFT")
			if delta.y > 1.0:
				pressed.append("MOVE_DOWN")
			elif delta.y < -1.0:
				pressed.append("MOVE_UP")
			for action in pressed:
				Input.action_press(action)
			await get_tree().physics_frame
			for action in pressed:
				Input.action_release(action)
		if player.position.distance_to(targetPosition) > 8.0:
			var colliders := []
			for index in player.get_slide_collision_count():
				var collision = player.get_slide_collision(index)
				var collider = collision.get_collider()
				colliders.append(collider.name if collider != null else "null")
			printerr("FAIL: route walk stopped at ", player.position, " for ", targetPosition, " cell ", cell, " colliders ", colliders)
			return false
	return true


func _activeBlockingColliders() -> int:
	var count := 0
	for object in _map.get_node("Entities/OutdoorObjects").get_children():
		if object.hitboxEnabled:
			count += 1
	return count


## One real crossing through the production border signal, recorded as the
## current automatic transition behavior.
## One real crossing through the production border signal, recorded as the
## current automatic transition behavior.
func _transitionRecord() -> Dictionary:
	var origin: Vector2i = _map.currentChunk
	var openBorders: Dictionary = _map.generatedChunks[origin].openBorders
	var direction := ""
	for candidate in ["right", "bottom", "left"]:
		if openBorders[candidate] != null:
			direction = candidate
			break
	if !_check(direction != "", "the entry chunk has a crossing border to characterize"):
		return {}
	var player: Node2D = _map.getPlayer()
	var destination: Vector2i = origin + HelperVariables.cardinalDirections[direction]
	var deadline := Time.get_ticks_msec() + 10000
	_map.checkIfChangeChunk(player, direction, HelperVariables.cardinalDirections[direction])
	while _map.currentChunk != destination and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(_map.currentChunk == destination, "crossing the %s border enters chunk %s" % [direction, str(destination)])
	while _map.getTransitionState() != 0 and Time.get_ticks_msec() < deadline:
		await get_tree().physics_frame
	_check(_map.getTransitionState() == 0, "the transition lock releases after arrival")
	_check(!player.paused, "the player is unpaused after the crossing")

	var arrivalBorder := _oppositeBorder(direction)
	var arrivalTile: Vector2i = _map.get_node("Map").local_to_map(player.position)
	var destinationTiles: Dictionary = _map.generatedChunks[destination].get("tiles", {})
	_check(_isInside(arrivalTile, CHARACTERIZED_CHUNK_SIZE), "the arrival tile is inside the destination grid")
	_check(int(destinationTiles.get(arrivalTile, -1)) == 1, "the arrival tile is walkable")
	var inwardTiles := _inwardDistance(arrivalTile, arrivalBorder, CHARACTERIZED_CHUNK_SIZE)
	_check(inwardTiles >= 2, "the arrival is at least two tiles inside the %s border (got %d)" % [arrivalBorder, inwardTiles])
	_check(_entranceIndicatorsMatch(), "the destination chunk installs one looping indicator per playable opening tile")
	var destinationIndicators := _actualEntranceBindings()
	print("transition: %s crossing from %s to %s, arrival %d tiles inside the %s border at %s" % [
		direction, str(origin), str(destination), inwardTiles, arrivalBorder, str(arrivalTile)
	])
	return {
		"direction": direction,
		"origin": str(origin),
		"destination": str(destination),
		"arrivalBorder": arrivalBorder,
		"arrivalTile": str(arrivalTile),
		"arrivalInwardTiles": inwardTiles,
		"destinationEntranceIndicatorCount": destinationIndicators.size(),
		"destinationEntranceIndicatorDigest": GenerationCharacterization.digest(destinationIndicators),
	}


## @return sorted `tile@border` bindings required by the displayed chunk.
func _expectedEntranceBindings() -> Array:
	var bindings := []
	var chunk: Vector2i = _map.currentChunk
	var record: Dictionary = _map.generatedChunks.get(chunk, {})
	var openBorders: Dictionary = record.get("openBorders", {})
	for border in BORDERS:
		var neighbor: Vector2i = chunk + HelperVariables.cardinalDirections[border]
		if !_map.session.hasChunk(neighbor):
			continue
		var openBorder = openBorders.get(border, null)
		if openBorder == null:
			continue
		for tileValue in openBorder.get("tiles", []):
			bindings.append("%s@%s" % [str(Vector2i(tileValue)), border])
	bindings.sort()
	return bindings


func _actualEntranceBindings() -> Array:
	var bindings := []
	var container = _map.get_node_or_null("Entities/ChunkEntrances")
	if container == null:
		return bindings
	for child in container.get_children():
		bindings.append("%s@%s" % [str(child.get_meta("tile", Vector2i(-1, -1))), str(child.get_meta("border", ""))])
	bindings.sort()
	return bindings


func _entranceIndicatorsMatch() -> bool:
	var expected := _expectedEntranceBindings()
	var actual := _actualEntranceBindings()
	if actual != expected:
		return false
	var container = _map.get_node_or_null("Entities/ChunkEntrances")
	var tileMap: TileMap = _map.get_node("Map")
	if container == null or container.get_child_count() != expected.size() or container.z_index != 1:
		return false
	var tiles: Array = _map.getEntranceIndicatorTiles()
	if tiles.size() != expected.size():
		return false
	for tileValue in tiles:
		if !(tileValue is Vector2i) or !_isInside(Vector2i(tileValue), CHARACTERIZED_CHUNK_SIZE):
			return false
	for child in container.get_children():
		if !(child is Node2D):
			return false
		var tileValue = child.get_meta("tile", null)
		var borderValue = child.get_meta("border", null)
		if !(tileValue is Vector2i) or typeof(borderValue) != TYPE_STRING:
			return false
		var tile: Vector2i = tileValue
		if !child.position.is_equal_approx(Vector2(tileMap.map_to_local(tile))):
			return false
		if !_indicatorHasNoCollision(child):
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
	return true


func _indicatorHasNoCollision(node: Node) -> bool:
	if node is CollisionObject2D or node is CollisionShape2D or node is CollisionPolygon2D:
		return false
	for child in node.get_children():
		if !_indicatorHasNoCollision(child):
			return false
	return true


func _worldInteractableSourceIds() -> Array:
	var ids := []
	for node in _map.get_node("Entities/Interactables").get_children():
		var sourceId := str(node.get("sourceId")) if node.get("sourceId") != null else ""
		if !sourceId.is_empty():
			ids.append(sourceId)
	return ids


func _hasLocationExit() -> bool:
	for node in _map.get_node("Entities/Interactables").get_children():
		if node.has_method("activate") and node.get("sourceId") == null:
			return true
	return false


## Border bands stay free of spawns and interactables.
func _isOnEntryBorderBand(cell: Vector2i) -> bool:
	return cell.x <= 0 or cell.y <= 1 or cell.x >= CHARACTERIZED_CHUNK_SIZE.x - 1 or cell.y >= CHARACTERIZED_CHUNK_SIZE.y - 2


func _isInside(cell: Vector2i, chunkSize: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < chunkSize.x and cell.y < chunkSize.y


func _inwardDistance(cell: Vector2i, border: String, chunkSize: Vector2i) -> int:
	match border:
		"left":
			return cell.x
		"right":
			return chunkSize.x - 1 - cell.x
		"top":
			return cell.y
		"bottom":
			return chunkSize.y - 1 - cell.y
	return 0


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


## @param timings wall-clock measurements; recorded but never compared, because
## they vary with the machine.
func _compareBaseline(characterization: Dictionary, timings: Dictionary) -> void:
	var current := {
		"location": str(characterization.location),
		"characterizationSeed": CHARACTERIZATION_SEED,
		"characterization": characterization,
	}
	var signature := GenerationCharacterization.digest(current)
	var stored := GenerationCharacterization.readBaseline(BASELINE_PATH)
	if stored.is_empty():
		var baseline := {
			"formatVersion": GenerationCharacterization.FORMAT_VERSION,
			"signature": signature,
			"timings": timings,
			"characterizationSeed": CHARACTERIZATION_SEED,
			"characterization": characterization,
		}
		if GenerationCharacterization.writeBaseline(BASELINE_PATH, baseline):
			print("baseline: RECORDED Clearwater Grove scene characterization at %s" % BASELINE_PATH)
		return

	_check(int(stored.get("formatVersion", -1)) == GenerationCharacterization.FORMAT_VERSION, "the fixture format is %d" % GenerationCharacterization.FORMAT_VERSION)
	_check(int(stored.get("characterizationSeed", -1)) == CHARACTERIZATION_SEED, "the fixture was recorded with seed %d" % CHARACTERIZATION_SEED)
	var storedCharacterization = stored.get("characterization", {})
	if !(storedCharacterization is Dictionary) or storedCharacterization.is_empty():
		_check(false, "the fixture has a characterization payload")
		return
	var storedChunkSize := str(storedCharacterization.get("chunkSize", ""))
	_check(storedChunkSize == str(characterization.chunkSize), "the fixture chunk size matches (%s)" % str(characterization.chunkSize))
	var storedSignature := GenerationCharacterization.digest({
		"location": str(storedCharacterization.get("location", "")),
		"characterizationSeed": int(stored.get("characterizationSeed", -1)),
		"characterization": storedCharacterization,
	})
	if storedSignature != signature:
		_check(false, "the generated chunks match the recorded characterization; delete %s to record the new behavior" % BASELINE_PATH)
		_printBaselineDifference(storedCharacterization, characterization)
		return
	print("baseline: PASS (characterization matches %s)" % BASELINE_PATH)


func _printBaselineDifference(stored: Dictionary, current: Dictionary) -> void:
	for key in current:
		if key == "chunks":
			continue
		if GenerationCharacterization.canonical(stored.get(key)) != GenerationCharacterization.canonical(current[key]):
			printerr("  %s: recorded %s, now %s" % [key, str(stored.get(key)), str(current[key])])
	var storedChunks = stored.get("chunks", {})
	var currentChunks: Dictionary = current.get("chunks", {})
	var reported := 0
	for chunkKey in currentChunks:
		var storedRecord = storedChunks.get(chunkKey) if storedChunks is Dictionary else null
		if GenerationCharacterization.canonical(storedRecord) == GenerationCharacterization.canonical(currentChunks[chunkKey]):
			continue
		if reported < 5:
			printerr("  chunk %s: recorded %s, now %s" % [str(chunkKey), str(storedRecord), str(currentChunks[chunkKey])])
		reported += 1
	if reported > 0:
		printerr("  %d of %d chunk records differ" % [reported, currentChunks.size()])

