extends JournalTab

## Journal Overworld map tab (Docs/System Design/Journal/Overworld Map.md,
## runtime section): pan/zoom over the checked-in generated base map with
## constant-size POI/player markers. All geometry goes through the shared
## OverworldCoordinates/OverworldMapProjection; this tab never decodes
## chunks and never bakes anything. Player positions come from an injectable
## provider (the default reads the Overworld autoload's exact live/last-known
## state); quest markers come from an injectable provider (the default reads
## Quests.getCurrentMapMarkers()) and refresh on the quest service's change
## signal while the tab is active.

const MAP_DATA_PATH := "res://Data/Overworld/OverworldMapData.tres"
const GENERATOR_COMMAND := "godot --headless --path . --script res://Tools/GenerateOverworldMap.gd"
## Code-drawn placeholder Location/player markers; quest markers use the
## dedicated Current quest icon.
const QUEST_CURRENT_ICON := preload("res://Assets/Journal/CurrentQuestIcon.png")
const LOCATION_MARKER_COLOR := Color(0.96, 0.83, 0.55)
const PLAYER_MARKER_COLOR := Color(0.85, 0.25, 0.15)
const SECRET_LOCATION_MARKER_COLOR := Color(0.98, 0.66, 0.2)
const SECRET_ITEM_MARKER_COLOR := Color(0.45, 0.86, 0.66)
## Active Clearwater Grove expedition Locations use their own round glyph so they
## are never mistaken for permanent Locations or quest badges.
const EXPEDITION_MARKER_COLOR := Color(0.55, 0.85, 0.4)
const EXPEDITION_LOCATION_KIND := "Clearwater Grove"
const MARKER_PIXELS := 12
const PLAYER_REFRESH_SECONDS := 0.1
const KEYBOARD_PAN_PIXELS := 48.0
const ZOOM_STEP := 1.25
const MAX_ZOOM_FROM_FIT := 16.0
## Use the generalized overview while the map is at or below this multiple of
## fit scale; zooming past it switches to the detailed texture.
const OVERVIEW_MAX_FIT_MULTIPLE := 2.5
## Margin of the overlaid shortcut buttons from the tab's top-left corner.
const CONTROL_MARGIN := 3

## Position provider contract: -> { "valid": bool, "world_position":
## Vector2 (shared Overworld/MergedTiles frame), "is_live": bool }.
var positionProvider: Callable = Callable()
## Quest marker provider contract: -> Array[Dictionary] with
## { "quest_id": String, "objective_id": String, "target_id": String
## (stable Location/key-point id), "icon": "quest_current" }.
var questMarkerProvider: Callable = Callable()
## Optional quest-state signal source injection for tests. Null resolves
## /root/Quests; only the active tab listens.
var questStateSource: Node = null

## Active expedition marker provider contract: -> Array[Dictionary] with
## { "location_id": String, "anchor_chunk": Vector2i, "anchor_tile": Vector2i }.
## Null/empty means no expedition is active, so no markers appear.
var expeditionProvider: Callable = Callable()
## Optional expedition-state signal source injection for tests. Null resolves
## /root/TrailExpedition; only the active tab listens.
var expeditionStateSource: Node = null

## Discovery service providing revealed secret ids and secret marker input.
## Null resolves /root/Discovery; tests inject a fake.
var discoveryProvider: Node = null
## Optional separate node exposing the discoveryChanged signal (defaults to
## discoveryProvider, following the questStateSource lifecycle).
var discoveryStateSource: Node = null
## Data path is a var so failure states can be tested without the manifest.
var mapDataPath := MAP_DATA_PATH
var mapData: OverworldMapData = null

var projection: OverworldMapProjection = null
var coordinates: OverworldCoordinates = null

var _built := false
var _view: Control = null
var _mapClip: Control = null
var _mapContent: Control = null
var _baseMap: TextureRect = null
var _markerLayer: Control = null
var _selectionPanel: PanelContainer = null
var _selectionLabel: Label = null
var _playerMarker: TextureButton = null
var _playerPulse: Tween = null
var _refreshTimer: Timer = null
var _locationMarkers := {}
var _secretItemMarkers := {}
var _questMarkers := {}
var _expeditionMarkers := {}
var _markerTextures := {}
var _connectedQuestStateSource: Node = null
var _connectedDiscoveryStateSource: Node = null
var _connectedExpeditionStateSource: Node = null
## Location ids in image order (left to right, then top to bottom) for
## keyboard/controller POI cycling.
var _poiFocusOrder: Array = []
var _poiFocusIndex := -1
var _fitScale := 1.0
var _mapScale := 1.0
var _dragging := false
var _dragLastMouse := Vector2.ZERO
var _interacted := false


func refreshTab() -> void:
	if mapData == null:
		mapData = _loadMapData()
	if mapData == null:
		push_warning("Overworld map data needs regeneration; run: " + GENERATOR_COMMAND)
		_disposeView()
		showStateMessage()
		return
	if projection == null or coordinates == null:
		projection = OverworldMapProjection.new(mapData.cell_min, mapData.cell_max, mapData.map_orientation)
		coordinates = OverworldCoordinates.makeHeadless()
	if !_built:
		_buildView()
	_refreshDiscoveryMarkers()
	_refreshQuestMarkers()
	_refreshExpeditionMarkers()
	if active:
		_startRuntime()
	_refreshPlayerMarker()


func setTabActive(tabActive: bool) -> void:
	super.setTabActive(tabActive)
	if !_built:
		return
	if tabActive:
		_startRuntime()
	else:
		_stopRuntime()


## Location/POI navigation path (keyboard POI cycling and Location inspection).
func focusTarget(targetId: String) -> void:
	if !_built:
		return
	var marker: TextureButton = _poiMarker(targetId)
	if marker == null:
		return
	_centerOnImagePosition(marker.get_meta("image_position"))
	_selectMarker(marker, _poiKindText(targetId))


## "Show on map" navigation path: focuses the exact quest/objective badge.
## Never falls back to a same-anchor Location or another objective. Returns
## false without moving the map when the marker is absent.
func focusQuestTarget(request: Dictionary) -> bool:
	if !_built or _mapContent == null:
		return false
	var questId := str(request.get("quest_id", ""))
	var objectiveId := str(request.get("objective_id", ""))
	var targetId := str(request.get("target_id", ""))
	if questId.is_empty() or objectiveId.is_empty() or targetId.is_empty():
		return false
	var marker: TextureButton = _questMarkers.get(_questMarkerKey(questId, objectiveId))
	if marker == null:
		return false
	_centerOnImagePosition(marker.get_meta("image_position"))
	_selectMarker(marker, "Quest target")
	return true


## Stable marker identity: target ids are not unique (multiple objectives may
## share a Location anchor). Quest/objective ids are validated identifiers.
func _questMarkerKey(questId: String, objectiveId: String) -> String:
	return questId + ":" + objectiveId


## Shell focus handoff contract (Journal): the control that receives
## keyboard/controller focus when the shell moves down from the tab bar into
## this tab's content. Null means the tab has no focusable content (for example
## the map's regeneration state), so the shell keeps its default traversal.
func getFocusTarget() -> Control:
	return _mapClip if _built else null


## Locations in image order (left to right, then top to bottom) so keyboard and
## controller POI cycling is predictable and independent of authoring order.
## Only POIs the player can currently see join the cycle: always-visible
## Locations plus revealed secret Locations and secret items.
func _buildPoiFocusOrder() -> void:
	_poiFocusOrder = []
	_poiFocusIndex = -1
	if mapData == null:
		return
	var positions := {}
	for location in mapData.locations:
		var marker: TextureButton = _locationMarkers.get(location["id"])
		if marker == null or !marker.visible:
			continue
		_poiFocusOrder.append(location["id"])
		positions[location["id"]] = marker.get_meta("image_position")
	for targetId in _secretItemMarkers:
		var marker: TextureButton = _secretItemMarkers[targetId]
		if marker == null or !is_instance_valid(marker):
			continue
		_poiFocusOrder.append(targetId)
		positions[targetId] = marker.get_meta("image_position")
	for targetId in _expeditionMarkers:
		var marker: TextureButton = _expeditionMarkers[targetId]
		if marker == null or !is_instance_valid(marker):
			continue
		_poiFocusOrder.append(targetId)
		positions[targetId] = marker.get_meta("image_position")
	_poiFocusOrder.sort_custom(func(a, b):
		var positionA: Vector2 = positions[a]
		var positionB: Vector2 = positions[b]
		if !is_equal_approx(positionA.x, positionB.x):
			return positionA.x < positionB.x
		return positionA.y < positionB.y
	)


## The marker a POI id currently resolves to, or null when it is not visible.
func _poiMarker(targetId: String) -> TextureButton:
	var locationMarker: TextureButton = _locationMarkers.get(targetId)
	if locationMarker != null:
		return locationMarker if locationMarker.visible else null
	var expeditionMarker: TextureButton = _expeditionMarkers.get(targetId)
	if expeditionMarker != null:
		return expeditionMarker
	var secretMarker: TextureButton = _secretItemMarkers.get(targetId)
	return secretMarker if secretMarker != null and is_instance_valid(secretMarker) else null


func _poiKindText(targetId: String) -> String:
	for location in mapData.locations:
		if location["id"] == targetId:
			return _locationKindText(location)
	if _expeditionMarkers.has(targetId):
		return EXPEDITION_LOCATION_KIND
	return "Secret cache"


## Cycle through the POIs and reuse focusTarget() so centering, selection and
## the label all follow one path. Wraps around at both ends.
func _focusRelativePoi(step: int) -> void:
	if _poiFocusOrder.is_empty():
		return
	if _poiFocusIndex < 0:
		_poiFocusIndex = 0 if step > 0 else _poiFocusOrder.size() - 1
	else:
		_poiFocusIndex = wrapi(_poiFocusIndex + step, 0, _poiFocusOrder.size())
	focusTarget(_poiFocusOrder[_poiFocusIndex])


func _loadMapData() -> OverworldMapData:
	if !ResourceLoader.exists(mapDataPath):
		return null
	var data = load(mapDataPath)
	if data == null or !(data is OverworldMapData) or !_isMapDataValid(data):
		return null
	return data


## Validates every runtime transform input and each POI anchor. A corrupt
## manifest fails closed instead of placing only some markers incorrectly.
func _isMapDataValid(data: OverworldMapData) -> bool:
	if data.format_version != OverworldMapData.FORMAT_VERSION or data.texture == null:
		return false
	if !OverworldMapProjection.isKnownOrientation(data.map_orientation):
		return false
	if data.image_size.x <= 0 or data.image_size.y <= 0:
		return false
	if Vector2i(data.texture.get_size()) != data.image_size:
		return false
	if data.cell_max.x < data.cell_min.x or data.cell_max.y < data.cell_min.y:
		return false
	if data.overview_texture != null:
		if data.overview_image_size.x <= 0 or data.overview_image_size.y <= 0:
			return false
		if Vector2i(data.overview_texture.get_size()) != data.overview_image_size:
			return false
		# The overview shares the detailed map's coordinate space, so it must
		# divide image_size exactly.
		if data.image_size.x % data.overview_image_size.x != 0 or data.image_size.y % data.overview_image_size.y != 0:
			return false
	var mapProjection := OverworldMapProjection.new(data.cell_min, data.cell_max, data.map_orientation)
	if mapProjection.imageSize != data.image_size:
		return false
	if !data.map_origin.is_equal_approx(mapProjection.mapOrigin):
		return false
	if !data.pixels_per_cell.is_equal_approx(mapProjection.pixelsPerCell):
		return false
	if data.chunk_grid.size.x <= 0 or data.chunk_grid.size.y <= 0:
		return false
	var locationIds := {}
	for location in data.locations:
		if typeof(location.get("id")) != TYPE_STRING or location["id"].is_empty():
			return false
		if locationIds.has(location["id"]):
			return false
		locationIds[location["id"]] = true
		if typeof(location.get("display_name")) != TYPE_STRING:
			return false
		if typeof(location.get("chunk")) != TYPE_VECTOR2I or typeof(location.get("tile")) != TYPE_VECTOR2I:
			return false
		if typeof(location.get("cell")) != TYPE_VECTOR2I or typeof(location.get("image_position")) != TYPE_VECTOR2:
			return false
		if !mapProjection.hasCell(location["cell"]):
			return false
		if !location["image_position"].is_equal_approx(mapProjection.cellToImage(location["cell"])):
			return false
		# Optional discovery metadata must be coherent when present.
		if location.has("map_visibility") and !OverworldMapData.SUPPORTED_VISIBILITIES.has(str(location["map_visibility"])):
			return false
		if OverworldMapData.isSecretLocation(location) and str(location.get("secret_id", "")) == "":
			return false
	return true


## Default player position provider: the Overworld autoload's live/last-known
## state (Docs/System Design/Journal/Overworld Map.md, player position
## provider). The autoload is resolved by path so this script stays loadable
## without project autoloads (headless tests).
func _defaultPositionProvider() -> Dictionary:
	if !is_inside_tree():
		return { "valid": false, "world_position": Vector2.ZERO, "is_live": false }
	var overworldAutoload = get_tree().root.get_node_or_null("Overworld")
	if overworldAutoload == null or !overworldAutoload.has_method("getOverworldMapPosition"):
		return { "valid": false, "world_position": Vector2.ZERO, "is_live": false }
	return overworldAutoload.getOverworldMapPosition()


## Default quest marker provider: the authoritative Quests service. The
## autoload is resolved by path so this script stays loadable without project
## autoloads (headless tests).
func _defaultQuestMarkerProvider() -> Array:
	if !is_inside_tree():
		return []
	var questsAutoload = get_tree().root.get_node_or_null("Quests")
	if questsAutoload == null or !questsAutoload.has_method("getCurrentMapMarkers"):
		return []
	return questsAutoload.getCurrentMapMarkers()


## Default expedition marker provider: the active Trail expedition's saved
## descriptors. Resolved by path so the tab stays loadable without autoloads.
func _defaultExpeditionProvider() -> Array:
	if !is_inside_tree():
		return []
	var expedition = get_tree().root.get_node_or_null("TrailExpedition")
	if expedition == null or !expedition.has_method("getLocationDescriptors"):
		return []
	return expedition.getLocationDescriptors()


## Detailed map while zoomed in, generalized overview while zoomed out: the
## overview's larger terrain masses survive the fit-scale downsample instead of
## averaging into tile-level speckle. Both textures share map_origin and the
## same image coordinate space (the overview is drawn at image_size /
## overview_image_size), so markers never move when the texture switches.
func _applyBaseTexture() -> void:
	if _baseMap == null or mapData == null or mapData.texture == null:
		return
	var useOverview := mapData.overview_texture != null and _mapScale <= _fitScale * OVERVIEW_MAX_FIT_MULTIPLE
	var texture: Texture2D = mapData.overview_texture if useOverview else mapData.texture
	if _baseMap.texture != texture:
		_baseMap.texture = texture
	_baseMap.scale = Vector2(mapData.image_size) / Vector2(texture.get_size())


func _resolvePositionProvider() -> Callable:
	return positionProvider if positionProvider.is_valid() else Callable(self, "_defaultPositionProvider")


func _resolveQuestMarkerProvider() -> Callable:
	return questMarkerProvider if questMarkerProvider.is_valid() else Callable(self, "_defaultQuestMarkerProvider")


func _resolveExpeditionProvider() -> Callable:
	return expeditionProvider if expeditionProvider.is_valid() else Callable(self, "_defaultExpeditionProvider")


func _resolveExpeditionStateSource() -> Node:
	if expeditionStateSource != null:
		return expeditionStateSource
	if !is_inside_tree():
		return null
	return get_tree().root.get_node_or_null("TrailExpedition")


func _resolveQuestStateSource() -> Node:
	if questStateSource != null:
		return questStateSource
	if !is_inside_tree():
		return null
	return get_tree().root.get_node_or_null("Quests")


## The map view is built in code once from the manifest; repeated activations
## refresh only markers (never duplicates). Structure per the map doc:
## MapClip(MapContent(BaseMap, MarkerLayer)) filling the tab, with MapControls
## overlaid on top of it plus a selection panel.
func _buildView() -> void:
	_disposeView()
	_view = Control.new()
	_view.name = "MapView"
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_view)

	_mapClip = Control.new()
	_mapClip.name = "MapClip"
	_mapClip.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mapClip.clip_contents = true
	_mapClip.focus_mode = Control.FOCUS_ALL
	_mapClip.gui_input.connect(_onMapClipGuiInput)
	_mapClip.resized.connect(_onMapClipResized)
	_view.add_child(_mapClip)

	_mapContent = Control.new()
	_mapContent.name = "MapContent"
	_mapClip.add_child(_mapContent)

	_baseMap = TextureRect.new()
	_baseMap.name = "BaseMap"
	# Purely visual: the map clip owns all map input.
	_baseMap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_baseMap.texture = mapData.texture
	_mapContent.add_child(_baseMap)
	_applyBaseTexture()

	_markerLayer = Control.new()
	_markerLayer.name = "MarkerLayer"
	_mapContent.add_child(_markerLayer)

	_selectionPanel = PanelContainer.new()
	_selectionPanel.name = "SelectionPanel"
	_selectionPanel.anchor_left = 0.5
	_selectionPanel.anchor_right = 0.5
	_selectionPanel.anchor_top = 1.0
	_selectionPanel.anchor_bottom = 1.0
	_selectionPanel.offset_left = -80
	_selectionPanel.offset_right = 80
	_selectionPanel.offset_top = -22
	_selectionPanel.offset_bottom = -6
	_selectionPanel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mapClip.add_child(_selectionPanel)
	_selectionLabel = Label.new()
	_selectionLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_selectionPanel.add_child(_selectionLabel)
	_selectionPanel.visible = false

	_refreshTimer = Timer.new()
	_refreshTimer.wait_time = PLAYER_REFRESH_SECONDS
	_refreshTimer.timeout.connect(_refreshPlayerMarker)
	add_child(_refreshTimer)

	# Controls overlay the map (added after MapClip so they draw on top) so the
	# map itself uses the whole tab content area.
	var controls := HBoxContainer.new()
	controls.name = "MapControls"
	controls.set_anchors_preset(Control.PRESET_TOP_LEFT)
	controls.position = Vector2(CONTROL_MARGIN, CONTROL_MARGIN)
	controls.add_theme_constant_override("separation", 2)
	_view.add_child(controls)
	_addControlButton(controls, "-", "Zoom out", _zoomOut)
	_addControlButton(controls, "+", "Zoom in", _zoomIn)
	_addControlButton(controls, "Fit", "Fit the whole map", _fitMap)
	_addControlButton(controls, "Center", "Center on the player", _centerOnPlayer)

	for location in mapData.locations:
		_addLocationMarker(location)
	_refreshDiscoveryMarkers()
	_playerMarker = _addMarker(_markerTexture("player"), Vector2.ZERO, "Last known position")
	_playerMarker.visible = false
	_buildPoiFocusOrder()
	_built = true
	_interacted = false
	_fitMap.call_deferred()


func _addControlButton(parent: Control, text: String, tooltip: String, handler: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tooltip
	# Map shortcut buttons never join keyboard/controller focus traversal:
	# arrows must stay map panning, not hop between controls. The same keys
	# (and wheel/mouse) fully operate the map, so nothing is lost.
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(handler)
	parent.add_child(button)


## Every manifest Location gets a marker; secret ones stay hidden until their
## secret id is revealed (visibility only, never a rebuild).
func _addLocationMarker(location: Dictionary) -> void:
	var imagePosition := projection.cellToImage(location["cell"])
	var kind := "secret_location" if OverworldMapData.isSecretLocation(location) else "location"
	var marker := _addMarker(_markerTexture(kind), imagePosition, location["display_name"])
	marker.pressed.connect(_selectMarker.bind(marker, _locationKindText(location)))
	marker.set_meta("secret_id", str(location.get("secret_id", "")))
	_locationMarkers[location["id"]] = marker


func _locationKindText(location: Dictionary) -> String:
	return "Secret location" if OverworldMapData.isSecretLocation(location) else "Location"


## Secret visibility is a runtime decision: always-visible Locations stay put,
## secret Locations appear once revealed, and revealed secret items get their own
## markers. Reveals add information only; nothing is granted or moved.
func _refreshDiscoveryMarkers() -> void:
	if !_built or _markerLayer == null:
		return
	var discovery := _resolveDiscoveryProvider()
	for location in mapData.locations:
		var marker: TextureButton = _locationMarkers.get(location["id"])
		if marker == null:
			continue
		marker.visible = _isLocationVisible(location, discovery)
	for marker in _secretItemMarkers.values():
		var oldMarker: TextureButton = marker
		if is_instance_valid(oldMarker):
			if oldMarker.get_parent() != null:
				oldMarker.get_parent().remove_child(oldMarker)
			oldMarker.free()
	_secretItemMarkers = {}
	if discovery == null or !discovery.has_method("getRevealedSecretMarkers"):
		_buildPoiFocusOrder()
		return
	var secretMarkers = discovery.getRevealedSecretMarkers()
	if !(secretMarkers is Array):
		push_warning("Overworld map: discovery provider did not return an Array of markers.")
		_buildPoiFocusOrder()
		return
	for markerValue in secretMarkers:
		if !(markerValue is Dictionary):
			continue
		var secretMarker := markerValue as Dictionary
		if str(secretMarker.get("kind", "")) != "secret_item":
			continue
		var targetId := str(secretMarker.get("targetId", ""))
		var cell = secretMarker.get("cell", null)
		if targetId == "" or typeof(cell) != TYPE_VECTOR2I or !projection.hasCell(cell):
			push_warning("Overworld map: ignored secret marker '%s' with an invalid cell." % targetId)
			continue
		if _secretItemMarkers.has(targetId):
			continue
		var marker := _addMarker(_markerTexture("secret_item"), projection.cellToImage(cell), str(secretMarker.get("displayName", targetId)))
		marker.pressed.connect(_selectMarker.bind(marker, "Secret cache"))
		_secretItemMarkers[targetId] = marker
	_buildPoiFocusOrder()


func _isLocationVisible(location: Dictionary, discovery: Node) -> bool:
	if !OverworldMapData.isSecretLocation(location):
		return true
	if discovery == null or !discovery.has_method("isRevealed"):
		return false
	return bool(discovery.isRevealed(str(location.get("secret_id", ""))))


func _resolveDiscoveryProvider() -> Node:
	if discoveryProvider != null:
		return discoveryProvider
	if !is_inside_tree():
		return null
	return get_tree().root.get_node_or_null("Discovery")


func _addMarker(texture: Texture2D, imagePosition: Vector2, tooltip: String) -> TextureButton:
	var marker := TextureButton.new()
	marker.texture_normal = texture
	# Markers are mouse targets only; arrow traversal stays on the map itself.
	marker.focus_mode = Control.FOCUS_NONE
	marker.tooltip_text = tooltip
	marker.set_meta("image_position", imagePosition)
	_markerLayer.add_child(marker)
	_layoutMarker(marker)
	return marker


## Markers keep a constant screen size: they sit at image coordinates inside
## the scaled MapContent and are counter-scaled, anchored bottom-center on
## their projected position (their texture never affects world coordinates).
func _layoutMarker(marker: TextureButton) -> void:
	var markerScale := 1.0 / _mapScale
	marker.scale = Vector2(markerScale, markerScale)
	var textureSize: Vector2 = marker.texture_normal.get_size()
	var imagePosition: Vector2 = marker.get_meta("image_position")
	marker.position = imagePosition - Vector2(textureSize.x * markerScale * 0.5, textureSize.y * markerScale)


func _applyMarkerTransforms() -> void:
	for marker in _markerLayer.get_children():
		_layoutMarker(marker)


func _markerTexture(kind: String) -> Texture2D:
	if _markerTextures.has(kind):
		return _markerTextures[kind]
	if kind == "quest_current":
		_markerTextures[kind] = QUEST_CURRENT_ICON
		return QUEST_CURRENT_ICON
	if kind == "secret_item":
		_markerTextures[kind] = _buildSecretItemTexture()
		return _markerTextures[kind]
	var color := LOCATION_MARKER_COLOR
	if kind == "player":
		color = PLAYER_MARKER_COLOR
	elif kind == "secret_location":
		color = SECRET_LOCATION_MARKER_COLOR
	elif kind == "expedition":
		color = EXPEDITION_MARKER_COLOR
	var image := Image.create(MARKER_PIXELS, MARKER_PIXELS, false, Image.FORMAT_RGBA8)
	for y in MARKER_PIXELS:
		for x in MARKER_PIXELS:
			var distance := absf(x - 5.5) + absf(y - 5.5)
			if kind == "expedition":
				# Round expedition glyph, distinct from Location diamonds.
				if Vector2(x - 5.5, y - 5.5).length() <= 4.0:
					image.set_pixel(x, y, color)
			elif kind == "secret_location":
				# Hollow diamond: a revealed secret reads as a Location but is
				# never mistaken for an always-visible one.
				if distance <= 5.9 and distance > 3.0:
					image.set_pixel(x, y, color)
			elif distance <= 5.9:
				image.set_pixel(x, y, color)
	_markerTextures[kind] = ImageTexture.create_from_image(image)
	return _markerTextures[kind]


## Revealed secret items get their own square glyph so they are distinct from
## Location markers at every zoom level.
func _buildSecretItemTexture() -> Texture2D:
	var image := Image.create(MARKER_PIXELS, MARKER_PIXELS, false, Image.FORMAT_RGBA8)
	for y in MARKER_PIXELS:
		for x in MARKER_PIXELS:
			if absf(x - 5.5) <= 3.5 and absf(y - 5.5) <= 3.5:
				image.set_pixel(x, y, SECRET_ITEM_MARKER_COLOR)
	return ImageTexture.create_from_image(image)


func _disposeView() -> void:
	_stopRuntime()
	_disconnectExpeditionStateSource()
	if _refreshTimer != null:
		if _refreshTimer.get_parent() == self:
			remove_child(_refreshTimer)
		_refreshTimer.queue_free()
	if _view != null:
		if _view.get_parent() == self:
			remove_child(_view)
		_view.queue_free()
	_view = null
	_mapClip = null
	_mapContent = null
	_baseMap = null
	_markerLayer = null
	_selectionPanel = null
	_selectionLabel = null
	_playerMarker = null
	_refreshTimer = null
	_locationMarkers = {}
	_secretItemMarkers = {}
	_questMarkers = {}
	_expeditionMarkers = {}
	_playerPulse = null
	_dragging = false
	_built = false


func _exit_tree() -> void:
	_stopRuntime()
	if coordinates != null:
		coordinates.dispose()
		coordinates = null


func _startRuntime() -> void:
	if _refreshTimer != null:
		_refreshTimer.start()
	if _playerMarker != null and _playerPulse == null:
		_playerPulse = create_tween().set_loops()
		_playerPulse.tween_property(_playerMarker, "modulate:a", 0.55, 0.8).from(1.0).set_trans(Tween.TRANS_SINE)
	_connectQuestStateSource(_resolveQuestStateSource())
	_connectDiscoveryStateSource(_resolveDiscoveryStateSource())
	_connectExpeditionStateSource(_resolveExpeditionStateSource())


func _stopRuntime() -> void:
	if _refreshTimer != null:
		_refreshTimer.stop()
	if _playerPulse != null:
		_playerPulse.kill()
		_playerPulse = null
	if _playerMarker != null:
		_playerMarker.modulate.a = 1.0
	_disconnectQuestStateSource()
	_disconnectDiscoveryStateSource()
	_disconnectExpeditionStateSource()


func _connectQuestStateSource(source: Node) -> void:
	if _connectedQuestStateSource == source:
		return
	_disconnectQuestStateSource()
	if source == null or !source.has_signal("questStateChanged"):
		return
	var callback := Callable(self, "_onQuestStateChanged")
	if !source.is_connected("questStateChanged", callback):
		source.connect("questStateChanged", callback)
	_connectedQuestStateSource = source


func _disconnectQuestStateSource() -> void:
	if _connectedQuestStateSource == null:
		return
	var callback := Callable(self, "_onQuestStateChanged")
	if is_instance_valid(_connectedQuestStateSource) and _connectedQuestStateSource.is_connected("questStateChanged", callback):
		_connectedQuestStateSource.disconnect("questStateChanged", callback)
	_connectedQuestStateSource = null


func _onQuestStateChanged(_questId: String) -> void:
	if _built and active:
		_refreshQuestMarkers()


## The discovery signal may be carried by a separate node; default to the
## provider itself so a single injected service covers both roles.
func _resolveDiscoveryStateSource() -> Node:
	if discoveryStateSource != null:
		return discoveryStateSource
	return _resolveDiscoveryProvider()


func _connectDiscoveryStateSource(source: Node) -> void:
	if _connectedDiscoveryStateSource == source:
		return
	_disconnectDiscoveryStateSource()
	if source == null or !source.has_signal("discoveryChanged"):
		return
	var callback := Callable(self, "_onDiscoveryChanged")
	if !source.is_connected("discoveryChanged", callback):
		source.connect("discoveryChanged", callback)
	_connectedDiscoveryStateSource = source


func _disconnectDiscoveryStateSource() -> void:
	if _connectedDiscoveryStateSource == null:
		return
	var callback := Callable(self, "_onDiscoveryChanged")
	if is_instance_valid(_connectedDiscoveryStateSource) and _connectedDiscoveryStateSource.is_connected("discoveryChanged", callback):
		_connectedDiscoveryStateSource.disconnect("discoveryChanged", callback)
	_connectedDiscoveryStateSource = null


func _onDiscoveryChanged() -> void:
	if _built and active:
		_refreshDiscoveryMarkers()


func _connectExpeditionStateSource(source: Node) -> void:
	if _connectedExpeditionStateSource == source:
		return
	_disconnectExpeditionStateSource()
	if source == null or !source.has_signal("expeditionChanged"):
		return
	var callback := Callable(self, "_onExpeditionChanged")
	if !source.is_connected("expeditionChanged", callback):
		source.connect("expeditionChanged", callback)
	_connectedExpeditionStateSource = source


func _disconnectExpeditionStateSource() -> void:
	if _connectedExpeditionStateSource == null:
		return
	var callback := Callable(self, "_onExpeditionChanged")
	if is_instance_valid(_connectedExpeditionStateSource) and _connectedExpeditionStateSource.is_connected("expeditionChanged", callback):
		_connectedExpeditionStateSource.disconnect("expeditionChanged", callback)
	_connectedExpeditionStateSource = null


func _onExpeditionChanged() -> void:
	if _built and active:
		_refreshExpeditionMarkers()


func _selectMarker(marker: TextureButton, kind: String) -> void:
	if _selectionPanel == null:
		return
	var label := "{kind}: {name}".format({ "kind": kind, "name": marker.tooltip_text })
	if kind == marker.tooltip_text:
		label = kind
	_selectionLabel.text = label
	_selectionPanel.visible = true


## Player marker: world position -> cell fraction -> image position, through
## the same projection the bake used. Hidden when no valid position exists;
## never defaulted to a corner.
func _refreshPlayerMarker() -> void:
	if !_built or _playerMarker == null or _markerLayer == null:
		return
	var positionResult: Dictionary = _resolvePositionProvider().call()
	if !positionResult.get("valid", false):
		_playerMarker.visible = false
		return
	var worldPosition: Vector2 = positionResult.get("world_position", Vector2.ZERO)
	_playerMarker.tooltip_text = "Current position" if positionResult.get("is_live", false) else "Last known position"
	_playerMarker.set_meta("image_position", projection.cellFractionToImage(coordinates.worldToCellFraction(worldPosition)))
	_playerMarker.visible = true
	_layoutMarker(_playerMarker)


## Quest markers resolve only through the generated manifest; malformed,
## duplicate, unknown, or inactive targets warn and never appear at (0,0).
func _refreshQuestMarkers() -> void:
	if !_built or _markerLayer == null:
		return
	for marker in _questMarkers.values():
		var oldMarker: TextureButton = marker
		if is_instance_valid(oldMarker):
			if oldMarker.get_parent() != null:
				oldMarker.get_parent().remove_child(oldMarker)
			oldMarker.free()
	_questMarkers = {}
	var questMarkersValue = _resolveQuestMarkerProvider().call()
	if !(questMarkersValue is Array):
		push_warning("Overworld map: quest marker provider did not return an Array.")
		return
	for questMarkerValue in questMarkersValue:
		if !(questMarkerValue is Dictionary):
			push_warning("Overworld map: ignored a non-Dictionary quest marker entry.")
			continue
		var questMarker := questMarkerValue as Dictionary
		var questId := str(questMarker.get("quest_id", ""))
		var objectiveId := str(questMarker.get("objective_id", ""))
		var targetId := str(questMarker.get("target_id", ""))
		if !questId.is_valid_identifier() or !objectiveId.is_valid_identifier() or targetId.is_empty():
			push_warning("Overworld map: ignored malformed quest marker identity '%s:%s' target '%s'." % [questId, objectiveId, targetId])
			continue
		var markerKey := _questMarkerKey(questId, objectiveId)
		if _questMarkers.has(markerKey):
			push_warning("Overworld map: duplicate quest marker identity '%s'." % markerKey)
			continue
		var location := mapData.resolveLocation(targetId)
		if location.is_empty():
			push_warning("Overworld map: quest target '{target}' has no manifest entry".format({ "target": targetId }))
			continue
		var imagePosition := projection.cellToImage(location["cell"])
		var marker := _addMarker(_markerTexture("quest_current"), imagePosition, location["display_name"])
		marker.set_meta("quest_id", questId)
		marker.set_meta("objective_id", objectiveId)
		marker.set_meta("target_id", targetId)
		marker.pressed.connect(_selectMarker.bind(marker, "Quest target"))
		_questMarkers[markerKey] = marker


## Active expedition Locations are temporary: their saved descriptor anchors
## supply the marker, so nothing appears without an expedition and the markers
## disappear at Trail end.
func _refreshExpeditionMarkers() -> void:
	if !_built or _markerLayer == null:
		return
	for marker in _expeditionMarkers.values():
		var oldMarker: TextureButton = marker
		if is_instance_valid(oldMarker):
			if oldMarker.get_parent() != null:
				oldMarker.get_parent().remove_child(oldMarker)
			oldMarker.free()
	_expeditionMarkers = {}
	var descriptorsValue = _resolveExpeditionProvider().call()
	if !(descriptorsValue is Array):
		push_warning("Overworld map: expedition provider did not return an Array.")
		_buildPoiFocusOrder()
		return
	for descriptorValue in descriptorsValue:
		if !(descriptorValue is Dictionary):
			continue
		var descriptor := descriptorValue as Dictionary
		var locationId := str(descriptor.get("location_id", "")).strip_edges()
		var chunk = descriptor.get("anchor_chunk", null)
		var tile = descriptor.get("anchor_tile", null)
		if locationId.is_empty() or typeof(chunk) != TYPE_VECTOR2I or typeof(tile) != TYPE_VECTOR2I:
			push_warning("Overworld map: ignored an expedition descriptor with an invalid anchor.")
			continue
		if _expeditionMarkers.has(locationId):
			continue
		var cell: Vector2i = coordinates.chunkTileToCell(chunk, tile)
		if !projection.hasCell(cell):
			push_warning("Overworld map: expedition Location '%s' anchor is outside the map." % locationId)
			continue
		var marker := _addMarker(_markerTexture("expedition"), projection.cellToImage(cell), EXPEDITION_LOCATION_KIND)
		marker.pressed.connect(_selectMarker.bind(marker, EXPEDITION_LOCATION_KIND))
		marker.set_meta("expedition_id", locationId)
		_expeditionMarkers[locationId] = marker
	_buildPoiFocusOrder()


func _fitMap() -> void:
	if _mapClip == null or mapData == null:
		return
	var clipSize := _mapClip.size
	if clipSize.x <= 0.0 or clipSize.y <= 0.0:
		return
	var imageSize := Vector2(mapData.image_size)
	_fitScale = minf(clipSize.x / imageSize.x, clipSize.y / imageSize.y)
	_mapScale = _fitScale
	_mapContent.scale = Vector2(_mapScale, _mapScale)
	_mapContent.position = (clipSize - imageSize * _mapScale) * 0.5
	_clampPan()
	_applyBaseTexture()
	_applyMarkerTransforms()
	_interacted = false


## Zoom around a screen-space anchor point so the point under the cursor or
## focus stays put.
func _setMapScale(newScale: float, anchorScreenPosition: Vector2) -> void:
	if _mapContent == null or mapData == null or _fitScale <= 0.0:
		return
	newScale = clampf(newScale, _fitScale, _fitScale * MAX_ZOOM_FROM_FIT)
	if is_equal_approx(newScale, _mapScale):
		return
	var anchorImage := (anchorScreenPosition - _mapContent.position) / _mapScale
	_mapScale = newScale
	_mapContent.scale = Vector2(_mapScale, _mapScale)
	_mapContent.position = anchorScreenPosition - anchorImage * _mapScale
	_clampPan()
	_applyBaseTexture()
	_applyMarkerTransforms()


func _zoomAt(screenPosition: Vector2, factor: float) -> void:
	_interacted = true
	_setMapScale(_mapScale * factor, screenPosition)


func _zoomIn() -> void:
	if _mapClip != null:
		_zoomAt(_mapClip.size * 0.5, ZOOM_STEP)


func _zoomOut() -> void:
	if _mapClip != null:
		_zoomAt(_mapClip.size * 0.5, 1.0 / ZOOM_STEP)


func _panBy(screenDelta: Vector2) -> void:
	if _mapContent == null:
		return
	_interacted = true
	_mapContent.position += screenDelta
	_clampPan()


## Pan clamp: the map's edges can always be reached, but no direction pans
## past them into empty space.
func _clampPan() -> void:
	if _mapClip == null or _mapContent == null or mapData == null:
		return
	var clipSize := _mapClip.size
	var mapSize := Vector2(mapData.image_size) * _mapScale
	var minX := minf(0.0, clipSize.x - mapSize.x)
	var maxX := maxf(0.0, clipSize.x - mapSize.x)
	var minY := minf(0.0, clipSize.y - mapSize.y)
	var maxY := maxf(0.0, clipSize.y - mapSize.y)
	_mapContent.position = Vector2(
		clampf(_mapContent.position.x, minX, maxX),
		clampf(_mapContent.position.y, minY, maxY)
	)


## "Center player" switches to a useful close zoom on the marker.
func _centerOnImagePosition(imagePosition: Vector2) -> void:
	if _mapClip == null or _mapContent == null:
		return
	_interacted = true
	_setMapScale(clampf(_fitScale * 6.0, _fitScale, _fitScale * MAX_ZOOM_FROM_FIT), _mapClip.size * 0.5)
	_mapContent.position = _mapClip.size * 0.5 - imagePosition * _mapScale
	_clampPan()
	_applyMarkerTransforms()


func _centerOnPlayer() -> void:
	if _playerMarker == null or !_playerMarker.visible:
		_fitMap()
		return
	_centerOnImagePosition(_playerMarker.get_meta("image_position"))


func _onMapClipResized() -> void:
	if _built and !_interacted:
		_fitMap()


## Map input stays on the map: the wheel zooms at the cursor, the arrows/D-pad
## pan, and the map actions zoom / cycle POIs / center; everything is consumed
## so nothing leaks to the Journal's tab shortcuts. Mouse drag panning is NOT
## handled here — grabbed press/motion delivery is unreliable across engine grab
## semantics, so _pollDragPan drives it from _process instead.
func _onMapClipGuiInput(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var buttonEvent := event as InputEventMouseButton
		if buttonEvent.pressed and buttonEvent.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoomAt(buttonEvent.position, ZOOM_STEP)
			_mapClip.accept_event()
		elif buttonEvent.pressed and buttonEvent.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoomAt(buttonEvent.position, 1.0 / ZOOM_STEP)
			_mapClip.accept_event()
	elif _handleMapInput(event):
		_mapClip.accept_event()


## Keyboard and controller map input (see the MAP_* actions). Returns true when
## the event drove the map, so the caller can consume it.
func _handleMapInput(event: InputEvent) -> bool:
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		return false
	if event.is_action_pressed("MAP_ZOOM_IN"):
		_zoomIn()
	elif event.is_action_pressed("MAP_ZOOM_OUT"):
		_zoomOut()
	elif event.is_action_pressed("MAP_POI_NEXT"):
		_focusRelativePoi(1)
	elif event.is_action_pressed("MAP_POI_PREV"):
		_focusRelativePoi(-1)
	elif event.is_action_pressed("MAP_CENTER_PLAYER"):
		_centerOnPlayer()
	elif event.is_action_pressed("ui_left"):
		_panBy(Vector2(KEYBOARD_PAN_PIXELS, 0))
	elif event.is_action_pressed("ui_right"):
		_panBy(Vector2(-KEYBOARD_PAN_PIXELS, 0))
	elif event.is_action_pressed("ui_up"):
		_panBy(Vector2(0, KEYBOARD_PAN_PIXELS))
	elif event.is_action_pressed("ui_down"):
		_panBy(Vector2(0, -KEYBOARD_PAN_PIXELS))
	elif event is InputEventKey and event.is_pressed() and !event.is_echo():
		var keyEvent := event as InputEventKey
		if keyEvent.keycode == KEY_F:
			_fitMap()
		elif keyEvent.keycode == KEY_C:
			_centerOnPlayer()
		else:
			return false
	else:
		return false
	return true


## Keyboard/controller fallback when focus sits outside the map (nothing
## focused, or the shell's TabBar which consumes arrows for tab switching
## itself): still unhandled map input drives the map. Runs after gui_input, so
## the focused MapClip path never double-applies.
func _unhandled_input(event: InputEvent) -> void:
	if !_built or !active or !is_visible_in_tree():
		return
	if _handleMapInput(event):
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if _built and active and is_visible_in_tree():
		_pollDragPan()


## Mouse drag pans by polling the cursor each frame instead of relying on
## grabbed press/motion gui_input delivery: arming on "left held over the map"
## keeps working when the press was consumed by a child (markers) or by
## engine grab semantics, and keeps dragging while the cursor leaves the clip.
func _pollDragPan() -> void:
	var mousePosition: Vector2 = _mapClip.get_global_mouse_position()
	var held := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if !_dragging:
		if held and _mapClip.get_global_rect().has_point(mousePosition):
			_dragging = true
			_dragLastMouse = mousePosition
		return
	if !held:
		_dragging = false
		return
	_panBy(mousePosition - _dragLastMouse)
	_dragLastMouse = mousePosition
