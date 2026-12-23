extends Node

## Scene-run validation for the reusable discovered-chunk overview
## (Docs/System Design/Iterative/Generated Location Polish.md §11.1, §11.3).

const OverlayScene = preload("res://UI/Locations/LocationOverviewMap.tscn")
const GraphScript = preload("res://UI/Locations/LocationOverviewGraph.gd")
const LayoutScene = preload("res://Location/Location Generation/LocationMapLayoutGeneration.tscn")
const OverworldTemplateScene = preload("res://Overworld/OverworldTileChunkTemplate.tscn")
const BEHAVIOR_LAYOUT := [
	Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1),
	Vector2i(2, 1), Vector2i(1, 2), Vector2i(2, 2),
]

var failures := 0
var overlay
var map: LocationMapBase = null
var session = null
var closedCount := 0
var entryDecoration: Array = []


func _ready() -> void:
	overlay = OverlayScene.instantiate()
	add_child(overlay)
	overlay.closed.connect(func(): closedCount += 1)
	await get_tree().process_frame
	await get_tree().process_frame
	await _run()
	_cleanup()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _run() -> void:
	await _testEntryOnly()
	await _testPartialDiscoveryAndActions()
	await _testResumeDiscovery()
	await _testFullLayoutAtReferenceSize()
	await _testRealClearwaterLayout()
	await _testReopenStability()


func _testEntryOnly() -> void:
	print("--- Entry-only overview ---")
	_bind(_session(BEHAVIOR_LAYOUT, [Vector2i(0, 0)], Vector2i(0, 0)))
	_check(overlay.open(), "the overlay opens with the entry chunk discovered")
	await get_tree().process_frame
	_check(overlay.isOpen and overlay.visible, "the modal layer is open and visible")
	_check(overlay.graph.visibleNodeCount() == 1, "only the entry node is rendered")
	_check(overlay.graph.visibleEdgeCount() == 0, "an isolated entry node draws no edge")
	_check(overlay.graph.entryChunk == Vector2i.ZERO, "the entry/Overworld-exit chunk is marked")
	_check(!overlay.projection.hasPosition(Vector2i(1, 0)), "undiscovered chunks have no position")
	_check(overlay.graph.viewPositionFor(Vector2i(1, 0)) == Vector2.ZERO, "undiscovered chunks have no screen position")
	_check(overlay.titleLabel.text.contains("Overview Test"), "the title names the bound Location")
	var decoration = overlay.decorativeBackground
	entryDecoration = decoration.decorationSnapshot()
	_check(!entryDecoration.is_empty() and decoration.regenerateCount == 1, "the seeded decoration builds once for the session")
	_check(_backgroundUsesOverworldConfig(), "the decoration matches the Overworld tileset and tilemap configuration")
	_check(decoration.groundCoverageComplete(), "the entry-only Overworld ground tilemap covers the full map clip")
	_check(_nodesSeparated(0.5), "entry-only node visuals stay separated")
	_check(_highlightsSeparatedFromNodes(0.5), "entry-only highlight markers stay clear of the node")
	_check(_visibleInsideClip(), "the entry-only node and highlight fit the 640x360 map clip")


func _testPartialDiscoveryAndActions() -> void:
	print("\n--- Partial discovery, fit, zoom, pan and center ---")
	var initial = _session(BEHAVIOR_LAYOUT, [Vector2i(0, 0)], Vector2i(0, 0))
	_bind(initial)
	overlay.open()
	await get_tree().process_frame
	initial.currentChunk = Vector2i(1, 0)
	initial.discover(Vector2i(1, 0))
	initial.discover(Vector2i(0, 1))
	overlay.fitDiscovered()
	_check(overlay.graph.visibleNodeCount() == 3, "later discovery adds only the discovered nodes")
	_check(overlay.graph.visibleEdgeCount() == 2, "edges appear only between discovered neighbors")
	_check(overlay.graph.currentChunk == Vector2i(1, 0), "the refreshed current chunk is highlighted")
	_check(overlay.decorativeBackground.decorationSnapshot() == entryDecoration, "discovery adds no decoration topology")
	_check(overlay.decorativeBackground.regenerateCount == 1, "discovery does not regenerate decoration")
	initial.currentChunk = Vector2i(0, 1)
	map.currentChunk = Vector2i(0, 1)
	map.chunkArrived.emit(Vector2i(0, 1))
	_check(overlay.graph.currentChunk == Vector2i(0, 1), "a successful arrival refreshes the current highlight without new discovery")
	_check(_visibleInsideClip(), "partial discovery remains fitted inside the clip")

	var fitZoom: float = overlay.graph.getFitZoom()
	overlay.zoomIn()
	_check(overlay.graph.zoom > fitZoom, "the Zoom In control increases scale")
	overlay.zoomOut()
	_check(is_equal_approx(overlay.graph.zoom, fitZoom), "the Zoom Out control returns to fit scale")
	_press_action("MAP_ZOOM_IN")
	_check(overlay.graph.zoom > fitZoom, "MAP_ZOOM_IN zooms the overview")
	_press_action("MAP_ZOOM_OUT")
	_check(is_equal_approx(overlay.graph.zoom, fitZoom), "MAP_ZOOM_OUT returns to fit scale")

	overlay.graph.zoomAt(1.5, overlay.graph.size * 0.5)
	var beforePan: Vector2 = overlay.graph.panWorld
	var beforeGroundPosition: Vector2 = overlay.decorativeBackground.groundTiles.position
	_press_action("ui_right")
	var panDelta: Vector2 = overlay.graph.panWorld - beforePan
	_check(overlay.graph.panWorld != beforePan, "arrow panning moves the projection")
	_check(
		(overlay.decorativeBackground.groundTiles.position - beforeGroundPosition).is_equal_approx(-panDelta * overlay.graph.zoom),
		"the Overworld tilemap follows the graph pan"
	)
	_check(overlay.decorativeBackground.groundCoverageComplete(), "the Overworld tilemap stays covered after panning")
	_press_action("MAP_CENTER_PLAYER")
	var currentScreen: Vector2 = overlay.graph.viewPositionFor(initial.currentChunk)
	_check(currentScreen.distance_to(overlay.graph.size * 0.5) < 0.01, "MAP_CENTER_PLAYER centers the current chunk")

	overlay.graph.zoomAt(1000.0, overlay.graph.size * 0.5)
	_check(overlay.graph.zoom <= GraphScript.MAX_ZOOM + 0.0001, "zoom is clamped at the maximum")
	overlay.graph.zoomAt(0.00001, overlay.graph.size * 0.5)
	_check(overlay.graph.zoom >= GraphScript.MIN_ZOOM - 0.0001, "zoom stays above the absolute minimum")
	_check(is_equal_approx(overlay.graph.zoom, fitZoom), "zooming far out clamps at the fitted discovered content")
	overlay.fitDiscovered()
	overlay.graph.panBy(Vector2(100000.0, 100000.0))
	var contentBounds: Rect2 = overlay.projection.contentBounds(GraphScript.NODE_RADIUS)
	_check(
		overlay.graph.panWorld.x >= contentBounds.position.x and overlay.graph.panWorld.x <= contentBounds.end.x and
		overlay.graph.panWorld.y >= contentBounds.position.y and overlay.graph.panWorld.y <= contentBounds.end.y,
		"panning is clamped to the discovered content bounds"
	)
	overlay.graph.panBy(Vector2(-100000.0, -100000.0))
	_check(
		overlay.graph.panWorld.x >= contentBounds.position.x and overlay.graph.panWorld.x <= contentBounds.end.x and
		overlay.graph.panWorld.y >= contentBounds.position.y and overlay.graph.panWorld.y <= contentBounds.end.y,
		"panning clamps at every content edge"
	)
	_check(overlay.decorativeBackground.groundCoverageComplete(), "the Overworld tilemap stays covered at the pan limits")
	overlay.fitDiscovered()

	var beforeWheel: float = overlay.graph.zoom
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = overlay.graph.size * 0.5
	overlay.graph._gui_input(wheel)
	_check(overlay.graph.zoom > beforeWheel, "mouse-wheel zoom changes the map scale")

	overlay.zoomInButton.pressed.emit()
	_check(overlay.graph.zoom > beforeWheel, "the Zoom In button is wired")
	overlay.fitButton.pressed.emit()
	_check(is_equal_approx(overlay.graph.zoom, fitZoom), "the Fit button restores discovered bounds")
	overlay.centerButton.pressed.emit()
	_check(overlay.graph.viewPositionFor(initial.currentChunk).distance_to(overlay.graph.size * 0.5) < 0.01, "the Center button focuses the current chunk")

	closedCount = 0
	_press_action("ui_cancel")
	_check(!overlay.isOpen and !overlay.visible, "ui_cancel closes the overview")
	_check(closedCount == 1, "closing emits exactly once")


func _testResumeDiscovery() -> void:
	print("\n--- Resume reveals only persisted discovery ---")
	var original = _session(BEHAVIOR_LAYOUT, [Vector2i(0, 0), Vector2i(1, 0)], Vector2i(1, 0))
	var state: Dictionary = original.exportState()
	var restored = _session(BEHAVIOR_LAYOUT, [], Vector2i(0, 0))
	_check(bool(restored.importState(JSON.parse_string(JSON.stringify(state))).get("success", false)), "the overlay receives a restored session")
	_bind(restored)
	_check(overlay.open(), "the restored overview opens")
	await get_tree().process_frame
	_check(overlay.graph.visibleNodeCount() == 2, "resume renders exactly the persisted discovered chunks")
	_check(!overlay.projection.hasPosition(Vector2i(0, 1)), "resume reveals no undiscovered neighbor")
	_check(overlay.graph.visibleEdgeCount() == 1, "resume renders only the persisted connection")
	overlay.close()


func _testFullLayoutAtReferenceSize() -> void:
	print("\n--- Full current-Location discovery at 640x360 ---")
	var layout: Array = []
	for x in 7:
		for y in 11:
			layout.append(Vector2i(x, y))
	var fullDiscovery: Array = layout.duplicate()
	_bind(_session(layout, fullDiscovery, Vector2i(3, 5)))
	_check(overlay.open(), "the full 77-chunk overview opens")
	await get_tree().process_frame
	_check(overlay.graph.visibleNodeCount() == 77, "all 77 discovered chunks are rendered")
	_check(overlay.graph.visibleEdgeCount() == 136, "all 136 logical connections are rendered")
	_check(_visibleInsideClip(), "the full 77-chunk graph fits the reference-sized clip with full marker extents")
	_check(_nodesSeparated(0.5), "all 77 node visuals remain individually separated")
	_check(_edgesVisible(0.5), "all 136 edges remain visible between node visuals")
	_check(_highlightsSeparatedFromNodes(0.5), "the full-layout highlights stay clear of neighboring nodes")
	_check(overlay.mapClip.size.x > 500.0 and overlay.mapClip.size.y > 150.0, "the map clip fills the 640x360 panel")
	_check(overlay.decorativeBackground.decorationSnapshot() == entryDecoration, "the full layout keeps the same seeded decoration")
	_check(overlay.decorativeBackground.groundCoverageComplete(), "the full-layout Overworld ground tilemap covers the full map clip")
	_check(overlay.decorativeBackground.lastGroundTileCount > 0, "the full layout populates the Overworld ground tilemap")
	_check(overlay.projection.positionFor(Vector2i(0, 0)) != overlay.projection.positionFor(Vector2i(1, 0)), "full-layout offsets remain distinct")


func _testRealClearwaterLayout() -> void:
	print("\n--- Real seeded Clearwater full discovery at 640x360 ---")
	var generator = LayoutScene.instantiate()
	add_child(generator)
	await get_tree().process_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261210
	var layout: Array = generator.generateMapLayout("ClearwaterGrove", rng)
	generator.free()
	var current: Vector2i = layout[layout.size() / 2]
	_bind(_session(layout, layout.duplicate(), current))
	_check(overlay.open(), "the real seeded Clearwater overview opens")
	await get_tree().process_frame
	_check(overlay.graph.visibleNodeCount() == layout.size(), "every real discovered Clearwater chunk is rendered")
	_check(overlay.graph.visibleEdgeCount() > 0, "the real Clearwater layout renders its connections")
	_check(_visibleInsideClip(), "the real Clearwater graph fits the reference-sized clip with full marker extents")
	_check(_nodesSeparated(0.5), "the real Clearwater node visuals remain individually separated")
	_check(_edgesVisible(0.5), "the real Clearwater edges remain visible between node visuals")
	_check(_highlightsSeparatedFromNodes(0.5), "the real Clearwater highlights stay clear of neighboring nodes")
	_check(overlay.decorativeBackground.groundCoverageComplete(), "the real Clearwater Overworld ground tilemap covers the full map clip")
	overlay.close()


func _testReopenStability() -> void:
	print("\n--- Reopening preserves projection positions ---")
	var discovery := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]
	var stableSession = _session(BEHAVIOR_LAYOUT, discovery, Vector2i(1, 1))
	_bind(stableSession)
	overlay.open()
	await get_tree().process_frame
	var before: Dictionary = _projectionSnapshot()
	overlay.close()
	overlay.open()
	await get_tree().process_frame
	_check(_projectionSnapshot() == before, "closing and reopening keeps every seeded offset")
	_check(overlay.decorativeBackground.decorationSnapshot() == entryDecoration, "closing and reopening keeps the seeded decoration")
	_check(overlay.graph.currentChunk == Vector2i(1, 1), "reopening keeps the current chunk highlighted")
	overlay.close()


func _session(layout: Array, discovered: Array, current: Vector2i):
	var newSession = GeneratedLocationSession.create(
		"Overview Test", "ClearwaterGrove", "Clearwater Grove", Vector2i(32, 64))
	newSession.sessionSeed = 771122
	newSession.setLayout(layout)
	newSession.entryChunk = Vector2i.ZERO
	newSession.currentChunk = current
	for chunk in discovered:
		newSession.discover(chunk)
	return newSession


func _bind(boundSession) -> void:
	if overlay.isOpen:
		overlay.close()
	if map != null and is_instance_valid(map):
		overlay.bindLocation(null)
		map.free()
	session = boundSession
	map = LocationMapBase.new()
	map.session = session
	map.entryChunk = session.entryChunk
	map.currentChunk = session.currentChunk
	overlay.bindLocation(map)


func _backgroundUsesOverworldConfig() -> bool:
	var layer: TileMapLayer = overlay.decorativeBackground.groundTiles
	if layer == null or layer.tile_set == null:
		return false
	var template = OverworldTemplateScene.instantiate()
	var matches: bool = (
		layer.tile_set == template.tile_set and
		layer.y_sort_enabled == template.y_sort_enabled and
		layer.modulate.is_equal_approx(Color.WHITE)
	)
	template.free()
	return matches


func _visibleInsideClip() -> bool:
	var bounds := Rect2(Vector2.ZERO, overlay.graph.size)
	for chunk in overlay.projection.visibleChunks():
		var radius: float = overlay.graph.markerOuterRadius(chunk)
		var position: Vector2 = overlay.graph.viewPositionFor(chunk)
		if (
			position.x - radius < bounds.position.x or
			position.y - radius < bounds.position.y or
			position.x + radius > bounds.end.x or
			position.y + radius > bounds.end.y
		):
			return false
	return true


func _nodesSeparated(minimumGap: float) -> bool:
	var chunks: Array[Vector2i] = overlay.projection.visibleChunks()
	var minimumDistance: float = overlay.graph.nodeOuterRadius() * 2.0 + minimumGap
	for index in chunks.size():
		var first: Vector2 = overlay.graph.viewPositionFor(chunks[index])
		for other in range(index + 1, chunks.size()):
			if first.distance_to(overlay.graph.viewPositionFor(chunks[other])) < minimumDistance:
				return false
	return true


func _edgesVisible(minimumGap: float) -> bool:
	var minimumDistance: float = overlay.graph.nodeOuterRadius() * 2.0 + minimumGap
	if overlay.graph.edgeWidth() < GraphScript.MIN_EDGE_WIDTH:
		return false
	for edgeValue in overlay.projection.visibleEdges():
		var edge: Array = edgeValue
		var firstPosition: Vector2 = overlay.graph.viewPositionFor(edge[0])
		var secondPosition: Vector2 = overlay.graph.viewPositionFor(edge[1])
		if firstPosition.distance_to(secondPosition) < minimumDistance:
			return false
	return true


func _highlightsSeparatedFromNodes(minimumGap: float) -> bool:
	for chunk in overlay.projection.visibleChunks():
		if chunk != overlay.graph.entryChunk and chunk != overlay.graph.currentChunk:
			continue
		var highlightRadius: float = overlay.graph.markerOuterRadius(chunk)
		var highlightPosition: Vector2 = overlay.graph.viewPositionFor(chunk)
		for other in overlay.projection.visibleChunks():
			if other == chunk:
				continue
			var otherPosition: Vector2 = overlay.graph.viewPositionFor(other)
			if highlightPosition.distance_to(otherPosition) < highlightRadius + overlay.graph.nodeOuterRadius() + minimumGap:
				return false
	return true


func _projectionSnapshot() -> Dictionary:
	var positions := {}
	for chunk in overlay.projection.visibleChunks():
		positions[str(chunk)] = overlay.projection.positionFor(chunk)
	return positions


func _press_action(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	overlay._unhandled_input(event)


func _cleanup() -> void:
	if overlay.isOpen:
		overlay.close()
	overlay.bindLocation(null)
	if map != null and is_instance_valid(map):
		map.free()
	map = null


func _check(condition: bool, message: String) -> bool:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
	return condition

