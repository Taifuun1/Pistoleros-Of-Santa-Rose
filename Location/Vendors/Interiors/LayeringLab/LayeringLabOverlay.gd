extends Node2D

## Inspection overlay for the layering lab room. Draws the sort keys the room
## actually uses, the fixture anchors and their art offsets, the tile collision
## footprints and the sampled walkable floor. F1 cycles:
##   0 = off, 1 = sort keys + anchors, 2 = 1 + collision + walkable floor.

const KEY_COLOR := Color(1.0, 0.25, 0.85, 0.9)
const ANCHOR_COLOR := Color(0.2, 0.95, 1.0, 0.95)
const LINK_COLOR := Color(0.2, 0.95, 1.0, 0.35)
const COLLISION_COLOR := Color(1.0, 0.85, 0.1, 0.8)
const WALKABLE_COLOR := Color(0.25, 0.9, 0.35, 0.55)
const MARKER_COLOR := Color(1.0, 1.0, 1.0, 0.9)

var mode := 1

var _tiles: Array = []
var _polys: Array = []
var _anchors: Array = []
var _markers: Array = []
var _walkable: Array = []
var _font: Font = null


func _ready() -> void:
	z_index = 100
	_font = ThemeDB.fallback_font
	var room := get_parent()
	for child in room.get_children():
		if !(child is TileMapLayer):
			continue
		var layer := child as TileMapLayer
		for cell in layer.get_used_cells():
			var data: TileData = layer.get_cell_tile_data(cell)
			if data == null:
				continue
			var center: Vector2 = layer.map_to_local(cell)
			var source := layer.tile_set.get_source(layer.get_cell_source_id(cell)) as TileSetAtlasSource
			var region := Vector2(source.texture_region_size)
			var origin: Vector2 = center - Vector2(data.texture_origin) - region * 0.5
			if layer.z_index >= 0:
				_tiles.append({"center": center, "key": center.y + data.y_sort_origin + layer.y_sort_origin, "rect": Rect2(origin, region)})
			for pi in data.get_collision_polygons_count(0):
				var world := PackedVector2Array()
				for pt in data.get_collision_polygon_points(0, pi):
					world.append(center + pt)
				_polys.append(world)
			if layer.z_index < 0:
				_sample_floor(center)
	var props := room.get_node_or_null("Props")
	if props != null:
		for anchor in props.get_children():
			if !(anchor is Node2D):
				continue
			var arts: Array = []
			for sprite in anchor.get_children():
				if sprite is Sprite2D:
					arts.append((anchor as Node2D).position + (sprite as Sprite2D).position)
			_anchors.append({"name": str(anchor.name), "pos": (anchor as Node2D).position, "arts": arts})
	for marker_name in ["PlayerSpawn", "ExitMarker"]:
		var marker := room.get_node_or_null(marker_name) as Node2D
		if marker != null:
			_markers.append({"name": marker_name, "pos": marker.position})


func _sample_floor(center: Vector2) -> void:
	for dx in range(-12, 13, 3):
		for dy in range(-6, 7, 3):
			if absf(dx) / 12.0 + absf(dy) / 6.0 > 1.0:
				continue
			var point: Vector2 = center + Vector2(dx, dy)
			if !_blocked(point):
				_walkable.append(point)


func _blocked(point: Vector2) -> bool:
	for poly in _polys:
		if _in_poly(point, poly):
			return true
		for i in poly.size():
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[(i + 1) % poly.size()]
			var ab: Vector2 = b - a
			var t := clampf((point - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
			if point.distance_to(a + ab * t) < 5.0:
				return true
	return false


func _in_poly(point: Vector2, poly: PackedVector2Array) -> bool:
	var inside := false
	var j := poly.size() - 1
	for i in poly.size():
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[j]
		if ((a.y > point.y) != (b.y > point.y)) and point.x < (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x:
			inside = not inside
		j = i
	return inside


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and !event.echo and event.physical_keycode == KEY_F1:
		mode = (mode + 1) % 3


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if mode == 0:
		return
	if mode >= 2:
		for point in _walkable:
			draw_rect(Rect2(point - Vector2(0.5, 0.5), Vector2.ONE), WALKABLE_COLOR)
		for poly in _polys:
			var closed: PackedVector2Array = poly.duplicate()
			closed.append(poly[0])
			draw_polyline(closed, COLLISION_COLOR, 0.5, true)
	for tile in _tiles:
		var center: Vector2 = tile["center"]
		var key: float = tile["key"]
		draw_line(Vector2(center.x - 7, key), Vector2(center.x + 7, key), KEY_COLOR, 0.5, true)
		draw_rect(tile["rect"] as Rect2, Color(1.0, 0.25, 0.85, 0.18), false, 0.5)
	for anchor in _anchors:
		var pos: Vector2 = anchor["pos"]
		draw_line(pos + Vector2(-4, 0), pos + Vector2(4, 0), ANCHOR_COLOR, 0.75, true)
		draw_line(pos + Vector2(0, -4), pos + Vector2(0, 4), ANCHOR_COLOR, 0.75, true)
		for art in anchor["arts"]:
			draw_line(pos, art as Vector2, LINK_COLOR, 0.5, true)
		if _font != null:
			draw_string(_font, pos + Vector2(4, -3), "%s k=%d" % [anchor["name"], int(pos.y)], HORIZONTAL_ALIGNMENT_LEFT, -1, 6, ANCHOR_COLOR)
	for marker in _markers:
		draw_arc(marker["pos"] as Vector2, 3.0, 0.0, TAU, 12, MARKER_COLOR, 0.75, true)
		if _font != null:
			draw_string(_font, (marker["pos"] as Vector2) + Vector2(4, 3), marker["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 6, MARKER_COLOR)
	_draw_legend()


func _draw_legend() -> void:
	if _font == null:
		return
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return
	var top_left: Vector2 = camera.global_position - get_viewport_rect().size / (2.0 * camera.zoom) + Vector2(4, 4)
	var lines := [
		"F1 overlay: %d (0 off, 1 keys, 2 keys+collision)" % mode,
		"magenta ticks = tile sort keys | cyan cross = fixture anchor",
		"walk: WASD/arrows. Higher sort key = drawn in front.",
	]
	for i in lines.size():
		draw_string(_font, top_left + Vector2(0, 7 * i), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color.WHITE)
