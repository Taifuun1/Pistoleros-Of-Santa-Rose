extends SceneTree

## Applies the interior-layering audit to existing vendor rooms.
##
## Report only (prints every prop whose sort anchor should move):
##   godot --headless --script res://Tools/InteriorLayeringFix.gd
## Apply the fixes:
##   godot --headless --script res://Tools/InteriorLayeringFix.gd -- --write
##
## Mounted props are anchored to the front-most tile art they overlap, so they
## draw over their backing and behind a player standing in front of it. Art is
## preserved exactly: only position.y and offset.y change, by inverse amounts.
## PlayerSpawn is moved off the exit/vendor activation diamonds when it starts
## inside them, choosing the closest walkable floor cell that is clear of both.

const ROOMS := {
	"res://Location/Vendors/Interiors/LazyspringsGeneralStore.tscn": {
		"mode": "auto", "delta": 1.0, "explicit": [], "markers": true,
	},
	"res://Location/Vendors/Interiors/LazyspringsGunstore.tscn": {
		"mode": "auto", "delta": 0.0, "explicit": [], "markers": true,
	},
	"res://Location/Vendors/Interiors/LazyspringsOutfitter.tscn": {
		"mode": "explicit", "delta": 0.0, "explicit": ["Sprite2D20", "Sprite2D21", "Sprite2D34"], "markers": true,
	},
	"res://Location/Vendors/Interiors/Template/InteriorTemplate.tscn": {
		"mode": "explicit", "delta": 0.0, "explicit": [], "markers": false,
	},
	"res://Location/Vendors/Interiors/LazyspringsNewspaper.tscn": {
		"mode": "explicit", "delta": 0.0, "explicit": [], "markers": false,
	},
	"res://Location/Vendors/Interiors/LazyspringsNewspaper2.tscn": {
		"mode": "explicit", "delta": 0.0, "explicit": [], "markers": false,
	},
}

var _images := {}
var _tiles: Array = []
var _polys: Array = []
var _floor_centers: Array = []
var _walk_points: Array = []
var _player_px := {}


func _init() -> void:
	call_deferred("_run")


func _build_walk_points() -> void:
	_walk_points = []
	for center in _floor_centers:
		for dx in range(-12, 13, 3):
			for dy in range(-6, 7, 3):
				if absf(dx) / 12.0 + absf(dy) / 6.0 > 1.0:
					continue
				var point: Vector2 = (center as Vector2) + Vector2(dx, dy)
				if !_blocked(point):
					_walk_points.append(point)


func _player_pixels() -> Dictionary:
	if !_player_px.is_empty():
		return _player_px
	var img := _image("res://Assets/Characters/Named People/Walker Langley/WalkerLangleyIdle.png")
	for py in 40:
		for px in 40:
			if img.get_pixel(px, py).a > 0.02:
				_player_px[Vector2i(px - 20, py - 35)] = true
	return _player_px


func _clips_player(anchor: float, support_key: float, pixels: Dictionary, bbox: Rect2) -> int:
	_last_clip_samples = []
	## Samples where the prop draws over the player although its support tile
	## sorts behind the player. Samples where a nearer tile already covers both
	## the prop and the player are skipped: that is intended occlusion, not clipping.
	var player := _player_pixels()
	var count := 0
	for point in _walk_points:
		if (point as Vector2).y >= anchor - 0.001 or support_key >= (point as Vector2).y - 0.001:
			continue
		if !bbox.grow(1.0).intersects(Rect2((point as Vector2) + Vector2(-20, -35), Vector2(40, 40))):
			continue
		var hit := false
		for pv in pixels:
			if player.has((pv as Vector2i) - Vector2i(point as Vector2)):
				hit = true
				break
		if !hit:
			continue
		var player_at_point := {}
		for off in player:
			player_at_point[Vector2i(point as Vector2) + (off as Vector2i)] = true
		var hidden_by_fixture := false
		for tile in _tiles:
			if (tile["key"] as float) <= (point as Vector2).y:
				continue
			if _overlap(tile, pixels) > 0 and _overlap(tile, player_at_point) > 0:
				hidden_by_fixture = true
				break
		if hidden_by_fixture:
			continue
		count += 1
		if _last_clip_samples.size() < 4:
			_last_clip_samples.append(point)
		if count >= 8:
			break
	return count


var _last_clip_samples: Array = []


func _bbox_of(pixels: Dictionary) -> Rect2:
	var minp := Vector2(99999, 99999)
	var maxp := Vector2(-99999, -99999)
	for pv in pixels:
		minp = Vector2(minf(minp.x, (pv as Vector2i).x), minf(minp.y, (pv as Vector2i).y))
		maxp = Vector2(maxf(maxp.x, (pv as Vector2i).x), maxf(maxp.y, (pv as Vector2i).y))
	return Rect2(minp, maxp - minp + Vector2.ONE)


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


func _outside_diamond(point: Vector2, center: Vector2) -> bool:
	## VendorExit/VendorActor activation diamond is 24x12; expand by the player
	## collision radius so a spawn cannot overlap it either.
	return absf(point.x - center.x) / 17.0 + absf(point.y - center.y) / 11.0 > 1.0


func _sprite_pixels(sprite: Sprite2D) -> Dictionary:
	var pixels := {}
	var img := _image(sprite.texture.resource_path)
	var tex_size := Vector2(img.get_size())
	var sprite_scale := sprite.global_scale
	var scaled := tex_size * sprite_scale
	var center: Vector2 = sprite.global_position + sprite.offset * sprite_scale
	var origin := center - scaled * 0.5
	for wy in range(int(origin.y), int(origin.y + scaled.y)):
		for wx in range(int(origin.x), int(origin.x + scaled.x)):
			var local := (Vector2(wx, wy) + Vector2(0.5, 0.5) - origin) / sprite_scale
			if local.x < 0.0 or local.y < 0.0 or local.x >= tex_size.x or local.y >= tex_size.y:
				continue
			var ux := int(local.x)
			if sprite.flip_h:
				ux = int(tex_size.x) - 1 - ux
			if img.get_pixel(ux, int(local.y)).a > 0.02:
				pixels[Vector2i(wx, wy)] = true
	return pixels


func _overlap(tile: Dictionary, pixels: Dictionary) -> int:
	var count := 0
	var size: Vector2 = tile["size"]
	var origin: Vector2 = tile["origin"]
	var atlas: Vector2 = tile["atlas"]
	var img: Image = tile["img"]
	for pv in pixels:
		var local: Vector2 = (pv as Vector2) + Vector2(0.5, 0.5) - origin
		if local.x < 0.0 or local.y < 0.0 or local.x >= size.x or local.y >= size.y:
			continue
		if img.get_pixel(int(atlas.x * size.x + local.x), int(atlas.y * size.y + local.y)).a > 0.02:
			count += 1
	return count


func _backing(pixels: Dictionary) -> Dictionary:
	var best := {}
	for tile in _tiles:
		if _overlap(tile, pixels) < 3:
			continue
		if best.is_empty() or (tile["key"] as float) > (best["key"] as float):
			best = tile
	return best


func _floor_key(base: Vector2) -> float:
	var best := INF
	for center in _floor_centers:
		var c := center as Vector2
		if absf(base.x - c.x) / 12.0 + absf(base.y - c.y) / 6.0 <= 1.0:
			best = minf(best, c.y)
	if best == INF:
		for center in _floor_centers:
			best = minf(best, (center as Vector2).y)
	return best


func _tile_key(layer: TileMapLayer, cell: Vector2i) -> float:
	var data := layer.get_cell_tile_data(cell)
	return layer.map_to_local(cell).y + (data.y_sort_origin if data != null else 0.0) + layer.y_sort_origin


func _fmt(value: float) -> String:
	if absf(value - roundf(value)) < 0.0001:
		return str(int(roundf(value)))
	var text := "%.4f" % value
	while text.ends_with("0"):
		text = text.left(text.length() - 1)
	if text.ends_with("."):
		text = text.left(text.length() - 1)
	return text


func _block_bounds(text: String, node_name: String) -> Vector2i:
	var marker := "[node name=\"%s\" " % node_name
	var start := text.find(marker)
	if start == -1:
		return Vector2i(-1, -1)
	var end := text.find("[node", start + marker.length())
	if end == -1:
		end = text.length()
	return Vector2i(start, end)


func _set_y(block: String, property: String, new_y: float) -> String:
	## Rewrites only the Y component, keeping the property's own X untouched.
	var prefix := property + " = Vector2("
	var open := block.find(prefix)
	if open == -1:
		return block
	var close := block.find(")", open)
	var inside := block.substr(open + prefix.length(), close - open - prefix.length())
	var x_text := inside.get_slice(",", 0).strip_edges()
	var updated := prefix + x_text + ", " + _fmt(new_y) + ")"
	return block.substr(0, open) + updated + block.substr(close + 1)


func _edit_sprite(text: String, sprite_name: String, new_anchor: float, new_offset: float) -> String:
	var bounds := _block_bounds(text, sprite_name)
	if bounds.x == -1:
		push_error("node not found: " + sprite_name)
		return text
	var block := text.substr(bounds.x, bounds.y - bounds.x)
	var updated := _set_y(block, "position", new_anchor)
	updated = _set_y(updated, "offset", new_offset)
	return text.substr(0, bounds.x) + updated + text.substr(bounds.y)


func _edit_marker(text: String, marker_name: String, point: Vector2) -> String:
	var bounds := _block_bounds(text, marker_name)
	if bounds.x == -1:
		return text
	var block := text.substr(bounds.x, bounds.y - bounds.x)
	var prefix := "position = Vector2("
	var open := block.find(prefix)
	if open == -1:
		return text
	var close := block.find(")", open)
	var updated := prefix + _fmt(point.x) + ", " + _fmt(point.y) + ")"
	var updated_block := block.substr(0, open) + updated + block.substr(close + 1)
	return text.substr(0, bounds.x) + updated_block + text.substr(bounds.y)


func _fix_markers(scene: Node, text: String, room_path: String) -> Array:
	var spawn := scene.get_node_or_null("PlayerSpawn") as Marker2D
	var exit_marker := scene.get_node_or_null("ExitMarker") as Marker2D
	if spawn == null or exit_marker == null:
		return [text, false]
	var vendor_center := Vector2(99999, 99999)
	var vendor := scene.get_node_or_null("VendorActor")
	if vendor != null:
		vendor_center = (vendor as Node2D).position + (vendor.get("interactionOffset") as Vector2)
	var needs := _blocked(spawn.position) or !_outside_diamond(spawn.position, exit_marker.position) or !_outside_diamond(spawn.position, vendor_center)
	if !needs:
		return [text, false]
	var best := Vector2.ZERO
	var best_distance := INF
	for center in _floor_centers:
		var c := center as Vector2
		if _blocked(c) or !_outside_diamond(c, exit_marker.position) or !_outside_diamond(c, vendor_center):
			continue
		var distance := c.distance_to(exit_marker.position)
		if distance < 20.0:
			continue
		if distance < best_distance:
			best_distance = distance
			best = c
	if best_distance == INF:
		# Fall back to the closest cell that is merely clear of both diamonds.
		for center in _floor_centers:
			var c := center as Vector2
			if _blocked(c) or !_outside_diamond(c, exit_marker.position) or !_outside_diamond(c, vendor_center):
				continue
			var distance := c.distance_to(exit_marker.position)
			if distance < best_distance:
				best_distance = distance
				best = c
	if best_distance == INF:
		push_error("no safe spawn cell found for " + room_path)
		return [text, false]
	print("SPAWN ", room_path.get_file(), " ", spawn.position, " -> ", best, " (exit and vendor activation clear)")
	return [_edit_marker(text, "PlayerSpawn", best), true]


func _run() -> void:
	var write := OS.get_cmdline_user_args().has("--write")
	var audit := OS.get_cmdline_user_args().has("--audit")
	for room_path in ROOMS:
		var cfg: Dictionary = ROOMS[room_path]
		var scene: Node = load(room_path).instantiate()
		root.add_child(scene)
		await process_frame
		_gather_geometry(scene)
		_build_walk_points()
		if audit:
			var props := scene.get_node_or_null("Props") as Node2D
			var total := 0
			var offenders: Array = []
			var fixture_errors: Array = []
			var fixture_count := 0
			var sprite_count := 0
			if props != null:
				for anchor in props.get_children():
					if anchor is InteriorFixture:
						fixture_count += 1
						var support_key: float = anchor.position.y
						var layer := scene.get_node_or_null(anchor.supportLayer) as TileMapLayer
						var data: TileData = layer.get_cell_tile_data(anchor.supportCell) if layer != null else null
						if anchor.supportStatus != "ok" or data == null:
							fixture_errors.append("%s(status=%s support=%s:%s)" % [anchor.name, anchor.supportStatus, anchor.supportLayer, str(anchor.supportCell)])
						else:
							support_key = _tile_key(layer, anchor.supportCell)
							var expected := support_key - (1.0 if anchor.behindSupport else 0.0)
							if !is_equal_approx(anchor.position.y, expected):
								fixture_errors.append("%s(anchor=%.2f expected=%.2f)" % [anchor.name, anchor.position.y, expected])
						for child in anchor.get_children():
							if !(child is Sprite2D):
								continue
							var sprite := child as Sprite2D
							sprite_count += 1
							var pixels := _sprite_pixels(sprite)
							var clips := _clips_player(anchor.global_position.y, support_key, pixels, _bbox_of(pixels))
							if clips > 0:
								total += clips
								offenders.append("%s/%s(%d, support=%s k=%.0f anchor=%.1f at=%s)" % [anchor.name, sprite.name, clips, str(anchor.supportCell), support_key, anchor.global_position.y, str(_last_clip_samples)])
					elif anchor is Sprite2D:
						var sprite := anchor as Sprite2D
						sprite_count += 1
						var pixels := _sprite_pixels(sprite)
						var support := _backing(pixels)
						var support_key: float = support["key"] if !support.is_empty() else sprite.global_position.y
						var clips := _clips_player(sprite.global_position.y, support_key, pixels, _bbox_of(pixels))
						if clips > 0:
							total += clips
							offenders.append("%s(%d, support=%s k=%.0f anchor=%.1f at=%s)" % [sprite.name, clips, str(support.get("cell", "floor")), support_key, sprite.global_position.y, str(_last_clip_samples)])
			print("AUDIT ", room_path.get_file(), " fixtures=", fixture_count, " sprites=", sprite_count, " clipping_samples=", total, " fixture_errors=", fixture_errors, " offenders=", offenders)
			scene.queue_free()
			await process_frame
			continue
		var text := FileAccess.get_file_as_string(room_path)
		var changes := 0
		var props := scene.get_node_or_null("Props") as Node2D
		if props != null:
			for child in props.get_children():
				if !(child is Sprite2D):
					continue
				var sprite := child as Sprite2D
				if cfg["mode"] == "explicit" and !(cfg["explicit"] as Array).has(str(sprite.name)):
					continue
				var pixels := _sprite_pixels(sprite)
				var support := _backing(pixels)
				var new_anchor := 0.0
				if support.is_empty():
					var base: Vector2 = sprite.position + sprite.offset * sprite.scale + Vector2(0, sprite.texture.get_height() * sprite.scale.y * 0.5)
					new_anchor = _floor_key(base) + float(cfg["delta"])
				else:
					new_anchor = (support["key"] as float) + float(cfg["delta"])
				var old_anchor := sprite.position.y
				if is_equal_approx(old_anchor, new_anchor):
					continue
				var covered := 0
				for tile in _tiles:
					if (tile["key"] as float) > old_anchor + 0.001:
						covered += _overlap(tile, pixels)
				var support_key: float = support["key"] if !support.is_empty() else new_anchor
				var clips := _clips_player(old_anchor, support_key, pixels, _bbox_of(pixels)) if cfg["mode"] == "auto" else 0
				var needs: bool = cfg["mode"] == "explicit" or covered > 0 or clips > 0
				if !needs:
					continue
				var scale_y := sprite.scale.y
				var visual_y := old_anchor + sprite.offset.y * scale_y
				var new_offset := (visual_y - new_anchor) / scale_y
				text = _edit_sprite(text, str(sprite.name), new_anchor, new_offset)
				changes += 1
				print("FIX ", room_path.get_file(), " ", sprite.name, " anchor=", _fmt(old_anchor), " -> ", _fmt(new_anchor), " covered=", covered, " clips=", clips)
		var markers_changed := false
		if cfg["markers"]:
			var result := _fix_markers(scene, text, room_path)
			text = result[0]
			markers_changed = result[1]
		if (changes > 0 or markers_changed) and write:
			var file := FileAccess.open(room_path, FileAccess.WRITE)
			file.store_string(text)
			file.close()
			print("WROTE ", room_path)
		elif changes > 0 or markers_changed:
			print("PLANNED ", room_path, " sprite fixes=", changes, " marker fix=", markers_changed)
		scene.queue_free()
		await process_frame
	print("DONE write=", write)
	quit()


func _gather_geometry(scene: Node) -> void:
	_tiles = []
	_polys = []
	_floor_centers = []
	for child in scene.get_children():
		if !(child is TileMapLayer):
			continue
		var layer := child as TileMapLayer
		for cell in layer.get_used_cells():
			var data := layer.get_cell_tile_data(cell)
			if data == null:
				continue
			var center: Vector2 = layer.map_to_local(cell)
			if layer.z_index < 0:
				_floor_centers.append(center)
				continue
			var source := layer.tile_set.get_source(layer.get_cell_source_id(cell)) as TileSetAtlasSource
			var region := Vector2(source.texture_region_size)
			_tiles.append({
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
