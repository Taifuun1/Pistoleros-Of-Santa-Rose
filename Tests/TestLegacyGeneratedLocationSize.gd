extends Node

## Focused legacy-session scene check: a saved 24x48 session must keep using
## its recorded dimensions after the production definition moves to 32x64.

const GeometryScript = preload("res://Location/Location Generation/Chunk Generation/ChunkGeometry.gd")
const LOCATION := "Clearwater Grove"
const LEGACY_SIZE := Vector2i(24, 48)
const LEGACY_SEED := 20261217

var _failures := 0
var _map: Node


func _ready() -> void:
	Locations.currentLocation = LOCATION
	GeneratedLocations.releaseAllStaticSessions()
	var session = GeneratedLocations.ensureStaticSession(
		LOCATION, "ClearwaterGrove", "Clearwater Grove", LEGACY_SIZE, Vector2i.ZERO)
	if session == null:
		_fail("the legacy static session could not be created")
		return
	session.sessionSeed = LEGACY_SEED
	_map = load("res://Location/Location Generation/Clearwater Grove/ClearwaterGrove.tscn").instantiate()
	add_child(_map)
	await _run()
	GeneratedLocations.releaseAllStaticSessions()
	get_tree().quit(1 if _failures > 0 else 0)


func _run() -> void:
	var deadline := Time.get_ticks_msec() + 10000
	while is_instance_valid(_map) and !_map.isResumeReady() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(is_instance_valid(_map) and _map.isResumeReady(), "a 24x48 legacy session becomes ready")
	if !is_instance_valid(_map) or !_map.isResumeReady():
		return
	_check(_map.chunkSize == LEGACY_SIZE, "the map uses the recorded 24x48 session size")
	_check(_map.session.chunkSize == LEGACY_SIZE, "the session keeps its recorded 24x48 size")
	var overview = _map.get_node_or_null("LocationOverviewMap")
	_check(overview != null and _map.getOverviewMap() == overview, "the legacy generated scene binds its overview")
	_check(overview != null and overview.session == _map.session, "the legacy overview uses the recorded session")
	_check(_map.generatedChunks.has(_map.currentChunk), "the entry chunk generated at the legacy size")
	var tiles: Dictionary = _map.generatedChunks.get(_map.currentChunk, {}).get("tiles", {})
	_check(int(tiles.get(Vector2i(23, 47), -1)) >= 0, "legacy generation includes the 24x48 bottom-right cell")
	var usedCells: Array = _map.get_node("Map").get_used_cells(0)
	var padding: Dictionary = GeometryScript.paddingBounds(LEGACY_SIZE)
	var paddingMinimum: Vector2i = padding.minimum
	var paddingMaximum: Vector2i = padding.maximum
	var everyCellPlayableOrTreePadding := true
	for cellValue in usedCells:
		var cell: Vector2i = cellValue
		if cell.x >= 0 and cell.y >= 0 and cell.x < LEGACY_SIZE.x and cell.y < LEGACY_SIZE.y:
			continue
		if cell.x < paddingMinimum.x or cell.y < paddingMinimum.y or cell.x > paddingMaximum.x or cell.y > paddingMaximum.y:
			everyCellPlayableOrTreePadding = false
	_check(everyCellPlayableOrTreePadding, "the legacy map renders only playable terrain and semantic tree padding")
	_check(_renderedTerrainCoversCamera(), "legacy outer tree padding covers the camera rectangle")
	_check(_entranceIndicatorsValid(), "legacy playable openings display the exact looping entrance indicators")
	deadline = Time.get_ticks_msec() + 10000
	while !_map.isGenerationIdle() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(_map.isGenerationIdle(), "legacy neighborhood generation settles")
	print("LEGACY GENERATED LOCATION SIZE: ", "PASS" if _failures == 0 else "FAIL")


func _entranceIndicatorsValid() -> bool:
	var expected: Array[Vector2i] = []
	var chunk: Vector2i = _map.currentChunk
	var record: Dictionary = _map.generatedChunks.get(chunk, {})
	var openBorders: Dictionary = record.get("openBorders", {})
	for border in ["left", "right", "top", "bottom"]:
		var neighbor: Vector2i = chunk + HelperVariables.cardinalDirections[border]
		if !_map.session.hasChunk(neighbor):
			continue
		var openBorder = openBorders.get(border, null)
		if openBorder == null:
			continue
		for tileValue in openBorder.get("tiles", []):
			expected.append(Vector2i(tileValue))
	expected.sort_custom(func(a: Vector2i, b: Vector2i):
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x
	)
	var container = _map.get_node_or_null("Entities/ChunkEntrances")
	if container == null or container.get_child_count() != expected.size() or container.z_index != 1:
		return false
	if _map.getEntranceIndicatorTiles() != expected:
		return false
	var tileMap: TileMap = _map.get_node("Map")
	for child in container.get_children():
		var tileValue = child.get_meta("tile", null)
		if !(tileValue is Vector2i) or !expected.has(tileValue):
			return false
		if !child.position.is_equal_approx(Vector2(tileMap.map_to_local(Vector2i(tileValue)))):
			return false
		var sprite = child.get_node_or_null("AnimatedSprite2D")
		if !(sprite is AnimatedSprite2D) or sprite.sprite_frames == null:
			return false
		if !sprite.sprite_frames.has_animation("default") or !sprite.sprite_frames.get_animation_loop("default"):
			return false
		if !sprite.is_playing():
			return false
	return true


func _renderedTerrainCoversCamera() -> bool:
	var tileMap: TileMap = _map.get_node("Map")
	var camera: Camera2D = _map.getPlayer().get_node_or_null("Camera2D")
	if tileMap == null or tileMap.tile_set == null or camera == null:
		return false
	var usedCells: Array = tileMap.get_used_cells(0)
	if usedCells.is_empty():
		return false
	var padding: Dictionary = GeometryScript.paddingBounds(LEGACY_SIZE)
	var paddingMinimum: Vector2i = padding.minimum
	var paddingMaximum: Vector2i = padding.maximum
	var halfTile := Vector2(tileMap.tile_set.tile_size) * 0.5
	var minimum := Vector2(INF, INF)
	var maximum := Vector2(-INF, -INF)
	for cellValue in usedCells:
		var cell: Vector2i = cellValue
		if !(cell.x >= 0 and cell.y >= 0 and cell.x < LEGACY_SIZE.x and cell.y < LEGACY_SIZE.y) and (
			cell.x < paddingMinimum.x or cell.y < paddingMinimum.y or
			cell.x > paddingMaximum.x or cell.y > paddingMaximum.y
		):
			return false
		var point := Vector2(tileMap.map_to_local(cell))
		minimum = Vector2(minf(minimum.x, point.x - halfTile.x), minf(minimum.y, point.y - halfTile.y))
		maximum = Vector2(maxf(maximum.x, point.x + halfTile.x), maxf(maximum.y, point.y + halfTile.y))
	var cameraRect := Rect2(
		float(camera.limit_left), float(camera.limit_top),
		float(camera.limit_right - camera.limit_left), float(camera.limit_bottom - camera.limit_top))
	return Rect2(minimum, maximum - minimum).encloses(cameraRect)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		_fail(message)


func _fail(message: String) -> void:
	_failures += 1
	printerr("FAIL: ", message)
