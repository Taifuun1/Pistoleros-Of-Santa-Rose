extends SceneTree

## Builds the standalone layering lab room:
##   godot --headless --script res://Tools/BuildLayeringLab.gd
## The tile shell (floor, walls, counters, displays, gun racks, wall shelves) is
## copied read-only from LazyspringsGunstore. No existing room scene is touched.
## Every prop is mounted with the fixture-anchor rule:
##   anchor.y = support tile sort key, or key - 1 to sit behind the support art.
## Art placement lives in the child sprite's local position, so re-anchoring a
## fixture never moves the art. Open the saved scene and press F6 to walk it.

const SHELL := "res://Location/Vendors/Interiors/LazyspringsGunstore.tscn"
const OUT := "res://Location/Vendors/Interiors/LayeringLab/LayeringLab.tscn"
const PLAYER := "res://Actors/Location/PlayerLocationActor.tscn"
const VENDOR := "res://Location/Entities/Vendor/VendorActor.tscn"
const OVERLAY := "res://Location/Vendors/Interiors/LayeringLab/LayeringLabOverlay.gd"
const FIXTURE_SCRIPT := "res://Location/Entities/Interior/InteriorFixture.gd"
const EQUIP := "res://Assets/Equipment/"
const ICONS := "res://Assets/Icons/"
const WEAP := "res://Assets/Weapons/"
const SUPPLIES := "res://Assets/Supplies/"
const COMESTIBLES := "res://Assets/Comestibles/"
const TOOLS := "res://Assets/Tools/"
const POLE := "res://Assets/Indoor Objects/WoodPolePart.png"

var _root: Node2D
var _props: Node2D
var _floor: TileMapLayer
var _objects: TileMapLayer
var _fixtures: TileMapLayer
var _polys: Array = []
var _images := {}
var _tiles: Array = []
var _used_floor_cells := {}


func _init() -> void:
	call_deferred("_run")


func _own(node: Node) -> void:
	node.owner = _root


func _copy_layer(shell: Node, layer_name: String) -> TileMapLayer:
	var source := shell.get_node(layer_name) as TileMapLayer
	var layer := TileMapLayer.new()
	layer.name = layer_name
	layer.tile_set = source.tile_set
	layer.z_index = source.z_index
	layer.y_sort_enabled = source.y_sort_enabled
	layer.y_sort_origin = source.y_sort_origin
	_root.add_child(layer)
	_own(layer)
	for cell in source.get_used_cells():
		layer.set_cell(cell, source.get_cell_source_id(cell), source.get_cell_atlas_coords(cell), source.get_cell_alternative_tile(cell))
	return layer


func _source_id(set: TileSet, file: String) -> int:
	for i in set.get_source_count():
		var id := set.get_source_id(i)
		var source := set.get_source(id) as TileSetAtlasSource
		if source != null and source.texture != null and source.texture.resource_path.get_file() == file:
			return id
	push_error("tile source not found: " + file)
	return -1


func _center(layer: TileMapLayer, cell: Vector2i) -> Vector2:
	return layer.map_to_local(cell)


func _key(layer: TileMapLayer, cell: Vector2i) -> float:
	var data: TileData = layer.get_cell_tile_data(cell)
	return _center(layer, cell).y + (data.y_sort_origin if data != null else 0.0) + layer.y_sort_origin


func _mount(label: String, layer: TileMapLayer, cell: Vector2i, entries: Array, behind := false) -> void:
	## Explicit support: used for shelf boots and rack clothes, where the prop
	## must sort against its own fixture even if a rack stands in front of it.
	_anchor_at(label, _center(layer, cell).x, _key(layer, cell), str(layer.name), cell, behind, entries)


func _collect_collisions() -> void:
	for layer in [_objects, _fixtures]:
		for cell in layer.get_used_cells():
			var data: TileData = layer.get_cell_tile_data(cell)
			if data == null:
				continue
			var center := _center(layer, cell)
			for pi in data.get_collision_polygons_count(0):
				var world := PackedVector2Array()
				for pt in data.get_collision_polygon_points(0, pi):
					world.append(center + pt)
				_polys.append(world)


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


func _prop_pixels(entries: Array) -> Dictionary:
	## World-space opaque pixels of a prop group, honouring scale and flip_h.
	var pixels := {}
	for entry in entries:
		var path: String = entry[0]
		var scale_factor: float = entry[2] if entry.size() > 2 else 1.0
		var flip: bool = entry[3] if entry.size() > 3 else false
		var center: Vector2 = entry[1]
		var img := _image(path)
		var tex_size := Vector2(img.get_size())
		var scaled := tex_size * scale_factor
		var origin := center - scaled * 0.5
		for wy in range(int(origin.y), int(origin.y + scaled.y)):
			for wx in range(int(origin.x), int(origin.x + scaled.x)):
				var local := (Vector2(wx, wy) + Vector2(0.5, 0.5) - origin) / scale_factor
				if local.x < 0.0 or local.y < 0.0 or local.x >= tex_size.x or local.y >= tex_size.y:
					continue
				var ux := int(local.x)
				if flip:
					ux = int(tex_size.x) - 1 - ux
				if img.get_pixel(ux, int(local.y)).a > 0.02:
					pixels[Vector2i(wx, wy)] = true
	return pixels


func _tile_records() -> Array:
	## Object/fixture tiles with their art rect, atlas and sort key.
	if !_tiles.is_empty():
		return _tiles
	for layer in [_objects, _fixtures]:
		for cell in layer.get_used_cells():
			var data: TileData = layer.get_cell_tile_data(cell)
			if data == null:
				continue
			var source := layer.tile_set.get_source(layer.get_cell_source_id(cell)) as TileSetAtlasSource
			var region := Vector2(source.texture_region_size)
			var center := _center(layer, cell)
			_tiles.append({
				"layer": str(layer.name), "cell": cell, "tex": source.texture.resource_path.get_file(),
				"img": _image(source.texture.resource_path), "atlas": layer.get_cell_atlas_coords(cell),
				"size": region, "origin": center - Vector2(data.texture_origin) - region * 0.5,
				"key": center.y + data.y_sort_origin + layer.y_sort_origin, "center": center,
			})
	return _tiles


func _overlap_count(tile: Dictionary, pixels: Dictionary) -> int:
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
	## Front-most tile art the prop group overlaps: that is what the group must
	## sort against, so the props draw on top of their visible backing.
	var best := {}
	for tile in _tile_records():
		if _overlap_count(tile, pixels) < 3:
			continue
		if best.is_empty() or (tile["key"] as float) > (best["key"] as float):
			best = tile
	return best


func _anchor_at(label: String, x: float, key: float, layer_name: String, cell: Vector2i, behind: bool, entries: Array, auto := false) -> void:
	var anchor: Node2D = load(FIXTURE_SCRIPT).new()
	anchor.name = label
	anchor.position = Vector2(x, key - (1.0 if behind else 0.0))
	anchor.set("supportLayer", layer_name)
	anchor.set("supportCell", cell)
	anchor.set("behindSupport", behind)
	anchor.set("autoSupport", auto)
	_props.add_child(anchor)
	_own(anchor)
	for entry in entries:
		var sprite := Sprite2D.new()
		sprite.texture = load(entry[0])
		sprite.offset = Vector2.ZERO
		sprite.position = (entry[1] as Vector2) - anchor.position
		sprite.scale = Vector2.ONE * (entry[2] if entry.size() > 2 else 1.0)
		sprite.flip_h = entry[3] if entry.size() > 3 else false
		anchor.add_child(sprite)
		_own(sprite)
	anchor.applySupport()
	print("FIXTURE ", label, " support=", anchor.get_meta("supportLayer"), " ", anchor.get_meta("supportCell"), " key=", anchor.position.y, " props=", entries.size(), " status=", anchor.get("supportStatus"))


func _mount_auto(label: String, entries: Array, behind := false) -> void:
	var backing := _backing(_prop_pixels(entries))
	if backing.is_empty():
		push_error("no backing tile found for " + label)
		return
	_anchor_at(label, (backing["center"] as Vector2).x, backing["key"], backing["layer"], backing["cell"], behind, entries, true)


func _mount_floor_prop(label: String, texture_path: String, scale_factor: float, preferred: Vector2) -> void:
	## Floor props stand on a floor row and must not be swallowed by a wall or a
	## door tile, so pick a clear floor cell before mounting.
	var img := _image(texture_path)
	var height: float = img.get_height() * scale_factor
	var best_cell := Vector2i(999, 999)
	var best_distance := INF
	for cell in _floor.get_used_cells():
		if _objects.get_cell_source_id(cell) != -1 or _fixtures.get_cell_source_id(cell) != -1:
			continue
		if _used_floor_cells.has(cell):
			continue
		var center := _center(_floor, cell)
		if _blocked(center):
			continue
		var entry := [texture_path, center + Vector2(0, 6.0 - height * 0.5), scale_factor]
		var pixels := _prop_pixels([entry])
		var covered := false
		for tile in _tile_records():
			if (tile["key"] as float) > center.y and _overlap_count(tile, pixels) > 0:
				covered = true
				break
		if covered:
			continue
		var distance := center.distance_to(preferred)
		if distance < best_distance:
			best_distance = distance
			best_cell = cell
	if best_cell.x == 999:
		push_error("no clear floor cell for " + label)
		return
	_used_floor_cells[best_cell] = true
	var center := _center(_floor, best_cell)
	_anchor_at(label, center.x, center.y, str(_floor.name), best_cell, false, [[texture_path, center + Vector2(0, 6.0 - height * 0.5), scale_factor]])


func _image(path: String) -> Image:
	if !_images.has(path):
		_images[path] = Image.load_from_file(ProjectSettings.globalize_path(path))
	return _images[path]


func _build_props() -> void:
	_mount("BootsShelfLeft", _objects, Vector2i(1, -5), [
		[EQUIP + "BootsDarkPurple.png", Vector2(42, -33)],
		[ICONS + "BootsIconGrey.png", Vector2(47, -34)],
		[EQUIP + "BootsSpursBrown.png", Vector2(50, -31)],
		[EQUIP + "BootsDarkPurple.png", Vector2(47, -28)],
	])
	_mount("BootsShelfMid", _objects, Vector2i(2, -6), [
		[EQUIP + "BootsDarkPurple.png", Vector2(58, -40)],
		[EQUIP + "BootsSpursBlue.png", Vector2(58, -34)],
		[ICONS + "BootsIconGrey.png", Vector2(63, -35)],
	])
	_mount("BootsShelfBack", _objects, Vector2i(2, -7), [
		[ICONS + "BootsIconGrey.png", Vector2(68, -45)],
		[EQUIP + "BootsDarkPurple.png", Vector2(76, -42)],
		[EQUIP + "BootsSpursBrown.png", Vector2(71, -39)],
	])
	_mount("RackJackets", _fixtures, Vector2i(2, -1), [
		[EQUIP + "JacketShortBlue.png", Vector2(84, -40), 1.0, true],
		[EQUIP + "JacketShortBlue.png", Vector2(81, -38), 1.0, true],
		[ICONS + "JacketIcon.png", Vector2(77, -37), 1.0, true],
		[ICONS + "JacketIconGrey.png", Vector2(73, -35), 1.0, true],
		[EQUIP + "JacketShortGreen.png", Vector2(71, -34), 1.0, true],
		[ICONS + "JacketIcon.png", Vector2(68, -32), 1.0, true],
		[POLE, Vector2(67, -33), 1.0, true],
	], true)
	_mount("RackEastJackets", _fixtures, Vector2i(4, 1), [
		[EQUIP + "JacketShortGreen.png", Vector2(126, -25), 1.0, true],
		[ICONS + "JacketIcon.png", Vector2(122, -23), 1.0, true],
	], true)
	_mount("RackSouthJackets", _fixtures, Vector2i(4, 2), [
		[ICONS + "JacketIcon.png", Vector2(119, -22), 1.0, true],
		[EQUIP + "JacketShortBlue.png", Vector2(117, -20), 1.0, true],
		[ICONS + "JacketIcon.png", Vector2(112, -18), 1.0, true],
		[ICONS + "JacketIconGrey.png", Vector2(109, -17), 1.0, true],
		[ICONS + "JacketIconGrey.png", Vector2(105, -15), 1.0, true],
		[POLE, Vector2(103, -11), 1.0, true],
	], true)
	# One deliberately front-mounted item: anchor == rack key, so it draws over
	# the rack art and over the behind-rack jackets.
	_mount("RackFrontDisplay", _fixtures, Vector2i(4, 2), [
		[ICONS + "JacketIcon.png", Vector2(104, -20), 1.0, true],
	])
	_mount_auto("WallRiflesA", [
		[WEAP + "WinchesterRifle.png", Vector2(66, -66), 0.5],
		[WEAP + "Winchester69Rifle.png", Vector2(78, -60), 0.5],
	])
	_mount_auto("WallRiflesB", [
		[WEAP + "Winchester69Rifle.png", Vector2(42, -54), 0.5, true],
		[WEAP + "WinchesterRifle.png", Vector2(50, -60), 0.5, true],
	])
	_mount_auto("WallRifleRight", [
		[WEAP + "Winchester69Rifle.png", Vector2(168, -54), 0.5, true],
	])
	_mount_auto("GunRackPistolsA", [
		[WEAP + "Colt1851NavyRevolver.png", Vector2(110, -62), 0.25, true],
		[WEAP + "ColtNavyWhiteHandleRevolver.png", Vector2(116, -58), 0.25],
	])
	_mount_auto("GunRackPistolsB", [
		[WEAP + "LeMatRevolver.png", Vector2(122, -56), 0.25, true],
		[WEAP + "SingleActionRevolver.png", Vector2(128, -52), 0.25],
	])
	_mount_auto("ShelfPacksA", [
		[SUPPLIES + "FewCartridge.png", Vector2(111, -79), 0.5],
		[TOOLS + "Matchbox.png", Vector2(107, -81), 0.5],
		[SUPPLIES + "ChurchGoersCigaretters.png", Vector2(119, -85), 0.5],
	])
	_mount_auto("ShelfPacksB", [
		[SUPPLIES + "FewCartridge.png", Vector2(106, -89), 0.5],
		[SUPPLIES + "FewCartridge.png", Vector2(109, -88), 0.5],
		[WEAP + "Pepper-boxRevolver.png", Vector2(102, -74), 0.25, true],
	])
	_mount_auto("ShelfPacksRight", [
		[TOOLS + "CoffeePot.png", Vector2(186, -45), 0.5],
		[TOOLS + "CookingPot.png", Vector2(192, -47), 0.5],
		[TOOLS + "Glue.png", Vector2(198, -44), 0.5],
		[TOOLS + "Secateurs.png", Vector2(190, -38), 0.5],
	])
	_mount_floor_prop("FloorSack", COMESTIBLES + "SackOfBarley.png", 1.0, Vector2(60, 6))
	_mount_floor_prop("FloorSalt", COMESTIBLES + "SackOfSalt.png", 1.0, Vector2(96, 12))
	_mount_floor_prop("FloorPot", TOOLS + "CoffeePot.png", 0.5, Vector2(144, 12))


func _spawn_point(exit_position: Vector2) -> Vector2:
	var best := Vector2.ZERO
	var best_score := -1.0
	for cell in _floor.get_used_cells():
		var center := _center(_floor, cell)
		var distance := center.distance_to(exit_position)
		if distance < 30.0 or distance > 70.0 or _blocked(center):
			continue
		var score := 70.0 - distance
		if score > best_score:
			best_score = score
			best = center
	return best


func _read_uid(path: String) -> String:
	if !FileAccess.file_exists(path):
		return ""
	var first_line := FileAccess.get_file_as_string(path).get_slice("\n", 0)
	var start := first_line.find("uid=\"")
	if start == -1:
		return ""
	return first_line.substr(start + 5).get_slice("\"", 0)


func _ensure_uid(path: String, uid := "") -> void:
	## Programmatic saves must embed a resource UID: Godot's Quick Open and the
	## editor's UID cache key off it. Reuse an existing UID on rebuilds so any
	## reference to the lab stays stable.
	var text := FileAccess.get_file_as_string(path)
	var first_line := text.get_slice("\n", 0)
	if first_line.contains("uid=\"uid://"):
		return
	if uid == "":
		uid = ResourceUID.id_to_text(ResourceUID.create_id())
	var header := first_line.trim_suffix("]") + " uid=\"%s\"]" % uid
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(header + text.substr(first_line.length()))
	file.close()
	print("UID assigned ", uid, " -> ", path)


func _run() -> void:
	var shell: Node = load(SHELL).instantiate()
	_root = Node2D.new()
	_root.name = "LayeringLab"
	_root.y_sort_enabled = true
	_floor = _copy_layer(shell, "TileMapLayer")
	_objects = _copy_layer(shell, "TileMapLayer2")
	_fixtures = _copy_layer(shell, "TileMapLayer3")
	shell.free()

	_fixtures.set_cell(Vector2i(2, -1), _source_id(_fixtures.tile_set, "ClothRack.png"), Vector2i.ZERO)
	_fixtures.set_cell(Vector2i(4, 1), _source_id(_fixtures.tile_set, "ClothRack.png"), Vector2i.ZERO)
	_fixtures.set_cell(Vector2i(4, 2), _source_id(_fixtures.tile_set, "ClothRack.png"), Vector2i.ZERO)
	_objects.set_cell(Vector2i(1, -1), _source_id(_objects.tile_set, "ClosedBarrel3.png"), Vector2i.ZERO)
	_objects.set_cell(Vector2i(4, 0), _source_id(_objects.tile_set, "Box.png"), Vector2i.ZERO)

	_props = Node2D.new()
	_props.name = "Props"
	_props.y_sort_enabled = true
	_root.add_child(_props)
	_own(_props)
	_collect_collisions()
	_build_props()

	var exit_marker := Marker2D.new()
	exit_marker.name = "ExitMarker"
	exit_marker.position = Vector2(84, 7)
	_root.add_child(exit_marker)
	_own(exit_marker)
	var spawn := Marker2D.new()
	spawn.name = "PlayerSpawn"
	spawn.position = _spawn_point(exit_marker.position)
	_root.add_child(spawn)
	_own(spawn)
	print("MARKERS spawn=", spawn.position, " exit=", exit_marker.position)

	var vendor: Node2D = load(VENDOR).instantiate()
	vendor.name = "VendorActor"
	vendor.position = Vector2(140, -31)
	vendor.set("animationId", "OutfitterShopkeeper")
	vendor.set("flipSprite", true)
	vendor.set("interactionOffset", Vector2(-24, 12))
	_root.add_child(vendor)
	_own(vendor)

	var player: Node2D = load(PLAYER).instantiate()
	player.name = "PlayerActor"
	player.position = spawn.position
	_root.add_child(player)
	_own(player)

	var overlay := Node2D.new()
	overlay.name = "SortOverlay"
	overlay.z_index = 100
	overlay.set_script(load(OVERLAY))
	_root.add_child(overlay)
	_own(overlay)

	var previous_uid := _read_uid(OUT)
	DirAccess.make_dir_recursive_absolute(OUT.get_base_dir())
	var packed := PackedScene.new()
	packed.pack(_root)
	ResourceSaver.save(packed, OUT)
	_ensure_uid(OUT, previous_uid)
	print("Saved ", OUT)
	_root.free()
	quit()
