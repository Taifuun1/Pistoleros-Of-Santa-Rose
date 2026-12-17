class_name LocationOverviewDecorativeBackground
extends Control

## Subdued, non-interactive map decoration for the generated-Location overview
## (Docs/System Design/Iterative/Generated Location Polish.md §11.4).
##
## Decoration is a fixed seeded field derived only from the session id. It never
## reads chunk topology, discovery, generated records or the generation RNG.

const GRASS_TEXTURE := preload("res://Assets/Tilesets/Grass Lands/GrassLands.png")
const TREE_TEXTURES := [
	preload("res://Assets/Outdoor Objects/Oak1.png"),
	preload("res://Assets/Outdoor Objects/Oak2.png"),
	preload("res://Assets/Outdoor Objects/Pine1.png"),
	preload("res://Assets/Outdoor Objects/Pine2.png"),
]
## Ground row of the 24x48 isometric atlas.
const GRASS_REGION_SIZE := Vector2(24, 48)
const GRASS_ATLAS_ROW := 0
## Fixed world-space grid independent of any Location layout.
const GRASS_WORLD_SIZE := Vector2(96, 84)
const TREE_FIELD_MIN := Vector2i(-8, -8)
const TREE_FIELD_MAX := Vector2i(24, 24)
const TREE_CHANCE := 0.34
const TREE_SCREEN_SIZE := Vector2(18, 38)
const BASE_COLOR := Color(0.15, 0.19, 0.12, 0.58)
const GRASS_MODULATE := Color(0.58, 0.68, 0.45, 0.16)
const TREE_MODULATE := Color(0.58, 0.68, 0.55, 0.48)

var graph = null
var instanceId := ""
## Fixed seeded entries: { "position": Vector2, "texture": int }.
var treeEntries: Array[Dictionary] = []
var regenerateCount := 0
var lastVisibleTreeCount := 0
var lastGrassTileCount := 0

var _connectedGraph = null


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
		queue_redraw()
		return
	if sessionInstanceId != instanceId or treeEntries.is_empty():
		rebuildDecoration(sessionInstanceId)
	else:
		queue_redraw()


## Regenerates only for a session change; discovery and layout never participate.
func rebuildDecoration(sessionInstanceId: String) -> void:
	instanceId = sessionInstanceId
	treeEntries = []
	regenerateCount += 1
	if !instanceId.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(["location-overview-decoration", instanceId])
		for gy in range(TREE_FIELD_MIN.y, TREE_FIELD_MAX.y):
			for gx in range(TREE_FIELD_MIN.x, TREE_FIELD_MAX.x):
				if rng.randf() > TREE_CHANCE:
					continue
				var basePosition := Vector2(gx, gy) * GRASS_WORLD_SIZE
				var treePosition := basePosition + Vector2(
					rng.randf_range(8.0, GRASS_WORLD_SIZE.x - 8.0),
					rng.randf_range(8.0, GRASS_WORLD_SIZE.y - 8.0)
				)
				treeEntries.append({
					"position": treePosition,
					"texture": rng.randi() % TREE_TEXTURES.size(),
				})
		# A sparse field can remain empty at the entry-only scale; this fixed
		# near-origin accent keeps the first view decorated without topology.
		treeEntries.append({
			"position": Vector2(rng.randf_range(-30.0, 30.0), rng.randf_range(-20.0, 20.0)),
			"texture": rng.randi() % TREE_TEXTURES.size(),
		})
	queue_redraw()


## Stable canonical tree-field snapshot used by reopen/restart fixtures.
func decorationSnapshot() -> Array:
	var parts := []
	for entry in treeEntries:
		var position: Vector2 = entry.position
		parts.append("%s,%s|%d" % [
			String.num(position.x, 6), String.num(position.y, 6), int(entry.texture),
		])
	parts.sort()
	return parts


func visibleTreeCount() -> int:
	if graph == null or !is_instance_valid(graph) or graph.zoom <= 0.0:
		return 0
	var viewRect := Rect2(Vector2.ZERO, size)
	var count := 0
	for entry in treeEntries:
		if viewRect.intersects(_treeRect(entry)):
			count += 1
	return count


func _onViewChanged() -> void:
	queue_redraw()


func _draw() -> void:
	lastVisibleTreeCount = 0
	lastGrassTileCount = 0
	if graph == null or !is_instance_valid(graph) or graph.zoom <= 0.0:
		return
	draw_rect(Rect2(Vector2.ZERO, size), BASE_COLOR)
	var zoom: float = graph.zoom
	var halfWorld := size / (2.0 * zoom)
	var minimum: Vector2 = graph.panWorld - halfWorld - GRASS_WORLD_SIZE
	var maximum: Vector2 = graph.panWorld + halfWorld + GRASS_WORLD_SIZE
	var firstX := floori(minimum.x / GRASS_WORLD_SIZE.x)
	var lastX := ceili(maximum.x / GRASS_WORLD_SIZE.x)
	var firstY := floori(minimum.y / GRASS_WORLD_SIZE.y)
	var lastY := ceili(maximum.y / GRASS_WORLD_SIZE.y)
	var viewRect := Rect2(Vector2.ZERO, size)
	for gy in range(firstY, lastY + 1):
		for gx in range(firstX, lastX + 1):
			var screenPosition := _viewPosition(Vector2(gx, gy) * GRASS_WORLD_SIZE)
			var destination := Rect2(screenPosition, GRASS_WORLD_SIZE * zoom)
			if !viewRect.intersects(destination):
				continue
			var atlasX := posmod(gx * 7 + gy * 11, 6) * int(GRASS_REGION_SIZE.x)
			var region := Rect2(atlasX, GRASS_ATLAS_ROW * GRASS_REGION_SIZE.y, GRASS_REGION_SIZE.x, GRASS_REGION_SIZE.y)
			draw_texture_rect_region(GRASS_TEXTURE, destination, region, GRASS_MODULATE)
			lastGrassTileCount += 1
	for entry in treeEntries:
		var treeRect := _treeRect(entry)
		if !viewRect.intersects(treeRect):
			continue
		draw_texture_rect(TREE_TEXTURES[int(entry.texture)], treeRect, false, TREE_MODULATE)
		lastVisibleTreeCount += 1


func _treeRect(entry: Dictionary) -> Rect2:
	var position: Vector2 = entry.position
	var screenPosition := _viewPosition(position)
	return Rect2(screenPosition - Vector2(TREE_SCREEN_SIZE.x * 0.5, TREE_SCREEN_SIZE.y), TREE_SCREEN_SIZE)


func _viewPosition(worldPosition: Vector2) -> Vector2:
	return size * 0.5 + (worldPosition - graph.panWorld) * graph.zoom
