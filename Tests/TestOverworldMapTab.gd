extends Node

## Scene-run validation of the Journal map tab (Docs/System Design/Journal/
## Overworld Map.md, runtime section): markers, pan/zoom, providers, refresh
## and failure states with fake data — the tab never decodes chunks or
## bakes at runtime, so everything here is synthetic. Runs as a scene
## (TestOverworldMapTab.tscn) so Control/viewport behavior works.

const MapTabScene := preload("res://UI/Journal/Tabs/MapTab.tscn")

var testsPassed := 0
var testsFailed := 0

var tab
var mapData: OverworldMapData
var projection: OverworldMapProjection
var coordinates: OverworldCoordinates
var playerWorldPosition := Vector2.ZERO
var playerValid := true


class FakeQuestStateSource:
	extends Node

	signal questStateChanged(questId: String)

	func emitQuestState(questId: String) -> void:
		questStateChanged.emit(questId)


## Discovery stand-in: reveals are set by the test, markers are authored here.
class FakeDiscovery:
	extends Node

	signal discoveryChanged

	var revealed := {}
	var markers := []

	func isRevealed(targetId: String) -> bool:
		return bool(revealed.get(targetId, false))

	func getRevealedSecretMarkers() -> Array:
		var result := []
		for marker in markers:
			if bool(revealed.get(marker["targetId"], false)):
				result.append(marker.duplicate(true))
		return result

	func reveal(targetId: String) -> void:
		revealed[targetId] = true
		discoveryChanged.emit()


## Expedition stand-in: descriptors are set by the test and the signal mirrors
## TrailExpedition.expeditionChanged.
class FakeExpedition:
	extends Node

	signal expeditionChanged

	var descriptors := []

	func getLocationDescriptors() -> Array:
		return descriptors.duplicate(true)


func _ready() -> void:
	coordinates = OverworldCoordinates.makeHeadless()
	projection = OverworldMapProjection.cellForGrid(coordinates, Rect2i(0, 0, 2, 2), Vector2i(4, 4))
	mapData = _makeFakeMapData()
	tab = MapTabScene.instantiate()
	tab.set_anchors_preset(Control.PRESET_FULL_RECT)
	tab.mapData = mapData
	tab.positionProvider = Callable(self, "_fakePositionProvider")
	tab.questMarkerProvider = Callable(self, "_fakeQuestMarkerProvider")
	add_child(tab)

	await testFailureState()
	await testManifestValidation()
	await testBuildAndView()
	await testPanZoomFit()
	await testOverviewLod()
	await testNonMouseInput()
	await testRefreshAndLifecycle()
	await testDisposalAndRebuild()
	await testFocusTarget()
	await testQuestMarkerIdentity()
	await testMalformedQuestMarkers()
	await testQuestStateSignalLifecycle()
	await testMouseDragAndFocus()
	await testPlayerPositionProvider()
	await testSecretDiscovery()
	await testExpeditionMarkers()
	await testProductionTutorialMarkers()

	print("TestOverworldMapTab: %d passed, %d failed" % [testsPassed, testsFailed])
	coordinates.dispose()
	get_tree().quit(testsFailed)


func check(condition: bool, testName: String) -> void:
	if condition:
		testsPassed += 1
		print("PASS: ", testName)
	else:
		testsFailed += 1
		print("FAIL: ", testName)


## The production tutorial is confined to premade Locations, so its objectives
## never render quest badges even though the marker pipeline stays functional.
## Active Clearwater Grove expedition Locations are temporary, so their markers
## come from the saved descriptors and disappear with the expedition.
func testExpeditionMarkers() -> void:
	print("\n--- Active Clearwater Grove expedition markers ---")
	var expedition := FakeExpedition.new()
	expedition.descriptors = [{
		"location_id": "ClearwaterGroveExpedition1",
		"anchor_chunk": Vector2i(0, 0),
		"anchor_tile": Vector2i(2, 1),
	}]
	add_child(expedition)
	var expeditionTab = MapTabScene.instantiate()
	expeditionTab.set_anchors_preset(Control.PRESET_FULL_RECT)
	expeditionTab.mapData = _makeFakeMapData()
	expeditionTab.positionProvider = Callable(self, "_fakePositionProvider")
	expeditionTab.questMarkerProvider = Callable(self, "_fakeQuestMarkerProvider")
	expeditionTab.expeditionProvider = Callable(expedition, "getLocationDescriptors")
	expeditionTab.expeditionStateSource = expedition
	add_child(expeditionTab)
	expeditionTab.setTabActive(true)
	expeditionTab.refreshTab()
	await get_tree().process_frame

	check(expeditionTab._expeditionMarkers.size() == 1, "an active expedition Location gets a map marker")
	var marker: TextureButton = expeditionTab._expeditionMarkers.get("ClearwaterGroveExpedition1")
	check(marker != null and marker.visible, "the Clearwater Grove marker is visible")
	var cell: Vector2i = coordinates.chunkTileToCell(Vector2i(0, 0), Vector2i(2, 1))
	check(marker != null and (marker.get_meta("image_position") as Vector2).is_equal_approx(projection.cellToImage(cell)), "the marker uses the saved descriptor anchor")
	check(expeditionTab._poiFocusOrder.has("ClearwaterGroveExpedition1"), "the Clearwater Grove marker joins POI cycling")
	expeditionTab.focusTarget("ClearwaterGroveExpedition1")
	check(expeditionTab._selectionPanel.visible and expeditionTab._selectionLabel.text == "Clearwater Grove", "focusing the marker shows Clearwater Grove without numbering")

	expedition.descriptors = []
	expedition.expeditionChanged.emit()
	await get_tree().process_frame
	check(expeditionTab._expeditionMarkers.is_empty(), "Trail end removes the Clearwater Grove markers")
	check(!expeditionTab._poiFocusOrder.has("ClearwaterGroveExpedition1"), "the removed marker leaves the POI cycle")

	expedition.descriptors = [
		{ "location_id": "Broken", "anchor_chunk": "not-a-vector", "anchor_tile": Vector2i.ZERO },
		{ "location_id": "Off Map", "anchor_chunk": Vector2i(50, 50), "anchor_tile": Vector2i(1, 1) },
	]
	expedition.expeditionChanged.emit()
	await get_tree().process_frame
	check(expeditionTab._expeditionMarkers.is_empty(), "malformed or off-map anchors add no markers")

	expeditionTab.setTabActive(false)
	expeditionTab.queue_free()
	expedition.queue_free()
	await get_tree().process_frame


func testProductionTutorialMarkers() -> void:
	print("\n--- Production tutorial markers ---")
	var quests = get_tree().root.get_node_or_null("Quests")
	check(quests != null, "the Quests autoload is available")
	if quests == null:
		return
	var catalog = load("res://Data/Quests/QuestCatalog.tres")
	check(quests.loadCatalog(catalog), "the production catalog loads for the marker check")
	check(quests.startQuest("pistoleros_regroup"), "the production tutorial starts")
	tab.questMarkerProvider = Callable()
	tab._refreshQuestMarkers()
	check(tab._questMarkers.is_empty(), "the tutorial renders no quest markers on the Journal map")
	for objectiveId in ["find_gwyneth", "find_aiyana", "find_manuel", "find_morrison", "regroup_pistoleros_of_santa_rose"]:
		check(quests.completeObjective("pistoleros_regroup", objectiveId), "the tutorial advances through '%s'" % objectiveId)
		check(quests.getCurrentMapMarkers().is_empty(), "no marker while '%s' is current" % objectiveId)
	quests.resetForNewGame()
	tab._refreshQuestMarkers()
	check(tab._questMarkers.is_empty(), "a reset leaves no quest markers")
	tab.questMarkerProvider = Callable(self, "_fakeQuestMarkerProvider")


## Synthetic manifest: a tiny 2x2-chunk world with two Location anchors.
func _makeFakeMapData() -> OverworldMapData:
	var data := OverworldMapData.new()
	data.format_version = OverworldMapData.FORMAT_VERSION
	var image := Image.create(projection.imageSize.x, projection.imageSize.y, false, Image.FORMAT_RGBA8)
	data.texture = ImageTexture.create_from_image(image)
	data.image_size = projection.imageSize
	var overviewImage := Image.create(projection.imageSize.x / 4, projection.imageSize.y / 4, false, Image.FORMAT_RGBA8)
	data.overview_texture = ImageTexture.create_from_image(overviewImage)
	data.overview_image_size = overviewImage.get_size()
	data.map_orientation = projection.orientation
	data.map_origin = projection.mapOrigin
	data.pixels_per_cell = projection.pixelsPerCell
	data.cell_min = projection.cellMin
	data.cell_max = projection.cellMax
	data.chunk_grid = Rect2i(0, 0, 2, 2)
	data.source_fingerprint = "fake"
	var anchorA := coordinates.chunkTileToCell(Vector2i(0, 0), Vector2i(1, 1))
	var anchorB := coordinates.chunkTileToCell(Vector2i(1, 1), Vector2i(2, 2))
	data.locations.append({
		"id": "Alpha", "display_name": "Alpha", "chunk": Vector2i(0, 0), "tile": Vector2i(1, 1),
		"cell": anchorA, "image_position": projection.cellToImage(anchorA), "icon": "location",
	})
	data.locations.append({
		"id": "Beta", "display_name": "Beta", "chunk": Vector2i(1, 1), "tile": Vector2i(2, 2),
		"cell": anchorB, "image_position": projection.cellToImage(anchorB), "icon": "location",
	})
	playerWorldPosition = coordinates.cellToWorld(anchorB)
	return data


func _fakePositionProvider() -> Dictionary:
	if !playerValid:
		return { "valid": false, "world_position": Vector2.ZERO, "is_live": false }
	return { "valid": true, "world_position": playerWorldPosition, "is_live": true }


func _fakeQuestMarkerProvider() -> Array:
	return [{ "quest_id": "q1", "objective_id": "o1", "target_id": "Alpha", "icon": "quest_current" }]


func _markerLayerChildCount() -> int:
	var markerLayer: Control = tab.find_child("MarkerLayer", true, false)
	return markerLayer.get_child_count() if markerLayer != null else -1


func testFailureState() -> void:
	print("--- Failure state ---")
	var brokenTab = MapTabScene.instantiate()
	brokenTab.set_anchors_preset(Control.PRESET_FULL_RECT)
	brokenTab.tabIcon = preload("res://Assets/Journal/MapIcon.png")
	brokenTab.mapDataPath = "res://Tests/nonexistent-map-data.tres"
	add_child(brokenTab)
	brokenTab.refreshTab()
	check(brokenTab.find_child("TabSprite", true, false) != null, "missing map data shows the regeneration state")
	check(brokenTab.find_child("BaseMap", true, false) == null, "missing map data never builds a map view")
	check(brokenTab.getFocusTarget() == null, "the regeneration state exposes no focus target")
	brokenTab.queue_free()
	await get_tree().process_frame


func testManifestValidation() -> void:
	print("--- Manifest validation ---")
	check(tab._isMapDataValid(mapData), "the valid synthetic manifest passes validation")
	var invalidOrigin: OverworldMapData = mapData.duplicate(true)
	invalidOrigin.map_origin += Vector2.ONE
	check(!tab._isMapDataValid(invalidOrigin), "a map origin that disagrees with cell bounds is rejected")
	var invalidScale: OverworldMapData = mapData.duplicate(true)
	invalidScale.pixels_per_cell = Vector2.ONE
	check(!tab._isMapDataValid(invalidScale), "an incompatible pixels-per-cell value is rejected")
	var invalidOrientation: OverworldMapData = mapData.duplicate(true)
	invalidOrientation.map_orientation = 99
	check(!tab._isMapDataValid(invalidOrientation), "an unknown map orientation is rejected")
	var invalidTexture: OverworldMapData = mapData.duplicate(true)
	invalidTexture.texture = ImageTexture.create_from_image(Image.create(2, 2, false, Image.FORMAT_RGBA8))
	check(!tab._isMapDataValid(invalidTexture), "a texture whose size differs from image_size is rejected")
	var invalidOverview: OverworldMapData = mapData.duplicate(true)
	invalidOverview.overview_image_size = Vector2i(3, 3)
	invalidOverview.overview_texture = ImageTexture.create_from_image(Image.create(3, 3, false, Image.FORMAT_RGBA8))
	check(!tab._isMapDataValid(invalidOverview), "an overview that does not divide image_size is rejected")
	var invalidPoi: OverworldMapData = mapData.duplicate(true)
	invalidPoi.locations[0]["image_position"] += Vector2.ONE
	check(!tab._isMapDataValid(invalidPoi), "a POI image position that disagrees with its cell is rejected")
	var duplicatePoi: OverworldMapData = mapData.duplicate(true)
	duplicatePoi.locations[1]["id"] = duplicatePoi.locations[0]["id"]
	check(!tab._isMapDataValid(duplicatePoi), "duplicate POI ids are rejected")

	# The checked-in artifact itself must satisfy the runtime contract.
	var committedTab = MapTabScene.instantiate()
	add_child(committedTab)
	var committed: OverworldMapData = committedTab._loadMapData()
	check(committed != null and committedTab._isMapDataValid(committed), "the committed generated manifest passes runtime validation")
	check(committed != null and committed.map_orientation == OverworldMapProjection.SHIPPED_ORIENTATION, "the committed manifest records the shipped orientation")
	committedTab.queue_free()
	await get_tree().process_frame


func testBuildAndView() -> void:
	print("--- Build and markers ---")
	tab.refreshTab()
	await get_tree().process_frame
	await get_tree().process_frame
	check(tab.find_child("BaseMap", true, false) != null, "the tab builds the base map view from the manifest")
	check(tab.getFocusTarget() == tab._mapClip, "the map tab exposes the map clip as its shell focus target")
	var markerLayer: Control = tab.find_child("MarkerLayer", true, false)
	check(markerLayer != null and markerLayer.get_child_count() == 4, "two POIs, one quest target and the player marker are built")
	check(tab._locationMarkers.size() == 2 and tab._questMarkers.size() == 1, "markers resolve through the manifest")
	var alphaMarker: TextureButton = tab._locationMarkers["Alpha"]
	check(alphaMarker != null and alphaMarker.tooltip_text == "Alpha", "POI markers carry their display name")
	var expectedImage: Vector2 = projection.cellToImage(coordinates.chunkTileToCell(Vector2i(0, 0), Vector2i(1, 1)))
	check((alphaMarker.get_meta("image_position") as Vector2).distance_to(expectedImage) < 0.01, "the POI marker sits at its projected anchor")
	var playerMarker: TextureButton = tab._playerMarker
	check(playerMarker != null and playerMarker.visible, "a valid player position shows the player marker")
	var expectedPlayerImage: Vector2 = projection.cellFractionToImage(coordinates.worldToCellFraction(playerWorldPosition))
	check((playerMarker.get_meta("image_position") as Vector2).distance_to(expectedPlayerImage) < 0.01, "the player marker projects through the same pipeline")


func testPanZoomFit() -> void:
	print("--- Pan, zoom, fit, center ---")
	var alphaMarker: TextureButton = tab._locationMarkers["Alpha"]
	var clipSize: Vector2 = tab._mapClip.size
	var expectedFit := minf(clipSize.x / mapData.image_size.x, clipSize.y / mapData.image_size.y)
	check(absf(tab._fitScale - expectedFit) < 0.001, "fit scale is min(available/image) after layout")
	check(absf(tab._mapScale - expectedFit) < 0.001, "the first open fits the whole map")
	check(absf(alphaMarker.scale.x * tab._mapScale - 1.0) < 0.001, "markers counter-scale to a constant screen size at fit")
	tab._zoomAt(clipSize * 0.5, 4.0)
	check(absf(alphaMarker.scale.x * tab._mapScale - 1.0) < 0.001, "markers keep that size while zooming")
	var anchor: Vector2 = clipSize * 0.5
	var imageBefore: Vector2 = (anchor - tab._mapContent.position) / tab._mapScale
	tab._zoomAt(anchor, 2.0)
	var imageAfter: Vector2 = (anchor - tab._mapContent.position) / tab._mapScale
	check(imageBefore.distance_to(imageAfter) < 0.01, "zooming keeps the anchor point under the cursor")
	check(absf(tab._mapScale - expectedFit * 8.0) < 0.001, "zoom is clamped to the fit-relative range")
	var mapSize: Vector2 = Vector2(mapData.image_size) * tab._mapScale
	tab._panBy(Vector2(100000, 100000))
	check(absf(tab._mapContent.position.x - maxf(0.0, clipSize.x - mapSize.x)) < 0.01 and absf(tab._mapContent.position.y - maxf(0.0, clipSize.y - mapSize.y)) < 0.01, "panning far right/down clamps at the map edges")
	tab._panBy(Vector2(-100000, -100000))
	check(tab._mapContent.position.x <= minf(0.0, clipSize.x - mapSize.x) + 0.01 and tab._mapContent.position.y <= minf(0.0, clipSize.y - mapSize.y) + 0.01, "panning far left/up clamps at the opposite edges")
	check(tab._mapContent.position.x >= minf(0.0, clipSize.x - mapSize.x) - 0.01, "the left edge is reachable")
	var imagePosition: Vector2 = alphaMarker.get_meta("image_position")
	var textureSize: Vector2 = alphaMarker.texture_normal.get_size()
	var anchorLocal := Vector2(textureSize.x * alphaMarker.scale.x * 0.5, textureSize.y * alphaMarker.scale.x)
	check((alphaMarker.position + anchorLocal - imagePosition).length() < 0.01, "markers stay anchored bottom-center on their projected position")
	var contentBefore: Vector2 = tab._mapContent.position
	tab._onMapClipGuiInput(_keyEvent(KEY_LEFT))
	check(absf(tab._mapContent.position.x - contentBefore.x - 48.0) < 0.01, "the focused clip pans with the arrow keys")
	tab._onMapClipGuiInput(_keyEvent(KEY_F))
	check(absf(tab._mapScale - expectedFit) < 0.001, "F refits the whole map")


func _keyEvent(keycode: int) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	return event


func testOverviewLod() -> void:
	print("--- Overview LOD ---")
	check(mapData.overview_texture != null, "the fake manifest carries an overview")
	tab._fitMap()
	check(tab._baseMap.texture == mapData.overview_texture, "the generalized overview is used at fit scale")
	check(tab._baseMap.scale.is_equal_approx(Vector2(mapData.image_size) / Vector2(mapData.overview_image_size)), "the overview is drawn in the detailed map's coordinate space")
	tab._zoomAt(tab._mapClip.size * 0.5, 4.0)
	check(tab._baseMap.texture == mapData.texture, "zooming in switches to the detailed map")
	tab._fitMap()
	check(tab._baseMap.texture == mapData.overview_texture, "fitting again switches back to the overview")


## Step 5: keyboard and controller operation — zoom actions, POI cycling, real
## wheel delivery, and the map filling the tab with the controls overlaid.
func testNonMouseInput() -> void:
	print("--- Non-mouse input ---")
	tab.setTabActive(true)
	await get_tree().process_frame
	check(tab._mapClip.size.is_equal_approx(tab.size), "the map clip fills the whole tab content area")
	var controls: Control = tab.find_child("MapControls", true, false)
	check(controls != null and tab._mapClip.get_global_rect().encloses(controls.get_global_rect()), "the shortcut controls overlay the map instead of taking their own row")

	tab._fitMap()
	await get_tree().process_frame
	var clipRect: Rect2 = tab._mapClip.get_global_rect()
	var centre: Vector2 = clipRect.position + clipRect.size * 0.5

	var scaleBefore: float = tab._mapScale
	Input.parse_input_event(_wheelEvent(centre, MOUSE_BUTTON_WHEEL_UP))
	await get_tree().process_frame
	await get_tree().process_frame
	check(tab._mapScale > scaleBefore, "the mouse wheel zooms the map over the base texture")

	tab._fitMap()
	scaleBefore = tab._mapScale
	Input.parse_input_event(_keyEvent(KEY_EQUAL))
	await get_tree().process_frame
	await get_tree().process_frame
	check(tab._mapScale > scaleBefore, "the zoom-in key zooms the map")
	var zoomedIn: float = tab._mapScale
	Input.parse_input_event(_keyEvent(KEY_MINUS))
	await get_tree().process_frame
	await get_tree().process_frame
	check(tab._mapScale < zoomedIn, "the zoom-out key zooms the map")

	tab._fitMap()
	scaleBefore = tab._mapScale
	Input.parse_input_event(_joypadEvent(JOY_BUTTON_RIGHT_SHOULDER))
	await get_tree().process_frame
	await get_tree().process_frame
	check(tab._mapScale > scaleBefore, "the controller shoulder button zooms in")
	Input.parse_input_event(_joypadEvent(JOY_BUTTON_LEFT_SHOULDER))
	await get_tree().process_frame
	await get_tree().process_frame
	check(is_equal_approx(tab._mapScale, tab._fitScale), "zooming out with the controller reaches fit scale")

	tab._poiFocusIndex = -1
	check(tab._poiFocusOrder.size() == mapData.locations.size(), "the POI cycle order lists every Location")
	tab._focusRelativePoi(1)
	check(tab._selectionPanel.visible and tab._selectionLabel.text.contains(tab._poiFocusOrder[0]), "cycling selects the first POI")
	tab._focusRelativePoi(1)
	check(tab._selectionLabel.text.contains(tab._poiFocusOrder[1]), "cycling advances to the next POI")
	tab._focusRelativePoi(1)
	check(tab._poiFocusIndex == 0, "POI cycling wraps past the last POI")
	tab._focusRelativePoi(-1)
	check(tab._poiFocusIndex == tab._poiFocusOrder.size() - 1, "POI cycling wraps backwards past the first POI")

	tab._poiFocusIndex = -1
	Input.parse_input_event(_keyEvent(KEY_BRACKETRIGHT))
	await get_tree().process_frame
	await get_tree().process_frame
	check(tab._selectionPanel.visible and tab._selectionLabel.text.contains(tab._poiFocusOrder[0]), "the POI key cycles through the map input path")
	Input.parse_input_event(_joypadEvent(JOY_BUTTON_Y))
	await get_tree().process_frame
	await get_tree().process_frame
	check(tab._selectionLabel.text.contains(tab._poiFocusOrder[1]), "the controller button cycles POIs")

	tab._mapClip.grab_focus()
	await get_tree().process_frame
	var focusOwner := get_viewport().gui_get_focus_owner()
	check(focusOwner != null and focusOwner.name == "MapClip", "the map clip keeps focus while cycling POIs")
	if focusOwner != null:
		focusOwner.release_focus()
	await get_tree().process_frame


func testRefreshAndLifecycle() -> void:
	print("--- Refresh and lifecycle ---")
	var markerLayer: Control = tab.find_child("MarkerLayer", true, false)
	var childCount := markerLayer.get_child_count()
	var timerCount := 0
	for child in tab.get_children():
		if child is Timer:
			timerCount += 1
	check(timerCount == 1, "exactly one refresh timer exists")
	tab.refreshTab()
	tab.setTabActive(true)
	await get_tree().process_frame
	await get_tree().process_frame
	check(markerLayer.get_child_count() == childCount, "repeated refresh does not duplicate markers")
	check(tab._refreshTimer != null and !tab._refreshTimer.is_stopped(), "activation starts the player refresh timer")
	check(tab._playerPulse != null, "activation pulses the player marker")
	tab.setTabActive(false)
	check(tab._refreshTimer.is_stopped(), "deactivation stops the refresh timer")
	check(tab._playerPulse == null and absf(tab._playerMarker.modulate.a - 1.0) < 0.001, "deactivation kills the pulse and restores the marker")
	playerValid = false
	tab._refreshPlayerMarker()
	check(!tab._playerMarker.visible, "an invalid position hides the player marker")
	playerValid = true
	tab.questMarkerProvider = Callable(self, "_secondQuestMarkerProvider")
	tab._refreshQuestMarkers()
	await get_tree().process_frame
	await get_tree().process_frame
	check(tab._questMarkers.size() == 1 and tab._questMarkers.has(tab._questMarkerKey("q2", "o2")), "quest provider changes swap markers through the manifest")
	check(markerLayer.get_child_count() == childCount, "marker swaps do not duplicate nodes")
	tab.questMarkerProvider = Callable(self, "_ghostQuestMarkerProvider")
	tab._refreshQuestMarkers()
	await get_tree().process_frame
	await get_tree().process_frame
	check(tab._questMarkers.is_empty(), "unknown quest targets produce no marker")


func _secondQuestMarkerProvider() -> Array:
	return [{ "quest_id": "q2", "objective_id": "o2", "target_id": "Beta", "icon": "quest_current" }]


func _ghostQuestMarkerProvider() -> Array:
	return [{ "quest_id": "q3", "objective_id": "o3", "target_id": "Ghost", "icon": "quest_current" }]


func _sameTargetQuestMarkerProvider() -> Array:
	return [
		{ "quest_id": "qa", "objective_id": "oa", "target_id": "Alpha", "icon": "quest_current" },
		{ "quest_id": "qb", "objective_id": "ob", "target_id": "Alpha", "icon": "quest_current" },
	]


func _oneObjectiveQuestMarkerProvider() -> Array:
	return [{ "quest_id": "qa", "objective_id": "oa2", "target_id": "Alpha", "icon": "quest_current" }]


func _malformedQuestMarkerProvider() -> Array:
	return [
		42,
		{ "quest_id": "", "objective_id": "o", "target_id": "Alpha", "icon": "quest_current" },
		{ "quest_id": "q", "objective_id": "o", "target_id": "", "icon": "quest_current" },
		{ "quest_id": "q1", "objective_id": "o1", "target_id": "Alpha", "icon": "quest_current" },
		{ "quest_id": "q1", "objective_id": "o1", "target_id": "Alpha", "icon": "quest_current" },
		{ "quest_id": "q2", "objective_id": "o2", "target_id": "Ghost", "icon": "quest_current" },
	]


func testQuestMarkerIdentity() -> void:
	print("--- Quest marker identity and focus ---")
	tab.questMarkerProvider = Callable(self, "_sameTargetQuestMarkerProvider")
	tab._refreshQuestMarkers()
	await get_tree().process_frame
	await get_tree().process_frame
	var keyA: String = tab._questMarkerKey("qa", "oa")
	var keyB: String = tab._questMarkerKey("qb", "ob")
	check(tab._questMarkers.size() == 2, "two quests sharing a target create two markers")
	check(tab._questMarkers.has(keyA) and tab._questMarkers.has(keyB), "markers are keyed by quest/objective identity, not target id")
	var markerA: TextureButton = tab._questMarkers[keyA]
	check(markerA.get_meta("quest_id") == "qa" and markerA.get_meta("objective_id") == "oa" and markerA.get_meta("target_id") == "Alpha", "markers carry all three identity values")
	check((markerA.get_meta("image_position") as Vector2).is_equal_approx(tab._locationMarkers["Alpha"].get_meta("image_position") as Vector2), "a quest badge keeps the manifest anchor position")

	tab._fitMap()
	var focused: bool = tab.focusQuestTarget({ "quest_id": "qa", "objective_id": "oa", "target_id": "Alpha" })
	check(focused, "focusQuestTarget finds the exact quest/objective marker")
	check(tab._selectionLabel.text == "Quest target: Alpha", "the focused quest marker is selected")
	var positionBefore: Vector2 = tab._mapContent.position
	var scaleBefore: float = tab._mapScale
	check(!tab.focusQuestTarget({ "quest_id": "missing", "objective_id": "oa", "target_id": "Alpha" }), "an unknown identity fails to focus")
	check(tab._mapContent.position.distance_to(positionBefore) < 0.01 and absf(tab._mapScale - scaleBefore) < 0.001, "a failed quest focus does not move the map")

	tab.focusTarget("Alpha")
	check(tab._selectionLabel.text.begins_with("Location:"), "the Location/POI path still selects the Location marker")
	tab.focusQuestTarget({ "quest_id": "qa", "objective_id": "oa", "target_id": "Alpha" })
	check(tab._selectionLabel.text.begins_with("Quest target:"), "the quest path selects the quest badge at the same anchor")

	tab.questMarkerProvider = Callable(self, "_oneObjectiveQuestMarkerProvider")
	tab._refreshQuestMarkers()
	await get_tree().process_frame
	await get_tree().process_frame
	check(tab._questMarkers.size() == 1 and tab._questMarkers.has(tab._questMarkerKey("qa", "oa2")), "advancing to another objective swaps only that quest marker")
	check(!tab._questMarkers.has(keyA), "the previous objective marker is removed")
	tab.questMarkerProvider = Callable(self, "_fakeQuestMarkerProvider")
	tab._refreshQuestMarkers()
	await get_tree().process_frame


func testMalformedQuestMarkers() -> void:
	print("--- Malformed quest markers ---")
	tab.questMarkerProvider = Callable(self, "_malformedQuestMarkerProvider")
	tab._refreshQuestMarkers()
	await get_tree().process_frame
	await get_tree().process_frame
	check(tab._questMarkers.size() == 1, "malformed, duplicate and unknown quest markers are rejected")
	check(tab._questMarkers.has(tab._questMarkerKey("q1", "o1")), "the one valid quest marker survives")
	check(_markerLayerChildCount() == 4, "rejected markers never create origin or duplicate nodes")
	tab.questMarkerProvider = Callable(self, "_fakeQuestMarkerProvider")
	tab._refreshQuestMarkers()
	await get_tree().process_frame


func testQuestStateSignalLifecycle() -> void:
	print("--- Quest state signal lifecycle ---")
	var source := FakeQuestStateSource.new()
	add_child(source)
	tab.questStateSource = source
	tab.questMarkerProvider = Callable(self, "_fakeQuestMarkerProvider")
	tab.setTabActive(true)
	await get_tree().process_frame
	check(source.get_signal_connection_list("questStateChanged").size() == 1, "an active map connects to the quest state source once")

	tab.questMarkerProvider = Callable(self, "_secondQuestMarkerProvider")
	source.emitQuestState("q2")
	await get_tree().process_frame
	await get_tree().process_frame
	check(tab._questMarkers.has(tab._questMarkerKey("q2", "o2")), "a quest state signal refreshes the active markers")

	var secondSource := FakeQuestStateSource.new()
	add_child(secondSource)
	tab.questStateSource = secondSource
	tab.setTabActive(true)
	check(source.get_signal_connection_list("questStateChanged").is_empty(), "replacing the quest state source disconnects the old one")
	check(secondSource.get_signal_connection_list("questStateChanged").size() == 1, "the replacement quest state source is connected")
	tab.setTabActive(false)
	check(secondSource.get_signal_connection_list("questStateChanged").is_empty(), "deactivation disconnects the quest state source")

	tab.questStateSource = null
	tab.questMarkerProvider = Callable(self, "_fakeQuestMarkerProvider")
	tab._refreshQuestMarkers()
	source.queue_free()
	secondSource.queue_free()
	await get_tree().process_frame


func testDisposalAndRebuild() -> void:
	print("--- Disposal and rebuild ---")
	var rebuildTab = MapTabScene.instantiate()
	rebuildTab.set_anchors_preset(Control.PRESET_FULL_RECT)
	rebuildTab.tabIcon = preload("res://Assets/Journal/MapIcon.png")
	rebuildTab.mapData = mapData
	rebuildTab.positionProvider = Callable(self, "_fakePositionProvider")
	add_child(rebuildTab)
	rebuildTab.refreshTab()
	rebuildTab.setTabActive(true)
	await get_tree().process_frame
	await get_tree().process_frame
	var oldTimer: Timer = rebuildTab._refreshTimer
	var oldView: Control = rebuildTab._view
	rebuildTab._disposeView()
	await get_tree().process_frame
	await get_tree().process_frame
	check(!is_instance_valid(oldTimer), "disposal frees the direct-child refresh timer")
	check(!is_instance_valid(oldView), "disposal frees the old map view")
	check(rebuildTab._refreshTimer == null and rebuildTab._playerPulse == null, "disposal clears runtime timer and tween state")
	rebuildTab.refreshTab()
	await get_tree().process_frame
	await get_tree().process_frame
	check(rebuildTab._built and rebuildTab._refreshTimer != null, "a disposed tab rebuilds with one fresh timer")
	var rebuiltTimer: Timer = rebuildTab._refreshTimer
	rebuildTab.mapData = null
	rebuildTab.mapDataPath = "res://Tests/nonexistent-map-data.tres"
	rebuildTab.refreshTab()
	await get_tree().process_frame
	await get_tree().process_frame
	check(!is_instance_valid(rebuiltTimer), "a later data failure also frees the rebuilt timer")
	check(rebuildTab.find_child("TabSprite", true, false) != null, "a later data failure leaves the regeneration state")
	rebuildTab.queue_free()
	await get_tree().process_frame


func testFocusTarget() -> void:
	print("--- Show on map ---")
	tab.questMarkerProvider = Callable(self, "_fakeQuestMarkerProvider")
	tab._refreshQuestMarkers()
	await get_tree().process_frame
	await get_tree().process_frame
	var alphaMarker: TextureButton = tab._locationMarkers["Alpha"]
	var expectedImage: Vector2 = alphaMarker.get_meta("image_position")
	tab.focusTarget("Alpha")
	check(tab._selectionPanel != null and tab._selectionPanel.visible and tab._selectionLabel.text.contains("Alpha"), "'Show on map' selects the target marker")
	var clipCenter: Vector2 = tab._mapClip.size * 0.5
	var markerScreen: Vector2 = tab._mapContent.position + expectedImage * tab._mapScale
	var mapSize: Vector2 = Vector2(mapData.image_size) * tab._mapScale
	var clipSize: Vector2 = tab._mapClip.size
	var idealPosition: Vector2 = clipCenter - expectedImage * tab._mapScale
	var expectedPosition := Vector2(
		clampf(idealPosition.x, minf(0.0, clipSize.x - mapSize.x), maxf(0.0, clipSize.x - mapSize.x)),
		clampf(idealPosition.y, minf(0.0, clipSize.y - mapSize.y), maxf(0.0, clipSize.y - mapSize.y))
	)
	check(tab._mapContent.position.distance_to(expectedPosition) < 0.01, "'Show on map' centers the target as far as pan clamping allows")
	check(tab._mapScale > tab._fitScale, "'Show on map' zooms in on the target")
	check(Rect2(Vector2.ZERO, clipSize).has_point(markerScreen), "the focused marker is visible inside the map clip")
	check(tab._questMarkers.size() == 1, "quest markers survive navigation")
	tab.focusTarget("Ghost")
	check(!tab._selectionLabel.text.contains("Ghost"), "unknown targets navigate nowhere without crashing")


## Driven through Input.parse_input_event so the polling drag, focus policy
## and unhandled-key fallback are validated like real input, not direct calls.
func testMouseDragAndFocus() -> void:
	print("--- Mouse drag and focus ---")
	tab.setTabActive(true)
	await get_tree().process_frame
	var clipRect: Rect2 = tab._mapClip.get_global_rect()
	check(clipRect.size.x > 10.0 and clipRect.size.y > 10.0, "the map clip is laid out")
	# Fit scale leaves no pan slack on the shipped 2:1 map, so pan interactions
	# are exercised from a zoomed view like a player inspecting terrain.
	tab._zoomAt(clipRect.size * 0.5, 4.0)
	var dragStart: Vector2 = clipRect.position + clipRect.size * 0.5
	var contentBefore: Vector2 = tab._mapContent.position
	Input.parse_input_event(_mouseButtonEvent(dragStart, true))
	await get_tree().process_frame
	check(Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), "parsed presses reach the Input singleton")
	for step in 3:
		Input.parse_input_event(_mouseMotionEvent(dragStart + Vector2((step + 1) * 15.0, 0.0), Vector2(15.0, 0.0)))
		await get_tree().process_frame
	Input.parse_input_event(_mouseButtonEvent(dragStart + Vector2(45.0, 0.0), false))
	await get_tree().process_frame
	await get_tree().process_frame
	check(absf(tab._mapContent.position.x - contentBefore.x - 45.0) < 0.01, "holding left over the map and moving pans by the cursor delta")
	check(absf(tab._mapContent.position.y - contentBefore.y) < 0.01, "a horizontal drag does not move vertically")
	check(!tab._dragging, "releasing the button ends the drag")

	var controlButtonsUnfocusable := true
	for child in tab.find_child("MapControls", true, false).get_children():
		controlButtonsUnfocusable = controlButtonsUnfocusable and child.focus_mode == Control.FOCUS_NONE
	check(controlButtonsUnfocusable, "shortcut buttons never join arrow focus traversal")
	check(tab._playerMarker != null and tab._playerMarker.focus_mode == Control.FOCUS_NONE, "markers never join arrow focus traversal")

	tab._mapClip.grab_focus()
	await get_tree().process_frame
	var panBefore: Vector2 = tab._mapContent.position
	Input.parse_input_event(_keyEvent(KEY_LEFT))
	await get_tree().process_frame
	await get_tree().process_frame
	check(absf(tab._mapContent.position.x - panBefore.x - 48.0) < 0.01, "arrow keys pan the focused clip through gui_input")
	var focusOwner := get_viewport().gui_get_focus_owner()
	check(focusOwner != null and focusOwner.name == "MapClip", "arrows never move focus off the map onto controls")

	if focusOwner != null:
		focusOwner.release_focus()
	await get_tree().process_frame
	var panBeforeFallback: Vector2 = tab._mapContent.position
	Input.parse_input_event(_keyEvent(KEY_LEFT))
	await get_tree().process_frame
	await get_tree().process_frame
	check(absf(tab._mapContent.position.x - panBeforeFallback.x - 48.0) < 0.01, "unhandled arrow keys still pan when nothing is focused")


func _mouseButtonEvent(position: Vector2, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.position = position
	event.global_position = position
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	return event


func _mouseMotionEvent(position: Vector2, relative: Vector2) -> InputEventMouseMotion:
	var event := InputEventMouseMotion.new()
	event.position = position
	event.global_position = position
	event.relative = relative
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	return event


func _wheelEvent(position: Vector2, button: MouseButton) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.position = position
	event.global_position = position
	event.button_index = button
	event.pressed = true
	return event


func _joypadEvent(button: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	return event


## The step-6 player position provider against the real Overworld autoload:
## spawn fallback, exact last-known retention, spawn reseeding (re-entry
## unification), live registration, and the tab's default provider wiring.
## Autoload state is saved and restored afterwards.
func testSecretDiscovery() -> void:
	print("\n--- Secret Locations and secret items ---")
	var secretTab = MapTabScene.instantiate()
	secretTab.set_anchors_preset(Control.PRESET_FULL_RECT)
	var secretMap := _makeFakeMapData()
	var secretCell: Vector2i = coordinates.chunkTileToCell(Vector2i(0, 1), Vector2i(2, 3))
	secretMap.locations.append({
		"id": "Gamma", "display_name": "Gamma", "chunk": Vector2i(0, 1), "tile": Vector2i(2, 3),
		"cell": secretCell, "image_position": projection.cellToImage(secretCell),
		"icon": "secret_location", "map_visibility": "secret", "secret_id": "Gamma",
	})
	var discovery := FakeDiscovery.new()
	discovery.markers = [{
		"targetId": "cache_one", "kind": "secret_item", "displayName": "Buried cache",
		"icon": "secret_item", "chunk": Vector2i(1, 1), "tile": Vector2i(3, 3),
		"cell": coordinates.chunkTileToCell(Vector2i(1, 1), Vector2i(3, 3)),
	}]
	add_child(discovery)
	secretTab.mapData = secretMap
	secretTab.positionProvider = Callable(self, "_fakePositionProvider")
	secretTab.questMarkerProvider = Callable(self, "_fakeQuestMarkerProvider")
	secretTab.discoveryProvider = discovery
	add_child(secretTab)
	secretTab.setTabActive(true)
	secretTab.refreshTab()
	await get_tree().process_frame

	check(secretTab._locationMarkers.has("Gamma"), "the secret Location still gets a marker")
	check(!secretTab._locationMarkers["Gamma"].visible, "a secret Location stays hidden until revealed")
	check(secretTab._locationMarkers["Alpha"].visible and secretTab._locationMarkers["Beta"].visible, "always-visible Locations are unaffected")
	check(!secretTab._poiFocusOrder.has("Gamma"), "hidden Locations are excluded from POI cycling")
	check(secretTab._poiFocusOrder.size() == 2, "the POI cycle lists only visible POIs")
	check(secretTab.focusTarget("Gamma") == null and !secretTab._locationMarkers["Gamma"].visible, "a hidden secret cannot be focused or shown")
	check(secretTab._secretItemMarkers.is_empty(), "unrevealed secret items add no markers")

	discovery.reveal("Gamma")
	check(secretTab._locationMarkers["Gamma"].visible, "revealing the secret id shows the Location")
	check(secretTab._poiFocusOrder.has("Gamma"), "the revealed Location joins the POI cycle")
	check(secretTab._poiFocusOrder.size() == 3, "the POI cycle grows by exactly one marker")

	discovery.reveal("cache_one")
	await get_tree().process_frame
	check(secretTab._secretItemMarkers.size() == 1, "a revealed secret item gets its own marker")
	check(secretTab._poiFocusOrder.has("cache_one"), "the secret item joins the POI cycle")
	secretTab.focusTarget("cache_one")
	check(secretTab._selectionPanel.visible, "focusing a secret item selects it")

	# Cycling must visit every visible POI exactly once and wrap around.
	var visited := {}
	for _step in secretTab._poiFocusOrder.size():
		secretTab._focusRelativePoi(1)
		var index: int = secretTab._poiFocusIndex
		var targetId: String = secretTab._poiFocusOrder[index]
		check(!visited.has(targetId), "POI cycling visits '%s' only once per lap" % targetId)
		visited[targetId] = true
	check(visited.size() == secretTab._poiFocusOrder.size(), "a full lap covers every visible POI")

	# Deactivation must drop the discovery connection (and reconnection must not
	# duplicate it).
	secretTab.setTabActive(false)
	check(!discovery.discoveryChanged.is_connected(Callable(secretTab, "_onDiscoveryChanged")), "deactivation disconnects the discovery signal")
	secretTab.setTabActive(true)
	var connections := 0
	for connection in discovery.discoveryChanged.get_connections():
		if connection["callable"].get_object() == secretTab:
			connections += 1
	check(connections == 1, "re-activation keeps exactly one discovery connection")

	secretTab.setTabActive(false)
	secretTab.queue_free()
	discovery.queue_free()
	await get_tree().process_frame


func testPlayerPositionProvider() -> void:
	print("--- Player position provider ---")
	var overworldAutoload = get_tree().root.get_node_or_null("Overworld")
	check(overworldAutoload != null, "the Overworld autoload is available in scene-run tests")
	if overworldAutoload == null:
		return
	var savedChunk: Vector2i = overworldAutoload.spawnChunk
	var savedTile: Vector2i = overworldAutoload.spawnTile
	var savedLastKnown: Vector2 = overworldAutoload._lastKnownPosition
	var savedHasLastKnown: bool = overworldAutoload._hasLastKnownPosition
	var savedLiveActor = overworldAutoload._livePlayerActor

	var initial: Dictionary = overworldAutoload.getOverworldMapPosition()
	var initialExpected: Vector2 = coordinates.chunkTileToWorld(overworldAutoload.spawnChunk, overworldAutoload.spawnTile)
	check(initial["valid"] and !initial["is_live"], "with no exact state yet the provider falls back to the spawn anchor")
	check((initial["world_position"] as Vector2).distance_to(initialExpected) < 0.01, "the fallback is the spawn anchor, never (0,0)")

	var lazyspringsWorld: Vector2 = coordinates.cellToWorld(Vector2i(530, 1122))
	overworldAutoload.storeLastKnownPlayerPosition(lazyspringsWorld)
	var stored: Dictionary = overworldAutoload.getOverworldMapPosition()
	check(stored["valid"] and !stored["is_live"] and (stored["world_position"] as Vector2).distance_to(lazyspringsWorld) < 0.01, "a stored position is returned exactly as last-known")
	check(overworldAutoload.spawnChunk == Vector2i(8, 17) and overworldAutoload.spawnTile == Vector2i(20, 36), "storing reseeds the spawn anchor to the stored position's chunk/tile")

	var liveActor := Node2D.new()
	liveActor.name = "FakePlayerActor"
	add_child(liveActor)
	liveActor.global_position = coordinates.cellToWorld(Vector2i(550, 804))
	overworldAutoload.registerLivePlayer(liveActor)
	var live: Dictionary = overworldAutoload.getOverworldMapPosition()
	check(live["valid"] and live["is_live"] and (live["world_position"] as Vector2) == liveActor.global_position, "a registered actor provides the live position")
	liveActor.global_position = coordinates.cellToWorld(Vector2i(551, 805))
	var liveMoved: Dictionary = overworldAutoload.getOverworldMapPosition()
	check((liveMoved["world_position"] as Vector2) == liveActor.global_position, "the live position follows the actor")

	overworldAutoload.clearLivePlayer()
	var lastKnown: Dictionary = overworldAutoload.getOverworldMapPosition()
	check(lastKnown["valid"] and !lastKnown["is_live"] and (lastKnown["world_position"] as Vector2) == liveActor.global_position, "clearing the live player snapshots its exact final position")
	check(overworldAutoload.spawnChunk == Vector2i(8, 12) and overworldAutoload.spawnTile == Vector2i(41, 39), "the spawn anchor tracks the snapshotted cell")
	var reentryPlacement: Vector2 = coordinates.chunkTileToWorld(overworldAutoload.spawnChunk, overworldAutoload.spawnTile)
	check(reentryPlacement.distance_to(coordinates.cellToWorld(Vector2i(551, 805))) < 0.01, "re-entry from the reseeded anchor places the player back at the same tile, not a default spawn")

	# Off-center exit: the last-known marker keeps the exact position, while
	# re-entry must use the containing tile rather than flooring the fraction.
	var offCenterCell := Vector2i(550, 804)
	var offCenterWorld: Vector2 = coordinates.cellToWorld(offCenterCell) + Vector2(0, -1)
	var containingCell: Vector2i = coordinates._templateMap.local_to_map(coordinates._templateMap.to_local(offCenterWorld))
	var containingAnchor: Dictionary = coordinates.cellToChunkTile(containingCell)
	liveActor.global_position = offCenterWorld
	overworldAutoload.registerLivePlayer(liveActor)
	overworldAutoload.clearLivePlayer()
	var offCenterLastKnown: Dictionary = overworldAutoload.getOverworldMapPosition()
	check((offCenterLastKnown["world_position"] as Vector2) == offCenterWorld, "an off-center exit retains the exact last-known position")
	check(overworldAutoload.spawnChunk == containingAnchor["chunk"] and overworldAutoload.spawnTile == containingAnchor["tile"], "an off-center exit reseeds re-entry to its containing tile, not the neighboring cell")
	var offCenterReentry: Vector2 = coordinates.chunkTileToWorld(overworldAutoload.spawnChunk, overworldAutoload.spawnTile)
	check(offCenterReentry.distance_to(coordinates.cellToWorld(containingCell)) < 0.01, "off-center re-entry places the player at the containing tile's center")
	liveActor.queue_free()

	# The map tab's default provider wires straight into the autoload API.
	tab.positionProvider = Callable()
	tab._refreshPlayerMarker()
	check(tab._playerMarker != null and tab._playerMarker.visible, "the default provider shows the player marker")
	var expectedImage: Vector2 = projection.cellFractionToImage(coordinates.worldToCellFraction(overworldAutoload.getOverworldMapPosition()["world_position"]))
	check((tab._playerMarker.get_meta("image_position") as Vector2).distance_to(expectedImage) < 0.01, "the default provider's marker projects through the shared pipeline")

	overworldAutoload.spawnChunk = savedChunk
	overworldAutoload.spawnTile = savedTile
	overworldAutoload._lastKnownPosition = savedLastKnown
	overworldAutoload._hasLastKnownPosition = savedHasLastKnown
	overworldAutoload._livePlayerActor = savedLiveActor
	tab.positionProvider = Callable(self, "_fakePositionProvider")