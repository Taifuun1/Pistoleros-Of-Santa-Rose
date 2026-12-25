extends SceneTree

## Unit/integration checks for InteriorFixture: support keys, behind mode,
## automatic backing detection, art preservation and the lab integration.

const FIXTURE := "res://Location/Entities/Interior/InteriorFixture.gd"
const OBJECTS := "res://Tilesets/LocationObjects.tres"
const BOOTS := "res://Assets/Equipment/BootsDarkPurple.png"
const RIFLE := "res://Assets/Weapons/WinchesterRifle.png"
const JACKET := "res://Assets/Equipment/JacketShortBlue.png"
const LAB := "res://Location/Vendors/Interiors/LayeringLab/LayeringLab.tscn"

var _checks := 0
var _failures := 0
var _props: Node2D


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", message)
	else:
		_failures += 1
		print("FAIL: ", message)


func _sourceId(set: TileSet, file: String) -> int:
	for i in set.get_source_count():
		var id := set.get_source_id(i)
		var source := set.get_source(id) as TileSetAtlasSource
		if source != null and source.texture != null and source.texture.resource_path.get_file() == file:
			return id
	return -1


func _makeRoom() -> Node2D:
	var room := Node2D.new()
	room.y_sort_enabled = true
	var objects := TileMapLayer.new()
	objects.name = "TileMapLayer2"
	objects.tile_set = load(OBJECTS)
	objects.y_sort_enabled = true
	room.add_child(objects)
	objects.set_cell(Vector2i(1, -5), _sourceId(objects.tile_set, "StoreDisplaySmall.png"), Vector2i.ZERO)
	objects.set_cell(Vector2i(2, -6), _sourceId(objects.tile_set, "StoreDisplaySmall.png"), Vector2i.ZERO)
	objects.set_cell(Vector2i(2, -11), _sourceId(objects.tile_set, "Walls.png"), Vector2i(1, 1))
	objects.set_cell(Vector2i(2, -10), _sourceId(objects.tile_set, "Walls.png"), Vector2i(1, 1))
	var racks := TileMapLayer.new()
	racks.name = "TileMapLayer3"
	racks.tile_set = load(OBJECTS)
	racks.y_sort_enabled = true
	room.add_child(racks)
	racks.set_cell(Vector2i(2, -1), _sourceId(racks.tile_set, "ClothRack.png"), Vector2i.ZERO)
	_props = Node2D.new()
	_props.name = "Props"
	_props.y_sort_enabled = true
	room.add_child(_props)
	root.add_child(room)
	return room


func _fixture(texture: String, artCenter: Vector2, factor: float, flip := false) -> Node2D:
	var fixture: Node2D = load(FIXTURE).new()
	_props.add_child(fixture)
	var sprite := Sprite2D.new()
	sprite.texture = load(texture)
	sprite.scale = Vector2.ONE * factor
	sprite.flip_h = flip
	sprite.offset = Vector2.ZERO
	fixture.add_child(sprite)
	sprite.position = artCenter - fixture.position
	return fixture


func _artCenter(fixture: Node2D) -> Vector2:
	var sprite := fixture.get_child(0) as Sprite2D
	return fixture.position + sprite.position


func _run() -> void:
	var room := _makeRoom()
	await process_frame

	var boot := _fixture(BOOTS, Vector2(47, -34), 1.0)
	boot.set("supportLayer", "TileMapLayer2")
	boot.set("supportCell", Vector2i(1, -5))
	boot.applySupport()
	_check(is_equal_approx(boot.position.y, -18.0), "explicit support anchors at the shelf key")
	_check(_artCenter(boot) == Vector2(47, -34), "anchoring keeps the boot art centre")
	_check(boot.get_meta("supportCell") == Vector2i(1, -5), "support cell is mirrored into metadata")
	boot.set("behindSupport", true)
	boot.applySupport()
	_check(is_equal_approx(boot.position.y, -19.0), "behindSupport mounts one pixel behind the support")
	_check(_artCenter(boot) == Vector2(47, -34), "behind mode keeps the boot art centre")
	boot.set("supportCell", Vector2i(2, -6))
	boot.applySupport()
	_check(is_equal_approx(boot.position.y, -25.0), "re-anchoring follows the new support tile")
	_check(_artCenter(boot) == Vector2(47, -34), "re-anchoring still keeps the boot art centre")

	var rifle := _fixture(RIFLE, Vector2(66, -66), 0.5)
	rifle.set("autoSupport", true)
	rifle.applySupport()
	_check(rifle.get_meta("supportCell") == Vector2i(2, -10), "auto support picks the front-most overlapping wall segment")
	_check(is_equal_approx(rifle.position.y, -54.0), "auto support anchors at the front wall key")
	_check(_artCenter(rifle) == Vector2(66, -66), "auto support keeps the rifle art centre")

	var jacket := _fixture(JACKET, Vector2(84, -40), 1.0, true)
	jacket.set("autoSupport", true)
	jacket.set("behindSupport", true)
	jacket.applySupport()
	_check(jacket.get_meta("supportCell") == Vector2i(2, -1), "auto support finds the cloth rack behind the jacket")
	_check(is_equal_approx(jacket.position.y, -1.0), "behind-mounted jacket sorts one pixel behind the rack")
	_check(_artCenter(jacket) == Vector2(84, -40), "jacket art centre is preserved")

	jacket.set("autoSupport", false)
	jacket.set("supportCell", Vector2i(99, 99))
	jacket.applySupport()
	_check(jacket.get("supportStatus") == "no tile", "missing support tiles are reported without crashing")
	_check(is_equal_approx(jacket.position.y, -1.0), "an invalid support leaves the anchor untouched")

	room.queue_free()
	await process_frame

	var lab: Node = load(LAB).instantiate()
	root.add_child(lab)
	await process_frame
	var fixtures := 0
	var statuses_ok := true
	var keys_ok := true
	for anchor in lab.get_node("Props").get_children():
		if !anchor.has_method("applySupport"):
			continue
		fixtures += 1
		anchor.applySupport()
		if anchor.get("supportStatus") != "ok":
			statuses_ok = false
		var layer := lab.get_node(anchor.get_meta("supportLayer")) as TileMapLayer
		var cell: Vector2i = anchor.get_meta("supportCell")
		var data := layer.get_cell_tile_data(cell)
		var expected: float = layer.map_to_local(cell).y + data.y_sort_origin + layer.y_sort_origin - (1.0 if anchor.get_meta("behindSupport") else 0.0)
		if !is_equal_approx(anchor.position.y, expected):
			keys_ok = false
			print("  lab key mismatch: ", anchor.name, " y=", anchor.position.y, " expected=", expected)
	_check(fixtures == 18, "the lab room mounts every prop group through InteriorFixture")
	_check(statuses_ok, "every lab fixture resolves its support at runtime")
	_check(keys_ok, "every lab fixture still sits on its support key after re-applying")
	lab.queue_free()
	await process_frame
	print("CHECKS=", _checks, " FAILURES=", _failures)
	quit(1 if _failures > 0 else 0)
