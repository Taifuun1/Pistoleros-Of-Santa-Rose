extends Node

const GeometryScript = preload("res://Location/Location Generation/Chunk Generation/ChunkGeometry.gd")
const LocationChunkScript = preload("res://Location/Location Generation/LocationChunk.gd")
const SessionScript = preload("res://Location/Location Generation/GeneratedLocationSession.gd")
const PlannerScript = preload("res://Location/Location Generation/LocationEventPlanner.gd")
const TILESET := preload("res://Tilesets/LocationTileset.tres")
const CLEARWATER_SCENE := preload("res://Location/Location Generation/Clearwater Grove/ClearwaterGrove.tscn")
const GENERATED_SCENES := [
	"res://Location/Location Generation/Clearwater Grove/ClearwaterGrove.tscn",
	"res://Location/Location Generation/Donnafolk Cave/DonnafolkCave.tscn",
	"res://Location/Location Generation/West Field Mines/WestFieldMines.tscn",
	"res://Location/Location Generation/Clearwater Grove Expedition/ClearwaterGroveExpedition.tscn",
]
const SMALL := Vector2i(24, 48)
const LARGE := Vector2i(32, 64)
const CHARACTERIZATION_SEED := 20261210
const MINIMUM_TRAVERSAL_DEPTH := 3
const VISUAL_REFERENCE_DIR := "res://Docs/WFC0 Visual Baseline"

var failures := 0


func _ready() -> void:
	await _test_camera_footprint()
	_test_scene_hooks()
	_test_arrival_action_contract()
	_test_tileset_diagnostic()
	await _test_clearwater_traversal()
	_finish()


func _test_camera_footprint() -> void:
	print("--- Camera footprint characterization ---")
	var probe := _make_tile_map()
	add_child(probe)
	await get_tree().process_frame
	for sizeValue in [SMALL, LARGE]:
		var size: Vector2i = sizeValue
		var current := _current_four_corner_bounds(probe, size)
		var full := _full_tile_bounds(probe, _all_cells(size))
		print("camera %s: four_corner=%s full_logical=%s bottom_delta=%d right_delta=%d" % [
			str(size), str(current), str(full),
			ceili(full.end.y) - ceili(current.end.y),
			ceili(full.end.x) - ceili(current.end.x),
		])
		_check(
			floori(current.position.x) == floori(full.position.x) and
			floori(current.position.y) == floori(full.position.y) and
			ceili(current.end.x) == ceili(full.end.x) and
			ceili(current.end.y) == ceili(full.end.y),
			"%s four-corner bounds equal the full logical footprint" % str(size)
		)
	probe.queue_free()
	await get_tree().process_frame


func _test_scene_hooks() -> void:
	print("\n--- Authored scene hooks ---")
	for scenePath in GENERATED_SCENES:
		var root = load(scenePath).instantiate()
		var entrances = root.get_node_or_null("Entities/ChunkEntrances")
		var actors = root.get_node_or_null("Entities/Actors")
		var transition = root.get_node_or_null("ChunkTransition")
		var fadeRect = transition.get_node_or_null("FadeRect") if transition != null else null
		_check(entrances != null and entrances is Node2D and entrances.y_sort_enabled and entrances.z_index == 1, "%s authors the y-sorted ChunkEntrances container above trees" % scenePath.get_file())
		_check(entrances != null and entrances.get_child_count() == 0, "%s starts without runtime entrance indicators" % scenePath.get_file())
		_check(entrances != null and actors != null and entrances.get_index() < actors.get_index(), "%s keeps entrance indicators before actors in sort order" % scenePath.get_file())
		_check(transition is CanvasLayer and transition.layer == 8 and transition.process_mode == Node.PROCESS_MODE_ALWAYS, "%s authors the always-processing ChunkTransition layer below SceneManager" % scenePath.get_file())
		_check(fadeRect is ColorRect and fadeRect.mouse_filter == Control.MOUSE_FILTER_IGNORE and is_zero_approx(fadeRect.modulate.a), "%s starts with a transparent non-blocking ChunkTransition fade" % scenePath.get_file())
		root.free()


func _test_arrival_action_contract() -> void:
	print("\n--- Arrival action contract ---")
	var session = SessionScript.create(
		"WFC Characterization", "ClearwaterGrove", "Clearwater Grove", LARGE)
	session.instanceId = "static:wfc_characterization"
	session.sessionSeed = CHARACTERIZATION_SEED
	session.setLayout([Vector2i.ZERO, Vector2i(1, 0)])
	var pool := {
		"quiet_characterization": {
			"id": "quiet_characterization",
			"title": "Quiet", "weight": 1, "start_step": "start",
			"steps": { "start": {
				"text": "Quiet.",
				"choices": [
					{ "id": "a", "label": "A", "result_text": "A", "outcome": { "kind": "none" } },
					{ "id": "b", "label": "B", "result_text": "B", "outcome": { "kind": "none" } },
				],
			} },
		},
	}
	var plan: Dictionary = PlannerScript.plan(
		session, Vector2i(1, 0), { "chance": 100, "shootoutChance": 0 }, pool, "wild_west")
	print("planner keys=%s result=%s" % [str(plan.keys()), str(plan)])
	_check(str(plan.get("arrival_action", "")) == "event", "the planner returns an explicit event arrival action")
	_check(str(plan.get("event_id", "")) == "quiet_characterization", "the event action carries its selected event id")
	_check(bool(PlannerScript.validateRules({ "chance": 100, "shootoutChance": 0, "directShootoutChance": 10 }).success), "the rule schema accepts directShootoutChance")
	var pendingDirect: Dictionary = session.setChunkEventState(Vector2i(1, 0), {
		"arrival_action": "shootout", "event_id": "", "allows_shootout": true, "resolved": false,
	})
	_check(bool(pendingDirect.get("success", false)), "the session format persists an eventless pending Shootout")
	var definition = load("res://Data/Location Generation/ClearwaterGrove.gd").new()
	var events: Dictionary = definition.generationVariables.get("events", {})
	print("Clearwater Grove events=%s" % str(events))
	_check(int(events.get("chance", -1)) == 50 and int(events.get("shootoutChance", -1)) == 25 and int(events.get("directShootoutChance", -1)) == 0, "Clearwater Grove and its expedition Locations share the 50/25/0 event knobs")
	definition.free()


func _test_tileset_diagnostic() -> void:
	print("\n--- Location tileset semantic diagnostic ---")
	var map = _make_tile_map()
	add_child(map)
	var semanticCells := {
		1: [Vector2i(1, 1), Vector2i(2, 1), Vector2i(2, 2)],
		0: [Vector2i(5, 1), Vector2i(6, 1), Vector2i(5, 2)],
		2: [Vector2i(1, 5), Vector2i(2, 5), Vector2i(1, 6)],
		3: [Vector2i(5, 5), Vector2i(6, 5), Vector2i(5, 6)],
	}
	map.setTerrainTiles(semanticCells[1], 0, 0)
	map.setTerrainTiles(semanticCells[0], 0, 1)
	map.setTerrainTiles(semanticCells[2], 0, 2)
	map.setTerrainTiles(semanticCells[3], 0, 3)
	print("tileset shape=%d tile_size=%s terrain_sets=%d set0_terrains=%d" % [
		TILESET.tile_shape, str(TILESET.tile_size),
		TILESET.get_terrain_sets_count(), TILESET.get_terrains_count(0),
	])
	for semantic in [1, 0, 2, 3]:
		for cellValue in semanticCells[semantic]:
			var cell: Vector2i = cellValue
			var source := map.get_cell_source_id(0, cell)
			var atlas := map.get_cell_atlas_coords(0, cell)
			var data: TileData = map.get_cell_tile_data(0, cell)
			var terrainText := "none"
			if data != null:
				terrainText = "%d/%d" % [data.terrain_set, data.terrain]
			print("semantic=%d cell=%s source=%d atlas=%s terrain=%s" % [
				semantic, str(cell), source, str(atlas), terrainText,
			])
	_check(
		map.get_cell_source_id(0, Vector2i(5, 5)) == -1,
		"the current terrain-set-0 dispatch leaves semantic wall cells unpainted"
	)
	_check(
		TILESET.get_terrains_count(0) == 3 and TILESET.get_terrains_count(1) == 4,
		"terrain set 0 has three terrains while terrain set 1 is the authored four-terrain set"
	)
	map.queue_free()


func _test_clearwater_traversal() -> void:
	print("\n--- Clearwater Grove production traversal characterization ---")
	Locations.currentLocation = "Clearwater Grove"
	GeneratedLocations.releaseAllStaticSessions()
	var session = GeneratedLocations.ensureStaticSession(
		"Clearwater Grove", "ClearwaterGrove", "Clearwater Grove", LARGE, Vector2i.ZERO)
	_check(session != null, "the production Clearwater Grove session is created")
	if session == null:
		return
	session.sessionSeed = CHARACTERIZATION_SEED
	var map = CLEARWATER_SCENE.instantiate()
	add_child(map)
	var ready := await _await_ready(map)
	if !_check(ready, "the production map reaches resume readiness"):
		return
	var terrainMap: TileMap = map.get_node("Map")
	var usedCells: Array = terrainMap.get_used_cells(0)
	var renderedBounds := _full_tile_bounds(terrainMap, usedCells)
	var camera: Camera2D = map.getPlayer().get_node("Camera2D")
	var cameraRect := Rect2(
		float(camera.limit_left), float(camera.limit_top),
		float(camera.limit_right - camera.limit_left),
		float(camera.limit_bottom - camera.limit_top))
	var padding: Dictionary = GeometryScript.paddingBounds(LARGE)
	var paddingMinimum: Vector2i = padding.minimum
	var paddingMaximum: Vector2i = padding.maximum
	var record: Dictionary = map.generatedChunks.get(map.currentChunk, {})
	var recordTiles: Dictionary = record.get("tiles", {})
	var everyCellPlayableOrTreePadding := true
	var hasGroundCorridor := false
	for cellValue in usedCells:
		var cell := Vector2i(cellValue)
		if _isInsideLarge(cell):
			continue
		if cell.x < paddingMinimum.x or cell.y < paddingMinimum.y or cell.x > paddingMaximum.x or cell.y > paddingMaximum.y:
			everyCellPlayableOrTreePadding = false
			continue
		var semantic := int(recordTiles.get(cell, -1))
		var data: TileData = terrainMap.get_cell_tile_data(0, cell)
		if data == null or data.terrain_set != 0:
			everyCellPlayableOrTreePadding = false
			continue
		if semantic == 1:
			hasGroundCorridor = true
			if data.terrain != 0:
				everyCellPlayableOrTreePadding = false
		elif semantic == 2:
			if data.terrain != 2:
				everyCellPlayableOrTreePadding = false
		else:
			everyCellPlayableOrTreePadding = false
	print("production camera_limits=%s rendered_terrain=%s cells=%d ground_corridor=%s" % [
		str(cameraRect), str(renderedBounds), usedCells.size(), str(hasGroundCorridor),
	])
	_check(everyCellPlayableOrTreePadding, "padding renders as forest except ground entrance corridors")
	_check(hasGroundCorridor, "an opening corridor continues outward as ground terrain")
	_check(renderedBounds.encloses(cameraRect), "the outer tree band covers the Camera2D rectangle")
	if OS.get_cmdline_user_args().has("--wfc0-capture"):
		await _capture_camera_references(map)
	else:
		await _test_camera_extremes(map)
	var route := _find_route(session, MINIMUM_TRAVERSAL_DEPTH)
	_check(!route.is_empty(), "the generated logical layout contains a route at least %d steps deep" % MINIMUM_TRAVERSAL_DEPTH)
	if route.is_empty():
		return
	var routeText := []
	for stepValue in route:
		var step: Dictionary = stepValue
		routeText.append("%s:%s" % [str(step.chunk), str(step.direction)])
	print("traversal route=%s" % str(routeText))
	if OS.get_cmdline_user_args().has("--wfc0-capture"):
		await _capture_crossing_reference(map, str(route[0].direction), "crossing_origin")
	for stepValue in route:
		var step: Dictionary = stepValue
		var origin: Vector2i = map.currentChunk
		var accepted: bool = map.requestChunkCrossing(str(step.direction))
		var arrived := false
		if accepted:
			arrived = await _await_chunk(map, Vector2i(step.chunk))
		_check(accepted and arrived and map.currentChunk == Vector2i(step.chunk), "crossing from %s to %s by %s succeeds on demand" % [
			str(origin), str(step.chunk), str(step.direction),
		])
		if !arrived:
			break
		_check(map.get_node_or_null("ChunkTransition") is CanvasLayer, "the crossing from %s uses the authored chunk-local fade" % str(origin))
		_check(map.getTransitionState() == 0 and !map.getPlayer().paused, "the destination %s settles and restores control" % str(step.chunk))
	var reachedDepth := route.size()
	print("traversal reached_depth=%d generated_chunks=%d discovered_chunks=%d" % [
		reachedDepth, map.generatedChunks.size(), session.discoveredChunks.size(),
	])
	_check(reachedDepth >= MINIMUM_TRAVERSAL_DEPTH, "ordinary on-demand traversal reaches three logical steps")
	if OS.get_cmdline_user_args().has("--wfc0-capture"):
		await _capture_reference("crossing_destination")
	map.queue_free()
	GeneratedLocations.releaseAllStaticSessions()
	await get_tree().process_frame



func _test_camera_extremes(map) -> void:
	var player = map.getPlayer()
	var camera: Camera2D = player.get_node("Camera2D")
	var originalPosition: Vector2 = player.position
	var viewSize: Vector2 = get_viewport().get_visible_rect().size
	var halfVisible := viewSize / (2.0 * camera.zoom)
	var bounds := Rect2(
		float(camera.limit_left), float(camera.limit_top),
		float(camera.limit_right - camera.limit_left),
		float(camera.limit_bottom - camera.limit_top))
	var expectedCenters := {
		"top_left": Vector2(bounds.position.x + halfVisible.x, bounds.position.y + halfVisible.y),
		"top_right": Vector2(bounds.end.x - halfVisible.x, bounds.position.y + halfVisible.y),
		"bottom_left": Vector2(bounds.position.x + halfVisible.x, bounds.end.y - halfVisible.y),
		"bottom_right": Vector2(bounds.end.x - halfVisible.x, bounds.end.y - halfVisible.y),
	}
	var cells := {
		"top_left": Vector2i(2, 2),
		"top_right": Vector2i(LARGE.x - 3, 2),
		"bottom_left": Vector2i(2, LARGE.y - 3),
		"bottom_right": Vector2i(LARGE.x - 3, LARGE.y - 3),
	}
	player.paused = true
	for key in ["top_left", "top_right", "bottom_left", "bottom_right"]:
		player.position = map.get_node("Map").map_to_local(Vector2i(cells[key]))
		await get_tree().process_frame
		await get_tree().process_frame
		var center := camera.get_screen_center_position()
		var expected: Vector2 = expectedCenters[key]
		print("camera extreme %s center=%s expected=%s" % [key, str(center), str(expected)])
		_check(center.distance_to(expected) <= 1.0, "%s camera center clamps to the camera boundary" % key)
	player.position = originalPosition
	player.paused = false
	await get_tree().process_frame
	await get_tree().process_frame


func _capture_camera_references(map) -> void:
	var player = map.getPlayer()
	var originalPosition: Vector2 = player.position
	player.paused = true
	var cells := [
		["camera_top_left", Vector2i(2, 2)],
		["camera_top_right", Vector2i(LARGE.x - 3, 2)],
		["camera_bottom_left", Vector2i(2, LARGE.y - 3)],
		["camera_bottom_right", Vector2i(LARGE.x - 3, LARGE.y - 3)],
	]
	for entry in cells:
		player.position = map.get_node("Map").map_to_local(Vector2i(entry[1]))
		await _capture_reference(str(entry[0]))
	player.position = originalPosition
	player.paused = false
	await get_tree().process_frame
	await get_tree().process_frame


func _capture_crossing_reference(map, direction: String, referenceName: String) -> void:
	var player = map.getPlayer()
	var originalPosition: Vector2 = player.position
	var openBorder: Dictionary = map.generatedChunks[map.currentChunk].openBorders[direction]
	player.position = map.get_node("Map").map_to_local(openBorder.halfwayTile)
	player.paused = true
	await _capture_reference(referenceName)
	player.position = originalPosition
	player.paused = false
	await get_tree().process_frame


func _capture_reference(referenceName: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(VISUAL_REFERENCE_DIR))
	var path := "%s/%s.png" % [ProjectSettings.globalize_path(VISUAL_REFERENCE_DIR), referenceName]
	var saved := image.save_png(path)
	print("visual reference %s size=%s result=%d" % [referenceName, str(image.get_size()), saved])
	_check(saved == OK, "captured visual reference %s" % referenceName)


func _make_tile_map() -> TileMap:
	var map := TileMap.new()
	map.set_script(LocationChunkScript)
	map.tile_set = TILESET
	return map


func _current_four_corner_bounds(map: TileMap, size: Vector2i) -> Rect2:
	var halfTile := Vector2(TILESET.tile_size) * 0.5
	var minimum := Vector2(INF, INF)
	var maximum := Vector2(-INF, -INF)
	for cell in GeometryScript.playableCorners(size):
		var point := Vector2(map.map_to_local(cell))
		minimum = Vector2(minf(minimum.x, point.x - halfTile.x), minf(minimum.y, point.y - halfTile.y))
		maximum = Vector2(maxf(maximum.x, point.x + halfTile.x), maxf(maximum.y, point.y + halfTile.y))
	return Rect2(minimum, maximum - minimum)


func _isInsideLarge(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < LARGE.x and cell.y < LARGE.y


func _all_cells(size: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for x in size.x:
		for y in size.y:
			cells.append(Vector2i(x, y))
	return cells


func _full_tile_bounds(map: TileMap, cells: Array) -> Rect2:
	var half := Vector2(TILESET.tile_size) * 0.5
	var offsets := [Vector2(-half.x, 0), Vector2(0, -half.y), Vector2(half.x, 0), Vector2(0, half.y)]
	var minimum := Vector2(INF, INF)
	var maximum := Vector2(-INF, -INF)
	for cellValue in cells:
		var cell: Vector2i = cellValue
		var center := Vector2(map.map_to_local(cell))
		for offsetValue in offsets:
			var point: Vector2 = center + offsetValue
			minimum = Vector2(minf(minimum.x, point.x), minf(minimum.y, point.y))
			maximum = Vector2(maxf(maximum.x, point.x), maxf(maximum.y, point.y))
	return Rect2(minimum, maximum - minimum)


func _find_nodes_with_path_fragment(root: Node, fragment: String) -> Array:
	var matches := []
	var stack := [root]
	while !stack.is_empty():
		var node: Node = stack.pop_back()
		if node.get_script() != null and str(node.get_script().resource_path).to_lower().contains(fragment):
			matches.append(node)
		for child in node.get_children():
			stack.append(child)
	return matches


func _find_route(session, minimumDepth: int) -> Array:
	var queue := [{ "chunk": session.entryChunk, "path": [] }]
	var visited := { session.entryChunk: true }
	var borders := ["right", "bottom", "left", "top"]
	while !queue.is_empty():
		var state: Dictionary = queue.pop_front()
		var chunk: Vector2i = state.chunk
		var path: Array = state.path
		if path.size() >= minimumDepth:
			return path
		var neighbors: Dictionary = session.openNeighbors(chunk)
		for border in borders:
			var neighborValue = neighbors.get(border, null)
			if !(neighborValue is Vector2i) or visited.has(neighborValue):
				continue
			visited[neighborValue] = true
			var nextPath: Array = path.duplicate()
			nextPath.append({ "chunk": neighborValue, "direction": border })
			queue.append({ "chunk": neighborValue, "path": nextPath })
	return []


func _await_ready(map) -> bool:
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline and is_instance_valid(map):
		if map.isResumeReady():
			return true
		await get_tree().process_frame
	return false


func _await_chunk(map, target: Vector2i) -> bool:
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline and is_instance_valid(map):
		if map.currentChunk == target and map.getTransitionState() == 0:
			return true
		await get_tree().process_frame
	return false


func _finish() -> void:
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _check(condition: bool, message: String) -> bool:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
	return condition

