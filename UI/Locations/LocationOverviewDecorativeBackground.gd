class_name LocationOverviewDecorativeBackground
extends Control

## Subdued, non-interactive map decoration for the generated-Location overview
## (Docs/System Design/Iterative/Generated Location Polish.md §11.4).
##
## The ground is an Overworld-configured TileMapLayer using the Overworld
## Grasslands source. It never reads chunk topology, discovery, generated
## records or the generation RNG.

const GROUND_SOURCE_ID := 3
const GROUND_ATLAS_TILES := [
	Vector2i(0, 0),
	Vector2i(1, 0),
	Vector2i(2, 0),
]
const TREE_ATLAS_TILES := [
	Vector2i(3, 0),
	Vector2i(4, 0),
	Vector2i(5, 0),
	Vector2i(6, 0),
	Vector2i(7, 0),
	Vector2i(8, 0),
	Vector2i(9, 0),
	Vector2i(10, 0),
	Vector2i(0, 1),
	Vector2i(1, 1),
	Vector2i(2, 1),
	Vector2i(0, 2),
	Vector2i(1, 2),
	Vector2i(2, 2),
	Vector2i(3, 2),
	Vector2i(4, 2),
	Vector2i(5, 2),
]
const TREE_TILE_PERCENT := 60
const COVERAGE_MARGIN := Vector2(64.0, 96.0)
const CELL_RETENTION := 4
const BASE_COLOR := Color(0.15, 0.19, 0.12, 0.48)

var graph = null
var instanceId := ""
var regenerateCount := 0
var lastGroundTileCount := 0
var groundTiles: TileMapLayer = null

var _connectedGraph = null
var _filledCells: Dictionary = {}


func _ready() -> void:
	groundTiles = get_node_or_null("GroundTiles") as TileMapLayer
	resized.connect(refreshGroundTiles)
	call_deferred("refreshGroundTiles")


func bind(graphControl, sessionInstanceId: String) -> void:
	if _connectedGraph != null and is_instance_valid(_connectedGraph) and _connectedGraph.has_signal("viewChanged"):
		var callback := Callable(self, "_onViewChanged")
		if _connectedGraph.is_connected("viewChanged", callback):
			_connectedGraph.disconnect("viewChanged", callback)
	graph = graphControl
	_connectedGraph = graphControl
	if _connectedGraph != null and is_instance_valid(_connectedGraph) and _connectedGraph.has_signal("viewChanged"):
		_connectedGraph.viewChanged.connect(_onViewChanged)
	if sessionInstanceId.is_empty():
		_syncGroundToView()
		return
	if sessionInstanceId != instanceId:
		rebuildDecoration(sessionInstanceId)
	else:
		_syncGroundToView()


## Regenerates only for a session change; discovery and layout never participate.
func rebuildDecoration(sessionInstanceId: String) -> void:
	instanceId = sessionInstanceId
	regenerateCount += 1
	refreshGroundTiles()


## Stable canonical tile-selection snapshot used by reopen/restart fixtures.
func decorationSnapshot() -> Array:
	var parts := []
	for y in range(-2, 3):
		for x in range(-2, 3):
			var cell := Vector2i(x, y)
			var atlas := _tileAtlasFor(instanceId, cell)
			parts.append("%d,%d|%d,%d" % [cell.x, cell.y, atlas.x, atlas.y])
	return parts


func tileAtlasFor(cell: Vector2i) -> Vector2i:
	return _tileAtlasFor(instanceId, cell)


func refreshGroundTiles() -> void:
	if groundTiles == null:
		groundTiles = get_node_or_null("GroundTiles") as TileMapLayer
	if groundTiles == null or groundTiles.tile_set == null or size.x <= 0.0 or size.y <= 0.0:
		return
	groundTiles.clear()
	_filledCells.clear()
	lastGroundTileCount = 0
	_syncGroundToView()


func _onViewChanged() -> void:
	_syncGroundToView()


func _syncGroundToView() -> void:
	if groundTiles == null or groundTiles.tile_set == null or size.x <= 0.0 or size.y <= 0.0:
		return
	var zoom := 1.0
	var pan := Vector2.ZERO
	if graph != null and is_instance_valid(graph):
		if graph.zoom > 0.0:
			zoom = graph.zoom
		pan = graph.panWorld
	groundTiles.position = size * 0.5 - pan * zoom
	var minimum := groundTiles.local_to_map(Vector2(-COVERAGE_MARGIN.x, -COVERAGE_MARGIN.y) - groundTiles.position)
	var maximum := groundTiles.local_to_map(size + COVERAGE_MARGIN - groundTiles.position)
	var needed := Rect2i(
		minimum + Vector2i(-2, -2),
		maximum - minimum + Vector2i(5, 5)
	)
	var retained := needed.grow(CELL_RETENTION)
	var erased: Array[Vector2i] = []
	for cellValue in _filledCells:
		var cell: Vector2i = cellValue
		if !retained.has_point(cell):
			erased.append(cell)
	for cell in erased:
		_filledCells.erase(cell)
		groundTiles.erase_cell(cell)
	for y in range(needed.position.y, needed.end.y):
		for x in range(needed.position.x, needed.end.x):
			var cell := Vector2i(x, y)
			if _filledCells.has(cell):
				continue
			groundTiles.set_cell(cell, GROUND_SOURCE_ID, _tileAtlasFor(instanceId, cell))
			_filledCells[cell] = true
	lastGroundTileCount = _filledCells.size()


func groundCoverageComplete() -> bool:
	if groundTiles == null or groundTiles.tile_set == null or size.x <= 0.0 or size.y <= 0.0:
		return false
	var source := groundTiles.tile_set.get_source(GROUND_SOURCE_ID) as TileSetAtlasSource
	if source == null:
		return false
	var columns := 16
	var rows := 8
	for row in range(rows + 1):
		for column in range(columns + 1):
			var point := Vector2(
				size.x * float(column) / float(columns),
				size.y * float(row) / float(rows)
			)
			var cell := groundTiles.local_to_map(point - groundTiles.position)
			if groundTiles.get_cell_source_id(cell) != GROUND_SOURCE_ID:
				return false
			if !source.has_tile(groundTiles.get_cell_atlas_coords(cell)):
				return false
	return true


func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	draw_rect(Rect2(Vector2.ZERO, size), BASE_COLOR)


static func _tileAtlasFor(sessionId: String, cell: Vector2i) -> Vector2i:
	var roll := posmod(hash(["location-overview-tile", sessionId, cell]), 100)
	if roll < TREE_TILE_PERCENT:
		var treeIndex := posmod(
			hash(["location-overview-tree", sessionId, cell]),
			TREE_ATLAS_TILES.size()
		)
		return TREE_ATLAS_TILES[treeIndex]
	var groundIndex := posmod(
		hash(["location-overview-ground", sessionId, cell]),
		GROUND_ATLAS_TILES.size()
	)
	return GROUND_ATLAS_TILES[groundIndex]
