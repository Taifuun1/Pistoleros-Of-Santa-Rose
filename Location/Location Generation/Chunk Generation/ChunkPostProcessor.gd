class_name ChunkPostProcessor
extends RefCounted

## Pure, worker-safe chunk post-processing
## (Docs/System Design/Iterative/Generated Location Polish.md §6.4).
##
## The caller supplies solved tiles, an immutable build spec and a task-local RNG.
## This class never reads scene nodes, sessions, autoloads or global randomness.

const Geometry = preload("res://Location/Location Generation/Chunk Generation/ChunkGeometry.gd")
const Reachability = preload("res://Location/Location Generation/Chunk Generation/ChunkReachability.gd")
const BORDERS: Array[String] = ["left", "right", "top", "bottom"]
const STAGE_COMMANDS := [
	"getOpenBorderTiles", "connectBorderEntrances", "transformOpenBordersToTiles",
	"fillVisibleEmptyTiles", "recordVegetation", "addInteractables",
]
const CARDINAL_DIRECTIONS := {
	"left": Vector2i(-1, 0),
	"right": Vector2i(1, 0),
	"top": Vector2i(0, -1),
	"bottom": Vector2i(0, 1),
}
const WATER_TILE := 0
const GROUND_TILE := 1
const TREE_TILE := 2
const WALL_TILE := 3
const ROUTE_COST_GROUND := 1.0
const ROUTE_COST_TREE := 4.0
const ROUTE_COST_WATER := 8.0

var chunkPosition := Vector2i.ZERO
var chunkSize := Vector2i.ZERO
var entryChunk := Vector2i.ZERO
var entryBorder := "top"
var instanceId := ""
var layoutChunks: Array = []
var generationVariables := {}
var chunkGenerationTypes := {}
var noiseOrigin := Vector2i.ZERO
var rng: RandomNumberGenerator = null

var chunk := {}
var reachabilityValid := true
var errors: Array[String] = []
var reachableGround := {}
var arrivalTiles := {}
var _reachabilityAnchor := Vector2i(-1, -1)
var selectedOpenBorderTiles := {}


func process(
	solvedTiles: Dictionary,
	buildSpec: Dictionary,
	generationType: String,
	taskRng: RandomNumberGenerator,
	_attempt: int
) -> Dictionary:
	_reset()
	if !_loadSpec(buildSpec):
		return _failure()
	if taskRng == null:
		_fail("missing task-local RNG")
		return _failure()
	rng = taskRng
	if !chunkGenerationTypes.get("types", {}).has(generationType):
		_fail("unknown generation type '%s'" % generationType)
		return _failure()
	chunk = {
		"tiles": solvedTiles.duplicate(true),
		"vegetation": [],
		"interactables": {},
		"generationType": generationType,
		"generationVersion": int(buildSpec.get("generationVersion", 1)),
	}
	var commands: Dictionary = chunkGenerationTypes.types[generationType]
	for commandName in commands:
		if commandName in STAGE_COMMANDS:
			continue
		_runCommand(str(commandName), commands[commandName])
		if !reachabilityValid:
			break
	if reachabilityValid and commands.has("getOpenBorderTiles"):
		getOpenBorderTiles()
	if reachabilityValid and commands.has("connectBorderEntrances"):
		connectBorderEntrances()
	if reachabilityValid and commands.has("transformOpenBordersToTiles"):
		transformOpenBordersToTiles()
	if reachabilityValid and commands.has("fillVisibleEmptyTiles"):
		fillVisibleEmptyTiles()
	if reachabilityValid:
		validateReachability()
	var interactables: Array = commands.get("addInteractables", [])
	if reachabilityValid and bool(generationVariables.get("ensureInteractableCapacity", false)):
		_ensureReachableInteractableCapacity(interactables)
	if reachabilityValid and commands.has("recordVegetation"):
		recordVegetation(commands.recordVegetation)
	if reachabilityValid and commands.has("addInteractables"):
		addInteractables(interactables)
	if reachabilityValid:
		validateReachability()
	if reachabilityValid and chunkPosition == entryChunk:
		chunk["entrySpawn"] = arrivalTiles.get(entryBorder, Vector2i(-1, -1))
	if reachabilityValid:
		for message in Reachability.chunkErrors(chunkPosition, chunk, chunkSize, entryChunk):
			_fail(str(message))
	if !reachabilityValid:
		return _failure()
	return { "success": true, "record": chunk.duplicate(true), "errors": [] as Array[String] }


func _reset() -> void:
	chunk = {}
	reachabilityValid = true
	errors = []
	reachableGround = {}
	arrivalTiles = {}
	_reachabilityAnchor = Vector2i(-1, -1)
	selectedOpenBorderTiles = { "left": [], "right": [], "top": [], "bottom": [] }
	rng = null


func _loadSpec(buildSpec: Dictionary) -> bool:
	var sizeValue = buildSpec.get("chunkSize", null)
	var positionValue = buildSpec.get("chunkPosition", null)
	if !(sizeValue is Vector2i) or sizeValue.x <= 0 or sizeValue.y <= 0:
		_fail("invalid chunk size")
		return false
	if !(positionValue is Vector2i):
		_fail("invalid chunk position")
		return false
	var variablesValue = buildSpec.get("generationVariables", null)
	var typesValue = buildSpec.get("chunkGenerationTypes", null)
	if !(variablesValue is Dictionary) or !(typesValue is Dictionary):
		_fail("missing generation definition")
		return false
	chunkSize = sizeValue
	chunkPosition = positionValue
	entryChunk = buildSpec.get("entryChunk", Vector2i.ZERO)
	entryBorder = str(buildSpec.get("entryBorder", "top"))
	instanceId = str(buildSpec.get("instanceId", ""))
	layoutChunks = buildSpec.get("layoutChunks", []).duplicate()
	generationVariables = variablesValue
	chunkGenerationTypes = typesValue
	noiseOrigin = buildSpec.get("noiseOrigin", Vector2i.ZERO)
	return true


func _failure() -> Dictionary:
	return { "success": false, "record": {}, "errors": errors.duplicate() }


func _fail(reason: String) -> bool:
	reachabilityValid = false
	if !errors.has(reason):
		errors.append(reason)
	return false


func _runCommand(commandName: String, parameters) -> void:
	match commandName:
		"generateFromNoiseMap":
			generateFromNoiseMap(parameters)
		"randomizeTileToTile":
			randomizeTileToTile(parameters)
		"cleanUpTile":
			cleanUpTile(parameters)
		_:
			_fail("unsupported terrain command '%s'" % commandName)


func _randi() -> int:
	return rng.randi()


func _randiRange(from: int, to: int) -> int:
	if to <= from:
		return from
	return from + (_randi() % (to - from + 1))


func _hasLogicalChunk(target: Vector2i) -> bool:
	return layoutChunks.has(target)


func _cellOrder(a: Vector2i, b: Vector2i) -> bool:
	if a.y != b.y:
		return a.y < b.y
	return a.x < b.x


func _sortedCells(tiles: Dictionary) -> Array:
	var cells := []
	for cell in tiles:
		cells.append(Vector2i(cell))
	cells.sort_custom(_cellOrder)
	return cells


func _calculateHalfwayPoint(border: String, halfwayPoint: int) -> Vector2i:
	return Geometry.halfwayTile(border, halfwayPoint, chunkSize)


func _isTileOneOfTypes(tilePosition: Vector2i, tileTypes: Array) -> bool:
	return tileTypes.has(int(chunk.tiles.get(tilePosition, -1)))


func _isTileInOpenBorder(tile: Vector2i) -> bool:
	for border in chunk.get("openBorders", {}):
		var openBorder = chunk.openBorders[border]
		if openBorder != null and openBorder.tiles.has(tile):
			return true
	return false


func generateFromNoiseMap(parameters) -> void:
	if !(parameters is Dictionary) or parameters.get("noiseMap", null) == null:
		_fail("invalid noise-map command")
		return
	var noise: FastNoiseLite = parameters.noiseMap.duplicate()
	noise.seed = _randi()
	for x in chunkSize.x:
		for y in chunkSize.y:
			var noiseValue := noise.get_noise_2d(noiseOrigin.x + x, noiseOrigin.y + y)
			if noiseValue > parameters.noiseCutoff:
				chunk.tiles[Vector2i(x, y)] = WATER_TILE

func getOpenBorderTiles() -> void:
	var candidates := { "left": [], "right": [], "top": [], "bottom": [] }
	var tilesOpen := false
	var firstOpenTile = null
	for x in range(2, chunkSize.x - 2):
		for y in 2:
			if int(chunk.tiles.get(Vector2i(x, y), -1)) == GROUND_TILE:
				if !tilesOpen:
					firstOpenTile = 2 * x + y
					tilesOpen = true
			elif tilesOpen:
				candidates.top.append(_borderRun("top", firstOpenTile, 2 * x + y - 1))
				firstOpenTile = null
				tilesOpen = false
	for x in range(2, chunkSize.x - 2):
		for y in 2:
			if int(chunk.tiles.get(Vector2i(x, chunkSize.y - 2 + y), -1)) == GROUND_TILE:
				if !tilesOpen:
					firstOpenTile = 2 * x + y
					tilesOpen = true
			elif tilesOpen:
				candidates.bottom.append(_borderRun("bottom", firstOpenTile, 2 * x + y - 1))
				firstOpenTile = null
				tilesOpen = false
	for y in range(4, chunkSize.y - 4):
		if int(chunk.tiles.get(Vector2i(0, y), -1)) == GROUND_TILE:
			if !tilesOpen:
				firstOpenTile = y
				tilesOpen = true
		elif tilesOpen:
			candidates.left.append(_borderRun("left", firstOpenTile, y - 1))
			firstOpenTile = null
			tilesOpen = false
	for y in range(4, chunkSize.y - 4):
		if int(chunk.tiles.get(Vector2i(chunkSize.x - 1, y), -1)) == GROUND_TILE:
			if !tilesOpen:
				firstOpenTile = y
				tilesOpen = true
		elif tilesOpen:
			candidates.right.append(_borderRun("right", firstOpenTile, y - 1))
			firstOpenTile = null
			tilesOpen = false
	for border in BORDERS:
		var filtered := []
		for openBorder in candidates[border]:
			if openBorder.lastOpenTile - openBorder.firstOpenTile >= 2:
				filtered.append(openBorder)
		candidates[border] = filtered
	for border in BORDERS:
		if !_hasLogicalChunk(chunkPosition + CARDINAL_DIRECTIONS[border]):
			selectedOpenBorderTiles[border] = null
			continue
		if candidates[border].is_empty():
			candidates[border].append(generateOpenBorder(border))
		selectedOpenBorderTiles[border] = candidates[border][_randi() % candidates[border].size()]
	if chunkPosition == entryChunk:
		var entryX := chunkSize.x / 2 - 1
		selectedOpenBorderTiles.top = {
			"firstOpenTile": entryX * 2,
			"lastOpenTile": entryX * 2 + 3,
			"halfwayPoint": Vector2i(entryX, 1),
		}
		for cell in [Vector2i(entryX, 0), Vector2i(entryX, 1), Vector2i(entryX + 1, 0), Vector2i(entryX + 1, 1)]:
			chunk.tiles[cell] = GROUND_TILE


func _borderRun(border: String, firstOpenTile: int, lastOpenTile: int) -> Dictionary:
	var halfway := firstOpenTile + ((lastOpenTile - firstOpenTile) / 2)
	return {
		"firstOpenTile": firstOpenTile,
		"lastOpenTile": lastOpenTile,
		"halfwayPoint": _calculateHalfwayPoint(border, halfway),
	}


func generateOpenBorder(border: String) -> Dictionary:
	var openBorder := {}
	var tiles := []
	if border == "left" or border == "right":
		var firstOpenTile := Vector2i(0, (_randi() % (chunkSize.y - 8)) + 4)
		if border == "right":
			firstOpenTile.x = chunkSize.x - 1
		openBorder = {
			"firstOpenTile": firstOpenTile.y,
			"lastOpenTile": firstOpenTile.y + 4,
			"halfwayPoint": firstOpenTile + Vector2i(0, 2),
		}
		for index in 4:
			tiles.append(Vector2i(firstOpenTile.x, firstOpenTile.y + index))
	else:
		var firstOpenTile := Vector2i((_randi() % (chunkSize.x - 4)) + 2, 0)
		if border == "bottom":
			firstOpenTile.y = chunkSize.y - 2
		if firstOpenTile.x % 2 == 1:
			firstOpenTile.y += 1
			tiles.append(Vector2i(firstOpenTile.x / 2, firstOpenTile.y))
			tiles.append(Vector2i(firstOpenTile.x / 2 + 1, firstOpenTile.y - 1))
			tiles.append(Vector2i(firstOpenTile.x / 2 + 1, firstOpenTile.y))
			tiles.append(Vector2i(firstOpenTile.x / 2 + 2, firstOpenTile.y - 1))
		else:
			for x in 2:
				for y in 2:
					tiles.append(Vector2i(firstOpenTile.x / 2 + x, firstOpenTile.y + y))
		openBorder = {
			"firstOpenTile": firstOpenTile.x,
			"lastOpenTile": firstOpenTile.x + 4,
			"halfwayPoint": Vector2i(firstOpenTile.x / 2, firstOpenTile.y),
		}
	for tile in tiles:
		chunk.tiles[tile] = GROUND_TILE
	return openBorder

func connectBorderEntrances() -> void:
	var walkableGraph := _makeWalkableGraph()
	var weightedGraph := _makeWeightedGraph()
	var centerline := {}
	var corridor := {}
	var clearance := {}
	for openBorder in BORDERS:
		for otherOpenBorder in BORDERS:
			if openBorder == otherOpenBorder:
				continue
			if !_hasLogicalChunk(chunkPosition + CARDINAL_DIRECTIONS[otherOpenBorder]):
				continue
			if !((chunkPosition == entryChunk and openBorder == "top") or
				_hasLogicalChunk(chunkPosition + CARDINAL_DIRECTIONS[openBorder])):
				continue
			var start: Vector2i = selectedOpenBorderTiles[openBorder].halfwayPoint
			var goal: Vector2i = selectedOpenBorderTiles[otherOpenBorder].halfwayPoint
			if !_calculatePath(walkableGraph, start, goal).is_empty():
				continue
			var path := _calculatePath(weightedGraph, start, goal)
			for tileValue in path:
				var tile := Vector2i(tileValue)
				chunk.tiles[tile] = GROUND_TILE
				centerline[tile] = true
				corridor[tile] = true
				weightedGraph.set_point_weight_scale(_id(tile), ROUTE_COST_GROUND)
				_addWalkablePoint(walkableGraph, tile)
			for index in path.size():
				_clearRouteSide(path, index, corridor, clearance)
	_ensureOpenBorderArrivals(walkableGraph, weightedGraph, centerline, corridor, clearance)
	chunk.routeCenterlineTiles = _sortedCells(centerline)
	chunk.routeClearanceTiles = _sortedCells(clearance)
	chunk.requiredPathTiles = _sortedCells(corridor)


## A chunk with only one logical neighbor has no border pair to connect. Carve a
## deterministic route from any opening whose component lacks a safe arrival to
## the central safe component before final validation.
func _ensureOpenBorderArrivals(
	walkableGraph: AStar2D,
	weightedGraph: AStar2D,
	centerline: Dictionary,
	corridor: Dictionary,
	clearance: Dictionary
) -> void:
	for border in BORDERS:
		var openBorder = selectedOpenBorderTiles.get(border, null)
		if openBorder == null:
			continue
		var start: Vector2i = openBorder.halfwayPoint
		if int(chunk.tiles.get(start, -1)) != GROUND_TILE:
			chunk.tiles[start] = GROUND_TILE
		var component := Reachability.reachableGround(chunk.tiles, [start])
		if _componentHasSafeArrival(component):
			continue
		var target := _centralSafeArrival(component)
		if target.x < 0:
			continue
		var path := _calculatePath(weightedGraph, start, target)
		if path.is_empty():
			continue
		for tileValue in path:
			var tile := Vector2i(tileValue)
			chunk.tiles[tile] = GROUND_TILE
			centerline[tile] = true
			corridor[tile] = true
			weightedGraph.set_point_weight_scale(_id(tile), ROUTE_COST_GROUND)
			_addWalkablePoint(walkableGraph, tile)
		for index in path.size():
			_clearRouteSide(path, index, corridor, clearance)


func _componentHasSafeArrival(component: Dictionary) -> bool:
	for cellValue in component:
		if Reachability.isSafeArrival(Vector2i(cellValue), chunk.tiles, chunkSize):
			return true
	return false


func _centralSafeArrival(excluded: Dictionary) -> Vector2i:
	var center := Vector2(chunkSize) * 0.5
	var candidates := []
	for tileValue in chunk.tiles:
		var cell := Vector2i(tileValue)
		if excluded.has(cell) or int(chunk.tiles[cell]) != GROUND_TILE:
			continue
		if Reachability.isSafeArrival(cell, chunk.tiles, chunkSize):
			candidates.append(cell)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var aDistance := Vector2(a).distance_squared_to(center)
		var bDistance := Vector2(b).distance_squared_to(center)
		if !is_equal_approx(aDistance, bDistance):
			return aDistance < bDistance
		return _cellOrder(a, b)
	)
	return candidates[0] if !candidates.is_empty() else Vector2i(-1, -1)


## Applies one deterministic lateral companion so the route has a two-cell-thick
## throat. Existing ground wins; otherwise the side needing fewer carved cells
## wins, with path tangent and row parity breaking ties.
func _clearRouteSide(path: PackedVector2Array, index: int, corridor: Dictionary, clearance: Dictionary) -> void:
	var tile := Vector2i(path[index])
	var sides := _routeSides(path, index, tile)
	var best := Vector2i(-1, -1)
	var bestCost := 1 << 30
	for side in sides:
		var cell: Vector2i = tile + side
		if !Geometry.isInside(cell, chunkSize):
			continue
		var tileId := int(chunk.tiles.get(cell, -1))
		if tileId < 0 or tileId == WALL_TILE:
			continue
		var cost := 0 if tileId == GROUND_TILE or corridor.has(cell) else 1
		if cost < bestCost:
			bestCost = cost
			best = cell
	if best.x < 0:
		return
	chunk.tiles[best] = GROUND_TILE
	corridor[best] = true
	clearance[best] = true


func _routeSides(path: PackedVector2Array, index: int, tile: Vector2i) -> Array[Vector2i]:
	var forwardX := 0
	if index + 1 < path.size():
		forwardX = int(path[index + 1].x) - tile.x
	elif index > 0:
		forwardX = tile.x - int(path[index - 1].x)
	if forwardX > 0:
		return [Vector2i.RIGHT, Vector2i.LEFT]
	if forwardX < 0:
		return [Vector2i.LEFT, Vector2i.RIGHT]
	if tile.y % 2 == 1:
		return [Vector2i.RIGHT, Vector2i.LEFT]
	return [Vector2i.LEFT, Vector2i.RIGHT]


func _routeCost(tile: int) -> float:
	if tile == GROUND_TILE:
		return ROUTE_COST_GROUND
	if tile == TREE_TILE:
		return ROUTE_COST_TREE
	if tile == WATER_TILE:
		return ROUTE_COST_WATER
	return 0.0


func _makeWalkableGraph() -> AStar2D:
	var graph := AStar2D.new()
	var points := []
	for x in chunkSize.x:
		for y in chunkSize.y:
			var cell := Vector2i(x, y)
			if int(chunk.tiles.get(cell, -1)) != GROUND_TILE:
				continue
			points.append(cell)
			graph.add_point(_id(cell), Vector2(cell), ROUTE_COST_GROUND)
	_connectGraph(graph, points)
	return graph


func _makeWeightedGraph() -> AStar2D:
	var graph := AStar2D.new()
	var points := []
	for x in chunkSize.x:
		for y in chunkSize.y:
			var cell := Vector2i(x, y)
			var cost := _routeCost(int(chunk.tiles.get(cell, -1)))
			if cost <= 0.0:
				continue
			points.append(cell)
			graph.add_point(_id(cell), Vector2(cell), cost)
	_connectGraph(graph, points)
	return graph


func _connectGraph(graph: AStar2D, points: Array) -> void:
	for pointValue in points:
		var point: Vector2i = pointValue
		for neighbor in Reachability.gameplayNeighbors(point):
			if neighbor.y != point.y + 1 or !Geometry.isInside(neighbor, chunkSize):
				continue
			if graph.has_point(_id(neighbor)):
				graph.connect_points(_id(point), _id(neighbor), true)


func _calculatePath(graph: AStar2D, start: Vector2i, goal: Vector2i) -> PackedVector2Array:
	if !graph.has_point(_id(start)) or !graph.has_point(_id(goal)):
		return PackedVector2Array()
	return graph.get_point_path(_id(start), _id(goal))


func _addWalkablePoint(graph: AStar2D, point: Vector2i) -> void:
	if graph.has_point(_id(point)):
		return
	graph.add_point(_id(point), Vector2(point), 1.0)
	for neighbor in Reachability.gameplayNeighbors(point):
		if graph.has_point(_id(neighbor)):
			graph.connect_points(_id(point), _id(neighbor), true)


func _id(point: Vector2i) -> int:
	var a := point.x
	var b := point.y
	return (a + b) * (a + b + 1) / 2 + b

func transformOpenBordersToTiles() -> void:
	var borderTiles := { "left": [], "right": [], "top": [], "bottom": [] }
	for border in BORDERS:
		if selectedOpenBorderTiles[border] == null:
			borderTiles[border] = null
			continue
		var transformed := transformOpenBorderToTiles(border, selectedOpenBorderTiles[border])
		for tileValue in transformed.tiles:
			chunk.tiles[Vector2i(tileValue)] = GROUND_TILE
		borderTiles[border] = transformed
	chunk.openBorders = borderTiles


func transformOpenBorderToTiles(border: String, tiles) -> Dictionary:
	var firstOpenTile := Vector2i.ZERO
	var lastOpenTile := Vector2i.ZERO
	var borderTiles := []
	if border == "left" or border == "right":
		firstOpenTile = Vector2i(0, tiles.firstOpenTile)
		lastOpenTile = Vector2i(0, tiles.lastOpenTile)
		if border == "right":
			firstOpenTile.x = chunkSize.x - 1
		for y in range(tiles.firstOpenTile, tiles.lastOpenTile + 1):
			borderTiles.append(Vector2i(firstOpenTile.x, y))
	else:
		firstOpenTile.x = tiles.firstOpenTile / 2
		lastOpenTile.x = tiles.lastOpenTile / 2
		if border == "bottom":
			firstOpenTile.y = chunkSize.y - 2
		if firstOpenTile.x % 2 == 1:
			firstOpenTile.y += 1
		if lastOpenTile.x % 2 == 1:
			lastOpenTile.y += 1
		if border == "top":
			for x in range(firstOpenTile.x, lastOpenTile.x + 1):
				for y in 2:
					borderTiles.append(Vector2i(x, y))
		if border == "bottom":
			for x in range(firstOpenTile.x, lastOpenTile.x + 1):
				for y in 2:
					borderTiles.append(Vector2i(x, chunkSize.y - 2 + y))
	return {
		"firstOpenTile": firstOpenTile,
		"lastOpenTile": lastOpenTile,
		"tiles": borderTiles,
		"halfwayTile": tiles.halfwayPoint,
	}


func fillVisibleEmptyTiles() -> void:
	for border in chunk.openBorders:
		if chunk.openBorders[border] == null:
			continue
		for tileValue in chunk.openBorders[border].tiles:
			var tile := Vector2i(tileValue)
			if border == "top" or border == "bottom":
				for index in range(1, 5):
					chunk.tiles[tile + CARDINAL_DIRECTIONS[border] * index] = GROUND_TILE
			else:
				for index in range(1, 3):
					chunk.tiles[tile + CARDINAL_DIRECTIONS[border] * index] = GROUND_TILE
	for x in range(-Geometry.TILE_PADDING.x, chunkSize.x + Geometry.TILE_PADDING.x):
		for y in range(-Geometry.TILE_PADDING.y, chunkSize.y + Geometry.TILE_PADDING.y):
			var cell := Vector2i(x, y)
			if !chunk.tiles.has(cell) and !_isTileInOpenBorder(cell):
				chunk.tiles[cell] = TREE_TILE


func randomizeTileToTile(parameters) -> void:
	for cellValue in _sortedCells(chunk.tiles):
		var cell: Vector2i = cellValue
		if int(chunk.tiles[cell]) == parameters.fromTileType and _randi() % 100 < parameters.tileChance:
			chunk.tiles[cell] = parameters.toTileType


func recordVegetation(parameters = null) -> void:
	var rules := _vegetationRules(parameters)
	if rules.is_empty():
		chunk.vegetation = []
		return
	var treeSprites: Array = rules.get("treeSprites", [])
	var bushSprites: Array = rules.get("bushSprites", [])
	var largeBushSprites: Array = rules.get("largeBushSprites", [])
	var flowerSprites: Array = rules.get("flowerSprites", [])
	var treeKind := str(rules.get("treeKind", "tree"))
	var bushKind := str(rules.get("bushKind", "bush"))
	var largeBushKind := str(rules.get("largeBushKind", "large_bush"))
	var flowerKind := str(rules.get("flowerKind", "flower"))
	var reserved := {}
	for tileValue in chunk.get("requiredPathTiles", []):
		reserved[Vector2i(tileValue)] = true
	for arrivalValue in arrivalTiles.values():
		reserved[Vector2i(arrivalValue)] = true
	for border in chunk.get("openBorders", {}):
		var openBorder = chunk.openBorders[border]
		if openBorder == null:
			continue
		for tileValue in openBorder.get("tiles", []):
			reserved[Vector2i(tileValue)] = true
	var occupied := {}
	var vegetation := []
	var chunkKey := "%d,%d" % [chunkPosition.x, chunkPosition.y]
	for cellValue in _sortedCells(chunk.tiles):
		var cell: Vector2i = cellValue
		if int(chunk.tiles[cell]) != TREE_TILE:
			continue
		if reserved.has(cell):
			chunk.tiles[cell] = GROUND_TILE
			continue
		if !Geometry.isInside(cell, chunkSize):
			vegetation.append(_vegetationEntry(cell, treeKind, _pickSprite(treeSprites), true, chunkKey))
			occupied[cell] = true
			continue
		var category := _pickVegetationCategory(rules)
		if category == "clearing":
			chunk.tiles[cell] = GROUND_TILE
			continue
		if category == "bush":
			var large := _randi() % 100 < int(rules.get("largeBushChance", 0))
			if large:
				vegetation.append(_vegetationEntry(cell, largeBushKind, _pickSprite(largeBushSprites), true, chunkKey))
				occupied[cell] = true
			else:
				chunk.tiles[cell] = GROUND_TILE
				vegetation.append(_vegetationEntry(cell, bushKind, _pickSprite(bushSprites), false, chunkKey))
				occupied[cell] = true
			continue
		vegetation.append(_vegetationEntry(cell, treeKind, _pickSprite(treeSprites), true, chunkKey))
		occupied[cell] = true
	var flowerChance := int(rules.get("flowerChance", 0))
	if flowerChance > 0 and !flowerSprites.is_empty():
		for cellValue in _sortedCells(chunk.tiles):
			var cell: Vector2i = cellValue
			if !Geometry.isInside(cell, chunkSize) or occupied.has(cell) or reserved.has(cell):
				continue
			if int(chunk.tiles[cell]) != GROUND_TILE or _randi() % 100 >= flowerChance:
				continue
			vegetation.append(_vegetationEntry(cell, flowerKind, _pickSprite(flowerSprites), false, chunkKey))
			occupied[cell] = true
	chunk.vegetation = vegetation


func _vegetationRules(parameters) -> Dictionary:
	var defaults: Dictionary = generationVariables.get("vegetationDefaults", {})
	var archetypeRules := {}
	if parameters is Dictionary:
		archetypeRules = parameters
	else:
		var active: Dictionary = chunkGenerationTypes.get("types", {}).get(str(chunk.get("generationType", "")), {})
		archetypeRules = active.get("vegetation", {})
		if archetypeRules.is_empty():
			var byArchetype = generationVariables.get("vegetationByArchetype", {})
			if byArchetype is Dictionary:
				archetypeRules = byArchetype.get(str(chunk.get("generationType", "")), {})
	var rules := defaults.duplicate(true)
	for key in archetypeRules:
		rules[key] = archetypeRules[key]
	return rules


func _pickVegetationCategory(rules: Dictionary) -> String:
	var treeChance := maxi(int(rules.get("treeChance", 100)), 0)
	var bushChance := maxi(int(rules.get("bushChance", 0)), 0)
	var clearingChance := maxi(int(rules.get("clearingChance", 0)), 0)
	var total := treeChance + bushChance + clearingChance
	if total <= 0:
		return "tree"
	var roll := _randi() % total
	if roll < treeChance:
		return "tree"
	if roll < treeChance + bushChance:
		return "bush"
	return "clearing"


func _pickSprite(sprites: Array) -> String:
	if sprites.is_empty():
		return ""
	return str(sprites[_randi() % sprites.size()])


func _vegetationEntry(cell: Vector2i, kind: String, sprite: String, blocking: bool, chunkKey: String) -> Dictionary:
	return {
		"id": "%s|%s|%d,%d" % [instanceId, chunkKey, cell.x, cell.y],
		"tile": cell,
		"kind": kind,
		"sprite": sprite,
		"blocking": blocking,
	}

func validateReachability() -> bool:
	reachabilityValid = true
	reachableGround = {}
	arrivalTiles = {}
	var anchors := []
	var openBorders: Dictionary = chunk.get("openBorders", {})
	for border in openBorders:
		var openBorder = openBorders[border]
		if openBorder == null:
			continue
		for tileValue in openBorder.get("tiles", []):
			var tile := Vector2i(tileValue)
			if !anchors.has(tile):
				anchors.append(tile)
		var halfway := Vector2i(openBorder.get("halfwayTile", Vector2i(-1, -1)))
		if !anchors.has(halfway):
			anchors.append(halfway)
	if anchors.is_empty():
		return true
	anchors.sort_custom(_cellOrder)
	_reachabilityAnchor = anchors[0]
	reachableGround = Reachability.reachableGround(chunk.tiles, [anchors[0]])
	for anchor in anchors:
		if !reachableGround.has(anchor):
			return _fail("required border cell %s is not reachable from %s" % [str(anchor), str(anchors[0])])
	for border in openBorders:
		var openBorder = openBorders[border]
		if openBorder == null:
			continue
		var halfway := Vector2i(openBorder.get("halfwayTile", Vector2i(-1, -1)))
		var target := halfway + Geometry.inwardDirection(border) * Reachability.ARRIVAL_INSET
		var arrival := Reachability.nearestSafeArrival(reachableGround, target, chunk.tiles, chunkSize)
		if arrival.x < 0:
			return _fail("border %s has no safe reachable arrival near %s" % [border, str(target)])
		arrivalTiles[border] = arrival
	chunk.arrivalTiles = arrivalTiles.duplicate()
	return true


func _interactableReachable(tile: Vector2i, allowedTile: int) -> bool:
	if reachableGround.has(tile):
		return true
	if allowedTile == GROUND_TILE:
		return false
	for neighbor in Reachability.gameplayNeighbors(tile):
		if reachableGround.has(neighbor):
			return true
	return false


func _ensureReachableInteractableCapacity(interactables: Array) -> void:
	var required := 0
	for interactable in interactables:
		required += int(interactable.count[1])
	if required <= 0:
		return
	var guard := 0
	while _eligibleCapacityCount() < required and guard < required * 4:
		guard += 1
		var frontier := _clearableCapacityFrontier()
		if frontier.is_empty():
			_fail("could not grow enough reachable ground for %d interactables" % required)
			return
		var cleared: Vector2i = frontier[0]
		chunk.tiles[cleared] = GROUND_TILE
		reachableGround = Reachability.reachableGround(chunk.tiles, [_reachabilityAnchor])
	if _eligibleCapacityCount() < required:
		_fail("reachable ground has %d candidates but interactables need %d" % [
			_eligibleCapacityCount(), required,
		])


func _eligibleCapacityCount() -> int:
	var count := 0
	for x in range(1, chunkSize.x - 1):
		for y in range(2, chunkSize.y - 2):
			var cell := Vector2i(x, y)
			if reachableGround.has(cell) and !_isTileInOpenBorder(cell) and !arrivalTiles.values().has(cell):
				count += 1
	return count


func _clearableCapacityFrontier() -> Array:
	var trees := []
	var water := []
	for x in range(1, chunkSize.x - 1):
		for y in range(2, chunkSize.y - 2):
			var cell := Vector2i(x, y)
			var tile := int(chunk.tiles.get(cell, -1))
			if tile != WATER_TILE and tile != TREE_TILE:
				continue
			if _isTileInOpenBorder(cell):
				continue
			var touchesReachable := false
			for neighbor in Reachability.gameplayNeighbors(cell):
				if reachableGround.has(neighbor):
					touchesReachable = true
					break
			if !touchesReachable:
				continue
			if tile == TREE_TILE:
				trees.append(cell)
			else:
				water.append(cell)
	trees.sort_custom(_cellOrder)
	water.sort_custom(_cellOrder)
	if trees.is_empty():
		return trees + water
	return trees


func _filterClearedVegetation() -> void:
	var kept := []
	for entryValue in chunk.get("vegetation", []):
		var entry: Dictionary = entryValue
		var tile: Vector2i = entry.get("tile", Vector2i(-1, -1))
		# Ground-based flavour vegetation is intentional. Remove only stale
		# blocking vegetation on a tile that was cleared for routes or capacity.
		if !bool(entry.get("blocking", true)) or int(chunk.tiles.get(tile, -1)) == TREE_TILE:
			kept.append(entry)
	chunk.vegetation = kept

func addInteractables(interactables) -> void:
	if !(interactables is Array):
		_fail("invalid interactable command")
		return
	var placed: Dictionary = chunk.get("interactables", {})
	var used := {}
	for record in placed.values():
		used[record.tile] = true
	if reachableGround.is_empty() or arrivalTiles.is_empty():
		validateReachability()
	if generationVariables.get("ensureInteractableCapacity", false):
		_ensureReachableInteractableCapacity(interactables)
	for arrivalValue in arrivalTiles.values():
		used[Vector2i(arrivalValue)] = true
	var chunkKey := "%d,%d" % [chunkPosition.x, chunkPosition.y]
	for interactable in interactables:
		var amount := _randiRange(int(interactable.count[0]), int(interactable.count[1]))
		var candidates := _interactableCandidates(str(interactable.tileType), used)
		if candidates.size() < amount:
			_fail("interactable '%s' needs %d reachable candidates, found %d" % [
				str(interactable.name), amount, candidates.size(),
			])
		if candidates.is_empty():
			continue
		_shuffle(candidates)
		var chosen: Array = candidates.slice(0, mini(amount, candidates.size()))
		chosen.sort_custom(_cellOrder)
		for tileValue in chosen:
			var tile: Vector2i = tileValue
			used[tile] = true
			var sourceId := "%s|%s|%d,%d" % [instanceId, chunkKey, tile.x, tile.y]
			var herbId := str(interactable.get("herbId", ""))
			if herbId.is_empty() and str(interactable.type) == "Herbs":
				herbId = str(generationVariables.get("herbId", ""))
			placed[sourceId] = {
				"tile": tile,
				"name": interactable.name,
				"type": interactable.type,
				"definitionId": interactable.name,
				"herbId": herbId,
				"harvested": false,
			}
		_filterClearedVegetation()
	chunk.interactables = placed


func _interactableCandidates(tileType: String, used: Dictionary) -> Array:
	var allowedTile := GROUND_TILE
	if tileType == "water":
		allowedTile = WATER_TILE
	elif tileType == "trees":
		allowedTile = TREE_TILE
	var reserved := {}
	for tileValue in chunk.get("requiredPathTiles", []):
		reserved[Vector2i(tileValue)] = true
	for entryValue in chunk.get("vegetation", []):
		reserved[(entryValue as Dictionary).get("tile", Vector2i(-1, -1))] = true
	var candidates := []
	for x in range(1, chunkSize.x - 1):
		for y in range(2, chunkSize.y - 2):
			var cell := Vector2i(x, y)
			if used.has(cell) or reserved.has(cell) or _isTileInOpenBorder(cell):
				continue
			if int(chunk.tiles.get(cell, -1)) != allowedTile:
				continue
			if !_interactableReachable(cell, allowedTile):
				continue
			candidates.append(cell)
	return candidates


func _shuffle(values: Array) -> void:
	for index in range(values.size() - 1, 0, -1):
		var swapIndex := _randi() % (index + 1)
		var held = values[index]
		values[index] = values[swapIndex]
		values[swapIndex] = held

func cleanUpBorders() -> void:
	var rightEdge := chunkSize.x - 1
	for y in chunkSize.y:
		if (
			int(chunk.tiles.get(Vector2i(0, y), -1)) != TREE_TILE and
			(
				chunk.openBorders.left == null or
				(chunk.openBorders.left != null and !chunk.openBorders.left.tiles.has(Vector2i(0, y)))
			)
		):
			chunk.tiles[Vector2i(0, y)] = TREE_TILE
	for y in chunkSize.y:
		if (
			int(chunk.tiles.get(Vector2i(rightEdge, y), -1)) != TREE_TILE and
			(
				chunk.openBorders.right == null or
				(chunk.openBorders.right != null and !chunk.openBorders.right.tiles.has(Vector2i(rightEdge, y)))
			)
		):
			chunk.tiles[Vector2i(rightEdge, y)] = TREE_TILE
	for x in chunkSize.x:
		for y in 2:
			if (
				int(chunk.tiles.get(Vector2i(x, y), -1)) != TREE_TILE and
				(
					chunk.openBorders.top == null or
					(chunk.openBorders.top != null and !chunk.openBorders.top.tiles.has(Vector2i(x, y)))
				)
			):
				chunk.tiles[Vector2i(x, y)] = TREE_TILE
	for x in chunkSize.x:
		for y in range(chunkSize.y - 2, chunkSize.y):
			if (
				int(chunk.tiles.get(Vector2i(x, y), -1)) != TREE_TILE and
				(
					chunk.openBorders.bottom == null or
					(chunk.openBorders.bottom != null and !chunk.openBorders.bottom.tiles.has(Vector2i(x, y)))
				)
			):
				chunk.tiles[Vector2i(x, y)] = TREE_TILE


func _checkAdjacentTilesForTile(tile: Vector2i, tileTypes: Array, checkForTile: bool = true) -> Array:
	var found := []
	for direction in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 1)]:
		var candidate: Vector2i = tile + direction
		if !Geometry.isInside(candidate, chunkSize):
			continue
		var matches := _isTileOneOfTypes(candidate, tileTypes)
		if (matches and checkForTile) or (!matches and !checkForTile):
			found.append(candidate)
	return found


func cleanUpTile(parameters) -> void:
	var visited := {}
	for x in chunkSize.x:
		for y in chunkSize.y:
			var start := Vector2i(x, y)
			if visited.has(start) or int(chunk.tiles.get(start, -1)) != parameters.fromTile:
				continue
			var area := []
			var pending := [start]
			visited[start] = true
			while !pending.is_empty():
				var tile: Vector2i = pending.pop_back()
				area.append(tile)
				for adjacentTile in _checkAdjacentTilesForTile(tile, [parameters.fromTile]):
					if visited.has(adjacentTile):
						continue
					visited[adjacentTile] = true
					pending.append(adjacentTile)
			if area.size() < parameters.areaSize:
				for tilePosition in area:
					chunk.tiles[tilePosition] = parameters.toTile






