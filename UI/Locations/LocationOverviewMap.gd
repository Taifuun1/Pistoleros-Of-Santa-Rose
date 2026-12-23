class_name LocationOverviewMap
extends CanvasLayer

## Reusable discovered-chunk overview for one generated Location
## (Docs/System Design/Iterative/Generated Location Polish.md §11.1).
##
## The layer renders only persisted session discovery. Modal ownership and
## gameplay blocking belong to LocationMapBase; this control owns the map view,
## input and close lifecycle.

signal opened
signal closed

const ProjectionScript = preload("res://UI/Locations/LocationOverviewProjection.gd")
const GraphScript = preload("res://UI/Locations/LocationOverviewGraph.gd")
const CHUNK_SPACING := Vector2(72.0, 56.0)
const FIT_PADDING := 28.0
const ZOOM_STEP := 1.35

var isOpen := false
var locationMap: LocationMapBase = null
var session = null
var projection = null

@onready var modalControl: Control = $ModalControl
@onready var dimmer: ColorRect = $ModalControl/Dimmer
@onready var panel: PanelContainer = $ModalControl/Panel
@onready var titleLabel: Label = $ModalControl/Panel/Margin/VBox/Header/Title
@onready var closeButton: Button = $ModalControl/Panel/Margin/VBox/Header/Close
@onready var mapClip: Control = $ModalControl/Panel/Margin/VBox/MapClip
@onready var mapContent: Control = $ModalControl/Panel/Margin/VBox/MapClip/MapContent
@onready var decorativeBackground: Control = $ModalControl/Panel/Margin/VBox/MapClip/MapContent/DecorativeBackground
@onready var graph = $ModalControl/Panel/Margin/VBox/MapClip/MapContent/GraphControl
@onready var zoomOutButton: Button = $ModalControl/Panel/Margin/VBox/Footer/ZoomOut
@onready var zoomInButton: Button = $ModalControl/Panel/Margin/VBox/Footer/ZoomIn
@onready var fitButton: Button = $ModalControl/Panel/Margin/VBox/Footer/Fit
@onready var centerButton: Button = $ModalControl/Panel/Margin/VBox/Footer/Center


func _ready() -> void:
	visible = false
	projection = ProjectionScript.new()
	closeButton.pressed.connect(close)
	zoomOutButton.pressed.connect(zoomOut)
	zoomInButton.pressed.connect(zoomIn)
	fitButton.pressed.connect(fitDiscovered)
	centerButton.pressed.connect(centerCurrentChunk)


func _exit_tree() -> void:
	_disconnectSources()


## @param locationMap the generated Location whose session this overlay presents.
func bindLocation(locationMap: LocationMapBase) -> void:
	_disconnectSources()
	self.locationMap = locationMap
	session = null
	if locationMap != null:
		session = locationMap.getCurrentSession()
		if session == null:
			session = locationMap.session
		locationMap.chunkArrived.connect(_onChunkArrived)
	if session != null and session.has_signal("chunkDiscovered"):
		session.chunkDiscovered.connect(_onChunkDiscovered)
	if decorativeBackground != null and decorativeBackground.has_method("bind"):
		decorativeBackground.bind(graph, str(session.instanceId) if session != null else "")
	_refreshTitle()
	refreshDiscovery()
	if isOpen:
		fitDiscovered()


func open() -> bool:
	if isOpen or locationMap == null or session == null:
		return false
	refreshDiscovery()
	if graph.visibleNodeCount() == 0:
		return false
	isOpen = true
	visible = true
	if decorativeBackground != null and decorativeBackground.has_method("refreshGroundTiles"):
		decorativeBackground.refreshGroundTiles()
	fitDiscovered()
	graph.grab_focus()
	opened.emit()
	call_deferred("_fitAfterOpen")
	return true


func _fitAfterOpen() -> void:
	if !isOpen:
		return
	await get_tree().process_frame
	if isOpen:
		fitDiscovered()


func close() -> void:
	if !isOpen:
		return
	isOpen = false
	visible = false
	var focusOwner := get_viewport().gui_get_focus_owner()
	if focusOwner != null:
		focusOwner.release_focus()
	closed.emit()


## Rebuilds the cached projection from persisted discovery. While open, a new
## discovery updates the graph without resetting the player's pan/zoom.
func refreshDiscovery() -> void:
	if session == null:
		projection.rebuild("", [], {}, CHUNK_SPACING)
		graph.setGraph(projection, Vector2i.ZERO, Vector2i.ZERO)
		return
	var hadNodes: bool = graph.visibleNodeCount() > 0
	projection.rebuild(
		str(session.instanceId),
		session.layoutChunks,
		session.discoveredChunks,
		CHUNK_SPACING
	)
	graph.setGraph(projection, session.currentChunk, session.entryChunk)
	if isOpen and !hadNodes and graph.visibleNodeCount() > 0:
		fitDiscovered()


func fitDiscovered() -> void:
	if projection == null or projection.visibleChunks().is_empty():
		return
	graph.fitTo(projection.contentBounds(GraphScript.NODE_RADIUS), graph.fitPadding())


func centerCurrentChunk() -> void:
	if session == null:
		return
	graph.setCurrentChunk(session.currentChunk)
	graph.centerOn(session.currentChunk)


func refreshCurrentChunk() -> void:
	if session == null:
		return
	graph.setCurrentChunk(session.currentChunk)
	queueRedraw()


func zoomIn() -> void:
	graph.zoomBy(ZOOM_STEP)


func zoomOut() -> void:
	graph.zoomBy(1.0 / ZOOM_STEP)


func queueRedraw() -> void:
	graph.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if InputMap.has_action("TOGGLE_LOCATION_MAP") and event.is_action_pressed("TOGGLE_LOCATION_MAP"):
		if isOpen:
			get_viewport().set_input_as_handled()
			close()
			return
		if locationMap != null and locationMap.has_method("toggleOverview") and bool(locationMap.toggleOverview()):
			get_viewport().set_input_as_handled()
		return
	if !isOpen:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
		return
	if event.is_action_pressed("MAP_ZOOM_IN"):
		get_viewport().set_input_as_handled()
		zoomIn()
		return
	if event.is_action_pressed("MAP_ZOOM_OUT"):
		get_viewport().set_input_as_handled()
		zoomOut()
		return
	if event.is_action_pressed("MAP_CENTER_PLAYER"):
		get_viewport().set_input_as_handled()
		centerCurrentChunk()
		return
	if event.is_action_pressed("ui_left"):
		get_viewport().set_input_as_handled()
		graph.panBy(Vector2(GraphScript.KEYBOARD_PAN_PIXELS, 0.0))
	elif event.is_action_pressed("ui_right"):
		get_viewport().set_input_as_handled()
		graph.panBy(Vector2(-GraphScript.KEYBOARD_PAN_PIXELS, 0.0))
	elif event.is_action_pressed("ui_up"):
		get_viewport().set_input_as_handled()
		graph.panBy(Vector2(0.0, GraphScript.KEYBOARD_PAN_PIXELS))
	elif event.is_action_pressed("ui_down"):
		get_viewport().set_input_as_handled()
		graph.panBy(Vector2(0.0, -GraphScript.KEYBOARD_PAN_PIXELS))


func _onChunkDiscovered(_chunk: Vector2i) -> void:
	refreshDiscovery()


func _onChunkArrived(chunk: Vector2i) -> void:
	graph.setCurrentChunk(chunk)


func _refreshTitle() -> void:
	if titleLabel == null:
		return
	var locationName := ""
	if session != null:
		locationName = str(session.locationId).strip_edges()
	titleLabel.text = "Explored chunks" if locationName.is_empty() else "Explored chunks: %s" % locationName


func _disconnectSources() -> void:
	if locationMap != null and is_instance_valid(locationMap) and locationMap.has_signal("chunkArrived"):
		var arrivalCallback := Callable(self, "_onChunkArrived")
		if locationMap.is_connected("chunkArrived", arrivalCallback):
			locationMap.disconnect("chunkArrived", arrivalCallback)
	if session != null and is_instance_valid(session) and session.has_signal("chunkDiscovered"):
		var callback := Callable(self, "_onChunkDiscovered")
		if session.is_connected("chunkDiscovered", callback):
			session.disconnect("chunkDiscovered", callback)

