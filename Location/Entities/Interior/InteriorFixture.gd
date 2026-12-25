@tool
extends Node2D
class_name InteriorFixture

## Reusable mount point for interior props (Docs/System Design/Interior Layering.md).
## One fixture = one Y-sort item: keep it a plain Node2D under a y-sorted `Props`
## container and put Sprite2D children under it. The fixture owns the sort key,
## the children only carry art placement, and re-anchoring the fixture compensates
## their local Y so the art never moves.
##
##   position.y = support tile sort key, or key - 1 when behindSupport is true
##   support key = map_to_local(cell).y + TileData.y_sort_origin + layer.y_sort_origin
##
## `supportLayer`/`supportCell`/`behindSupport` are also mirrored into node
## metadata, so audits can read them without knowing this script.

## Name of the TileMapLayer that holds the supporting tile.
## param: String
@export var supportLayer := "TileMapLayer2":
	set(value):
		supportLayer = value
		_queueApply()
## Cell of the supporting tile inside `supportLayer`.
## param: Vector2i
@export var supportCell := Vector2i.ZERO:
	set(value):
		supportCell = value
		_queueApply()
## True mounts the group one pixel behind its support art (clothes behind rack
## bars), false mounts it exactly on the support key so it draws over the tile.
## param: bool
@export var behindSupport := false:
	set(value):
		behindSupport = value
		_queueApply()
## When true, the support is recomputed from the child art: the front-most tile
## whose opaque pixels overlap the group's opaque pixels becomes the support.
## Use this for wall/rack mounted props. Leave false for props that must keep an
## explicit support even when another fixture stands in front of them.
## param: bool
@export var autoSupport := false:
	set(value):
		autoSupport = value
		_queueApply()

## Result of the last applySupport() call, for audits: "ok", "no room",
## "no layer", "no tile" or "no backing".
var supportStatus := ""

var _applying := false


func _ready() -> void:
	applySupport()


func _queueApply() -> void:
	if _applying or !is_inside_tree():
		return
	applySupport.call_deferred()


## Recomputes the sort key from the support tile and mirrors the support into
## metadata. Child sprite Y positions are compensated by the same delta the
## anchor moved, so their world art centres stay exactly where they were.
func applySupport() -> void:
	_applying = true
	_syncMeta()
	var room := _roomRoot()
	if room == null:
		supportStatus = "no room"
		_applying = false
		return
	if autoSupport:
		var backing := _findBacking(room)
		if backing.is_empty():
			supportStatus = "no backing"
			_applying = false
			return
		supportLayer = backing["layer"]
		supportCell = backing["cell"]
		_syncMeta()
	var layer := room.get_node_or_null(supportLayer) as TileMapLayer
	if layer == null:
		supportStatus = "no layer"
		_applying = false
		return
	var data := layer.get_cell_tile_data(supportCell)
	if data == null:
		supportStatus = "no tile"
		_applying = false
		return
	var center := layer.map_to_local(supportCell)
	var new_y: float = center.y + data.y_sort_origin + layer.y_sort_origin - (1.0 if behindSupport else 0.0)
	supportStatus = "ok"
	if !is_equal_approx(position.y, new_y):
		var delta := position.y - new_y
		position.y = new_y
		for child in get_children():
			if child is Sprite2D:
				child.position.y += delta
	_applying = false


func _syncMeta() -> void:
	set_meta("supportLayer", supportLayer)
	set_meta("supportCell", supportCell)
	set_meta("behindSupport", behindSupport)


func _roomRoot() -> Node:
	if is_inside_tree():
		if Engine.is_editor_hint() and get_tree().edited_scene_root != null:
			return get_tree().edited_scene_root
		if get_tree().current_scene != null:
			return get_tree().current_scene
	var node: Node = self
	while node.get_parent() != null and !(node.get_parent() is Window):
		node = node.get_parent()
	return node


func _findBacking(room: Node) -> Dictionary:
	var pixels := _propPixels()
	if pixels.is_empty():
		return {}
	var best := {}
	for child in room.get_children():
		if !(child is TileMapLayer):
			continue
		var layer := child as TileMapLayer
		if layer.z_index < 0:
			continue
		for cell in layer.get_used_cells():
			var data := layer.get_cell_tile_data(cell)
			if data == null:
				continue
			var source := layer.tile_set.get_source(layer.get_cell_source_id(cell)) as TileSetAtlasSource
			if source == null or source.texture == null:
				continue
			var center := layer.map_to_local(cell)
			var region := Vector2(source.texture_region_size)
			var tile := {
				"origin": center - Vector2(data.texture_origin) - region * 0.5,
				"size": region, "atlas": layer.get_cell_atlas_coords(cell),
				"img": _image(source.texture.resource_path),
				"key": center.y + data.y_sort_origin + layer.y_sort_origin,
			}
			var overlap := 0
			for pv in pixels:
				var local: Vector2 = (pv as Vector2) + Vector2(0.5, 0.5) - (tile["origin"] as Vector2)
				var size: Vector2 = tile["size"]
				if local.x < 0.0 or local.y < 0.0 or local.x >= size.x or local.y >= size.y:
					continue
				var atlas: Vector2 = tile["atlas"]
				if (tile["img"] as Image).get_pixel(int(atlas.x * size.x + local.x), int(atlas.y * size.y + local.y)).a > 0.02:
					overlap += 1
					if overlap >= 3:
						break
			if overlap >= 3 and (best.is_empty() or (tile["key"] as float) > (best["key"] as float)):
				best = {"layer": str(layer.name), "cell": cell, "key": tile["key"]}
	return best


func _propPixels() -> Dictionary:
	## Opaque pixels of every child sprite in world space, honouring scale/flip.
	var pixels := {}
	for child in get_children():
		if !(child is Sprite2D):
			continue
		var sprite := child as Sprite2D
		if sprite.texture == null:
			continue
		var img := _image(sprite.texture.resource_path)
		var tex_size := Vector2(img.get_size())
		var scaled := tex_size * sprite.scale
		var center := sprite.global_position + sprite.offset * sprite.scale
		var origin := center - scaled * 0.5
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


var _images := {}


func _image(path: String) -> Image:
	if !_images.has(path):
		_images[path] = Image.load_from_file(ProjectSettings.globalize_path(path))
	return _images[path]
