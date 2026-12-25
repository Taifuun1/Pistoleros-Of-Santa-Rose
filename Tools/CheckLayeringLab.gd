extends SceneTree

## Validates the layering lab room:
##   godot --headless --script res://Tools/CheckLayeringLab.gd
## Checks that every fixture anchor still sits on its support tile's sort key
## (or one pixel behind it for behind-mounted props), and that no prop draws
## over the player at a position where that prop's support tile is behind the
## player. Also reports tile-art coverage per prop so intentional overlaps
## (clothes behind rack bars) can be told apart from accidental ones.

const LAB := "res://Location/Vendors/Interiors/LayeringLab/LayeringLab.tscn"
const PLAYER_IDLE := "res://Assets/Characters/Named People/Walker Langley/WalkerLangleyIdle.png"

var _images := {}
var _polys: Array = []
var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _image(path: String) -> Image:
	if !_images.has(path):
		_images[path] = Image.load_from_file(ProjectSettings.globalize_path(path))
	return _images[path]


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


func _sprite_pixels(anchor: Node2D, sprite: Sprite2D) -> Dictionary:
	## World-space opaque pixels of one prop sprite, honouring scale and flip_h.
	var pixels := {}
	var img := _image(sprite.texture.resource_path)
	var tex_size := Vector2(img.get_size())
	var scaled: Vector2 = tex_size * sprite.scale
	var center: Vector2 = anchor.position + sprite.position + sprite.offset * sprite.scale
	var origin: Vector2 = center - scaled * 0.5
	for wy in range(int(origin.y), int(origin.y + scaled.y)):
		for wx in range(int(origin.x), int(origin.x + scaled.x)):
			var local := (Vector2(wx, wy) + Vector2(0.5, 0.5) - origin) / sprite.scale
			if local.x < 0.0 or local.y < 0.0 or local.x >= tex_size.x or local.y >= tex_size.y:
				continue
			var ux := int(local.x)
			if sprite.flip_h:
				ux = int(tex_size.x) - 1 - ux
			if img.get_pixel(ux, int(local.y)).a > 0.02:
				pixels[Vector2i(wx, wy)] = true
	return pixels


func _run() -> void:
	var lab: Node = load(LAB).instantiate()
	root.add_child(lab)
	await process_frame
	var props := lab.get_node("Props") as Node2D
	var layers := {}
	for child in lab.get_children():
		if child is TileMapLayer:
			layers[str(child.name)] = child
	var tiles: Array = []
	var floor_centers: Array = []
	for layer_name in layers:
		var layer := layers[layer_name] as TileMapLayer
		for cell in layer.get_used_cells():
			var data: TileData = layer.get_cell_tile_data(cell)
			if data == null:
				continue
			var center: Vector2 = layer.map_to_local(cell)
			if layer.z_index < 0:
				floor_centers.append(center)
				continue
			var source := layer.tile_set.get_source(layer.get_cell_source_id(cell)) as TileSetAtlasSource
			var region := Vector2(source.texture_region_size)
			tiles.append({
				"tex": source.texture.resource_path.get_file(), "cell": cell,
				"img": _image(source.texture.resource_path), "atlas": layer.get_cell_atlas_coords(cell),
				"size": region, "origin": center - Vector2(data.texture_origin) - region * 0.5,
				"key": center.y + data.y_sort_origin + layer.y_sort_origin,
			})
			for pi in data.get_collision_polygons_count(0):
				var world := PackedVector2Array()
				for pt in data.get_collision_polygon_points(0, pi):
					world.append(center + pt)
				_polys.append(world)

	var anchors: Array = []
	for anchor in props.get_children():
		if !(anchor is Node2D):
			continue
		var layer_name: String = anchor.get_meta("supportLayer", "")
		var cell: Vector2i = anchor.get_meta("supportCell", Vector2i.ZERO)
		var behind: bool = anchor.get_meta("behindSupport", false)
		if !layers.has(layer_name):
			_fail("anchor %s has no valid support layer" % anchor.name)
			continue
		var layer := layers[layer_name] as TileMapLayer
		var data: TileData = layer.get_cell_tile_data(cell)
		if data == null:
			_fail("anchor %s support tile %s is missing" % [anchor.name, str(cell)])
			continue
		var center: Vector2 = layer.map_to_local(cell)
		var support_key: float = center.y + data.y_sort_origin + layer.y_sort_origin
		var expected: float = support_key - (1.0 if behind else 0.0)
		if absf(anchor.position.y - expected) > 0.001:
			_fail("anchor %s y=%.2f, expected %.2f from %s %s" % [anchor.name, anchor.position.y, expected, layer_name, str(cell)])
		var pixels := {}
		var arts := 0
		for sprite in anchor.get_children():
			if !(sprite is Sprite2D):
				continue
			if sprite.texture == null:
				_fail("anchor %s has a sprite without a texture" % anchor.name)
				continue
			arts += 1
			for pv in _sprite_pixels(anchor, sprite):
				pixels[pv] = true
		if arts == 0:
			_fail("anchor %s has no prop sprites" % anchor.name)
		var minp := Vector2(99999, 99999)
		var maxp := Vector2(-99999, -99999)
		for pv in pixels:
			minp = Vector2(minf(minp.x, (pv as Vector2i).x), minf(minp.y, (pv as Vector2i).y))
			maxp = Vector2(maxf(maxp.x, (pv as Vector2i).x), maxf(maxp.y, (pv as Vector2i).y))
		anchors.append({"name": str(anchor.name), "node": anchor, "key": support_key, "behind": behind, "pixels": pixels, "bbox": Rect2(minp, maxp - minp + Vector2.ONE)})
	print("ANCHORS checked=", anchors.size())
	_run_player_check(lab, anchors, floor_centers)
	_report_coverage(anchors, tiles)
	print("FAILURES=", _failures)
	lab.queue_free()
	quit(1 if _failures > 0 else 0)


func _run_player_check(lab: Node, anchors: Array, floor_centers: Array) -> void:
	var player_img := _image(PLAYER_IDLE)
	var player_px := {}
	for py in 40:
		for px in 40:
			if player_img.get_pixel(px, py).a > 0.02:
				player_px[Vector2i(px - 20, py - 35)] = true
	var samples := 0
	var overlaps := 0
	for center in floor_centers:
		for dx in range(-12, 13, 2):
			for dy in range(-6, 7, 2):
				if absf(dx) / 12.0 + absf(dy) / 6.0 > 1.0:
					continue
				var point: Vector2 = (center as Vector2) + Vector2(dx, dy)
				if _blocked(point):
					continue
				samples += 1
				for anchor in anchors:
					var node := anchor["node"] as Node2D
					if node.position.y <= point.y:
						continue
					if (anchor["key"] as float) >= point.y - 0.001:
						continue
					var bbox: Rect2 = anchor["bbox"]
					if !bbox.grow(0.5).intersects(Rect2(point + Vector2(-20, -35), Vector2(40, 40))):
						continue
					var hit := false
					for pv in (anchor["pixels"] as Dictionary):
						if player_px.has((pv as Vector2i) - Vector2i(point)):
							hit = true
							break
					if hit:
						overlaps += 1
						_fail("prop group %s draws over the player at %s while its support sorts at %.0f" % [anchor["name"], str(point), anchor["key"]])
	print("WALKABLE samples=", samples, " prop-over-player violations=", overlaps)


func _report_coverage(anchors: Array, tiles: Array) -> void:
	## Informational: prop pixels covered by tile art that sorts in front of the
	## prop. Expected for behind-mounted props (rack bars over jackets).
	for anchor in anchors:
		var node := anchor["node"] as Node2D
		var covered := 0
		var worst := ""
		for t in tiles:
			if (t["key"] as float) <= node.position.y + 0.001:
				continue
			var count := 0
			var size: Vector2 = t["size"]
			var origin: Vector2 = t["origin"]
			var atlas: Vector2 = t["atlas"]
			var img: Image = t["img"]
			for pv in (anchor["pixels"] as Dictionary):
				var local: Vector2 = (pv as Vector2) + Vector2(0.5, 0.5) - origin
				if local.x < 0.0 or local.y < 0.0 or local.x >= size.x or local.y >= size.y:
					continue
				if img.get_pixel(int(atlas.x * size.x + local.x), int(atlas.y * size.y + local.y)).a > 0.02:
					count += 1
			if count > covered:
				covered = count
				worst = "%s@%s k=%.0f" % [t["tex"], str(t["cell"]), t["key"]]
		print("COVER ", anchor["name"], " behind=", anchor["behind"], " pixels=", covered, " by=", worst)


func _fail(message: String) -> void:
	_failures += 1
	print("FAIL: ", message)
