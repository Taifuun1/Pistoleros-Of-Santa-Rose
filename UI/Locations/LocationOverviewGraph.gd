class_name LocationOverviewGraph
extends Control

## Draws the discovered generated-Location graph
## (Docs/System Design/Iterative/Generated Location Polish.md §11.1).
##
## The projection owns logical positions; this control only applies the current
## view transform and draws discovered nodes and edges.

signal viewChanged

const NODE_RADIUS := 7.0
const ENTRY_MARKER_RADIUS := 4.0
const EDGE_WIDTH := 2.0
const FIT_PADDING := 28.0
const MIN_ZOOM := 0.015
const MAX_ZOOM := 4.0
const ZOOM_STEP := 1.35
const KEYBOARD_PAN_PIXELS := 48.0
const EDGE_COLOR := Color(0.80, 0.70, 0.48, 0.72)
const NODE_COLOR := Color(0.88, 0.78, 0.55)
const CURRENT_COLOR := Color(0.94, 0.36, 0.20)
const ENTRY_COLOR := Color(0.96, 0.96, 0.88)
const OUTLINE_COLOR := Color(0.16, 0.13, 0.10, 0.9)

var projection = null
var currentChunk := Vector2i.ZERO
var entryChunk := Vector2i.ZERO
## Pixels per projection unit.
var zoom := 1.0
## Projection-space point shown at the center of the clip.
var panWorld := Vector2.ZERO

var _fitZoom := 1.0
var _dragging := false


func setGraph(graphProjection, graphCurrent: Vector2i, graphEntry: Vector2i) -> void:
	projection = graphProjection
	currentChunk = graphCurrent
	entryChunk = graphEntry
	queue_redraw()
	viewChanged.emit()


func setCurrentChunk(chunk: Vector2i) -> void:
	currentChunk = chunk
	queue_redraw()


func visibleNodeCount() -> int:
	return projection.visibleChunks().size() if projection != null else 0


func visibleEdgeCount() -> int:
	return projection.visibleEdges().size() if projection != null else 0


func fitTo(bounds: Rect2, padding: float = FIT_PADDING) -> void:
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0 or size.x <= 0.0 or size.y <= 0.0:
		return
	var usable := Vector2(
		maxf(size.x - padding * 2.0, 1.0),
		maxf(size.y - padding * 2.0, 1.0)
	)
	_fitZoom = minf(usable.x / bounds.size.x, usable.y / bounds.size.y)
	zoom = clampf(_fitZoom, MIN_ZOOM, MAX_ZOOM)
	panWorld = bounds.get_center()
	_clampPan()
	queue_redraw()
	viewChanged.emit()


func fitDiscovered() -> void:
	if projection == null:
		return
	fitTo(projection.contentBounds(NODE_RADIUS))


func centerOn(chunk: Vector2i) -> void:
	if projection == null or !projection.hasPosition(chunk):
		return
	panWorld = projection.positionFor(chunk)
	_clampPan()
	queue_redraw()
	viewChanged.emit()


func zoomBy(factor: float) -> void:
	zoomAt(factor, size * 0.5)


## Zoom around a local screen position so the point under the cursor stays put.
func zoomAt(factor: float, screenPosition: Vector2) -> void:
	if projection == null or factor <= 0.0:
		return
	var anchorWorld := screenToWorld(screenPosition)
	zoom = clampf(zoom * factor, MIN_ZOOM, MAX_ZOOM)
	if zoom <= 0.0:
		return
	panWorld = anchorWorld - (screenPosition - size * 0.5) / zoom
	_clampPan()
	queue_redraw()
	viewChanged.emit()


func panBy(screenDelta: Vector2) -> void:
	if projection == null or zoom <= 0.0:
		return
	panWorld -= screenDelta / zoom
	_clampPan()
	queue_redraw()
	viewChanged.emit()


func viewPositionFor(chunk: Vector2i) -> Vector2:
	if projection == null or !projection.hasPosition(chunk):
		return Vector2.ZERO
	return size * 0.5 + (projection.positionFor(chunk) - panWorld) * zoom


func screenToWorld(screenPosition: Vector2) -> Vector2:
	if zoom <= 0.0:
		return panWorld
	return panWorld + (screenPosition - size * 0.5) / zoom


func getFitZoom() -> float:
	return _fitZoom


func _clampPan() -> void:
	if projection == null:
		return
	var bounds: Rect2 = projection.contentBounds(NODE_RADIUS)
	if bounds.size.x <= 0.0 and bounds.size.y <= 0.0:
		return
	panWorld.x = clampf(panWorld.x, bounds.position.x, bounds.end.x)
	panWorld.y = clampf(panWorld.y, bounds.position.y, bounds.end.y)


func _gui_input(event: InputEvent) -> void:
	if projection == null:
		return
	if event is InputEventMouseButton:
		var buttonEvent := event as InputEventMouseButton
		if buttonEvent.pressed and buttonEvent.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoomAt(ZOOM_STEP, buttonEvent.position)
			accept_event()
		elif buttonEvent.pressed and buttonEvent.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoomAt(1.0 / ZOOM_STEP, buttonEvent.position)
			accept_event()
		elif buttonEvent.button_index == MOUSE_BUTTON_LEFT:
			_dragging = buttonEvent.pressed
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		panBy((event as InputEventMouseMotion).relative)
		accept_event()


func _draw() -> void:
	if projection == null:
		return
	var viewBounds := Rect2(Vector2.ZERO, size)
	var visible := {}
	for chunk in projection.visibleChunks():
		visible[chunk] = true
	for edgeValue in projection.visibleEdges():
		var edge: Array = edgeValue
		var first: Vector2i = edge[0]
		var second: Vector2i = edge[1]
		if !visible.has(first) or !visible.has(second):
			continue
		draw_line(viewPositionFor(first), viewPositionFor(second), EDGE_COLOR, EDGE_WIDTH, true)
	for chunk in projection.visibleChunks():
		var position := viewPositionFor(chunk)
		if !viewBounds.grow(NODE_RADIUS + 6.0).has_point(position):
			continue
		draw_circle(position, NODE_RADIUS + 1.5, OUTLINE_COLOR)
		draw_circle(position, NODE_RADIUS, NODE_COLOR)
		if chunk == entryChunk:
			_drawEntryMarker(position)
		if chunk == currentChunk:
			draw_arc(position, NODE_RADIUS + 5.0, 0.0, TAU, 32, CURRENT_COLOR, 2.5, true)


func _drawEntryMarker(position: Vector2) -> void:
	var radius := NODE_RADIUS + ENTRY_MARKER_RADIUS
	var points := PackedVector2Array([
		position + Vector2(0.0, -radius),
		position + Vector2(radius, 0.0),
		position + Vector2(0.0, radius),
		position + Vector2(-radius, 0.0),
		position + Vector2(0.0, -radius),
	])
	draw_polyline(points, ENTRY_COLOR, 1.5, true)
