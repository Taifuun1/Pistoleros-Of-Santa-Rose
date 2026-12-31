extends Node

## Scene-run proof of the production Clearwater Grove expedition slice
## (Docs/System Design/Iterative/Generated Location Polish.md §15 B3.5b).
##
## Covers the authored descriptor set, the Lazysprings departure preflight and
## seeding, the dynamic Overworld areas (spawn, removal, reseed), entry with the
## explicit generated context, Clean Cut harvesting through the Location map,
## held result acknowledgement, persisted depletion, the exact return anchor and
## Off-Trail refusal. Run as TestExpeditionLocations.tscn.

const SceneManagerScene = preload("res://Nodes/Scene Manager/SceneManager.tscn")
const TrailDepartureScene = preload("res://Location/Entities/Trail/TrailDeparture.tscn")
const ClearwaterGroveExpeditionPlan = preload("res://Data/Location Generation/ClearwaterGroveExpeditionPlan.gd")
const HerbDataScript = preload("res://Data/Herbs/HerbData.gd")
const Reachability = preload("res://Location/Location Generation/Chunk Generation/ChunkReachability.gd")
const TestStorage = preload("res://Tests/Support/TestStorage.gd")
const CATALOG_PATH := "res://Data/Quests/QuestCatalog.tres"
const MAP_MANIFEST := "res://Data/Overworld/OverworldMapData.tres"
const QUEST_ID := "bank_robbery"

var failures := 0
var sceneManager: Node
var departure: Node
var storage = null
var _prior_generation_seed_override := 0


func _ready() -> void:
	_prior_generation_seed_override = int(Locations.generationSeedOverride)
	storage = TestStorage.new("TestExpeditionLocations")
	storage.configure(SaveGame)
	_check(storage.isIsolated(SaveGame), "expedition locations uses the isolated test storage root")
	SaveGame.deleteSave()
	_resetSession()
	sceneManager = SceneManagerScene.instantiate()
	sceneManager.initialScene = ""
	sceneManager.autosaveEnabled = false
	get_tree().root.add_child.call_deferred(sceneManager)
	await get_tree().process_frame
	await get_tree().process_frame
	departure = TrailDepartureScene.instantiate()
	add_child(departure)
	departure.playerNearby = true
	await _run()
	await _cleanup()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _run() -> void:
	print("--- Authored plan and preflight ---")
	var plan: Array = ClearwaterGroveExpeditionPlan.buildDescriptors(1234)
	_check(bool(ClearwaterGroveExpeditionPlan.validateDescriptors(plan).get("success", false)), "the authored descriptor set validates")
	_check(plan.size() == 3, "three Clearwater Grove Locations are authored")
	var ids := {}
	var anchors := {}
	var definitions := {}
	for descriptor in plan:
		ids[str(descriptor.location_id)] = true
		anchors["%s|%s" % [str(descriptor.anchor_chunk), str(descriptor.anchor_tile)]] = true
		definitions[str(descriptor.definition_id)] = true
		_check(str(descriptor.input_set_id) == "Clearwater Grove", "%s shares the Clearwater Grove input set" % str(descriptor.location_id))
		_check(str(descriptor.scene_path) == ClearwaterGroveExpeditionPlan.SCENE_PATH, "%s uses the shared Clearwater Grove expedition scene" % str(descriptor.location_id))
	_check(ids.size() == 3 and anchors.size() == 3 and definitions.size() == 1 and definitions.has(ClearwaterGroveExpeditionPlan.DEFINITION_ID), "ids and anchors are distinct and all Locations share one Clearwater Grove expedition definition")
	var duplicate := plan.duplicate(true)
	duplicate[1].location_id = duplicate[0].location_id
	_check(!bool(ClearwaterGroveExpeditionPlan.validateDescriptors(duplicate).get("success", true)), "duplicate Location ids are rejected")
	var missing := plan.duplicate(true)
	missing[0].definition_id = "MissingClearwaterGroveDefinition"
	_check(!bool(ClearwaterGroveExpeditionPlan.validateDescriptors(missing).get("success", true)), "a missing generation definition is rejected")

	print("\n--- Authored Overworld anchors ---")
	_checkAuthoredAnchors()

	print("\n--- Lazysprings departure seeds the expedition ---")
	_prepareQuest()
	var started: bool = await _departFromLazysprings()
	_check(started, "the eligible departure starts the Trail and reaches the Overworld")
	_check(Locations.isOnTrail(), "the Trail is active")
	_check(TrailExpedition.hasExpedition(), "the herb expedition is seeded")
	var firstSeed: int = int(TrailExpedition.getExpeditionSeed())
	_check(firstSeed >= 0, "the first departure records a non-negative seed")
	var descriptors: Array = TrailExpedition.getLocationDescriptors()
	_check(descriptors.size() == 3, "exactly three descriptors are saved")
	_check(TrailExpedition.getReturnTownId() == "Lazysprings", "the return Town is the departure Town")
	for descriptor in descriptors:
		var session = TrailExpedition.getSession(str(descriptor.location_id))
		_check(session != null, "%s owns a generated session" % str(descriptor.location_id))
		if session != null:
			_check(session.layoutChunks.size() > 3, "the session seeds Clearwater Grove's generated production layout")
			_check(session.layoutChunks.has(Vector2i(0, 0)) and session.layoutChunks.has(Vector2i(1, 0)) and session.layoutChunks.has(Vector2i(0, 1)), "the seeded production layout keeps the entry, right and bottom chunks")
			_check(!session.isHarvested("anything"), "a fresh session carries no depletion")

	print("\n--- Dynamic Overworld areas ---")
	await _nextFrames(3)
	var overworldScene = sceneManager.get_current_scene()
	_check(_expeditionAreaCount() == 3, "three dynamic areas spawn at the saved anchors")
	_check(_expeditionEntranceGeometryValid(overworldScene, TrailExpedition.getLocationDescriptors()), "every active entrance has its marker texture, z-order and both collision diamonds")
	if overworldScene != null and overworldScene.has_method("removeFarawayObjects"):
		overworldScene.removeFarawayObjects()
		await _nextFrames(2)
	_check(_expeditionAreaCount() == 3, "chunk cleanup never frees expedition areas")
	var manifest = load(MAP_MANIFEST)
	_check(manifest.resolveLocation(str(descriptors[0].location_id)).is_empty(), "expedition Locations never enter the map manifest")

	print("\n--- Stream-out and exact reconstruction ---")
	var overworldStream = sceneManager.get_current_scene()
	var anchorCoordinates := OverworldCoordinates.makeHeadless()
	var expectedPositions := {}
	for value in TrailExpedition.getLocationDescriptors():
		var saved: Dictionary = value
		expectedPositions[str(saved.location_id)] = anchorCoordinates.chunkTileToWorld(saved.anchor_chunk, saved.anchor_tile)
	anchorCoordinates.dispose()
	var areasBefore: Dictionary = _expeditionAreaMap(overworldStream)
	_check(areasBefore.size() == 3, "the initial dynamic areas are indexed once by Location id")
	var streamedOut: bool = await _moveOverworldPlayer(overworldStream, Vector2i(8, 14), Vector2i(22, 38))
	_check(streamedOut, "the player streams outside every herb anchor")
	_check(_expeditionAreaCount() == 0, "every expedition area streams out with its anchor chunk")
	var streamedBack: bool = await _moveOverworldPlayer(overworldStream, Vector2i(8, 17), Vector2i(22, 38))
	_check(streamedBack, "the player returns to the chunk ring containing all herb anchors")
	_check(_expeditionAreaCount() == 3, "returning reconstructs exactly one area per kept descriptor")
	_check(_expeditionEntranceGeometryValid(overworldStream, TrailExpedition.getLocationDescriptors()), "streamed-back entrances restore their complete geometry")
	var areasAfter: Dictionary = _expeditionAreaMap(overworldStream)
	var rebuiltExactlyOnce := areasAfter.size() == 3
	for locationId in expectedPositions:
		var area = areasAfter.get(locationId, null)
		if area == null or area.position != expectedPositions[locationId] or area == areasBefore.get(locationId, null):
			rebuiltExactlyOnce = false
	_check(rebuiltExactlyOnce, "every streamed-back area is new, correctly anchored and not duplicated")

	print("\n--- Same-id descriptor rebuild ---")
	var reseedId := str(descriptors[0].location_id)
	var beforeReseed = _expeditionAreaMap(overworldStream).get(reseedId, null)
	var state: Dictionary = TrailExpedition.exportState()
	var exportedExpedition: Dictionary = state.expedition
	var exportedLocations: Array = exportedExpedition.locations
	var changedDescriptor: Dictionary = exportedLocations[0]
	var changedChunk: Dictionary = changedDescriptor.anchor_chunk
	var changedTile: Dictionary = changedDescriptor.anchor_tile
	var targetChunk := Vector2i(int(changedChunk.x), int(changedChunk.y))
	var targetTile := Vector2i(int(changedTile.x) + 1, int(changedTile.y))
	changedDescriptor["anchor_tile"] = { "x": targetTile.x, "y": targetTile.y }
	var imported: Dictionary = TrailExpedition.importState(state)
	_check(bool(imported.get("success", false)), "a same-id descriptor reseed imports")
	await _nextFrames(2)
	var afterReseed: Dictionary = _expeditionAreaMap(overworldStream)
	var rebuilt = afterReseed.get(reseedId, null)
	var expectedWorld: Vector2 = overworldStream._getCoordinates().chunkTileToWorld(targetChunk, targetTile)
	_check(afterReseed.size() == 3, "a same-id reseed leaves one area per descriptor")
	_check(rebuilt != null and rebuilt != beforeReseed and rebuilt.position == expectedWorld, "the same-id area is rebuilt at its new anchor")
	_check(beforeReseed == null or !is_instance_valid(beforeReseed), "the obsolete same-id area is detached and freed")

	print("\n--- Off-Trail refusal ---")
	Locations.endTrail()
	await _nextFrames(3)
	_check(_expeditionAreaCount() == 0, "ending the Trail removes the dynamic areas")
	_check(!TrailExpedition.hasExpedition(), "ending the Trail discards the expedition")
	var offTrailRefused := _tryEnterOffTrail(descriptors[0])
	_check(offTrailRefused, "an Off-Trail enter request is refused without changing scenes")


	print("\n--- Future departures reseed, never reuse ---")
	var reseeded: bool = await _departFromLazysprings()
	_check(reseeded, "a later eligible departure seeds a fresh expedition")
	var newDescriptors: Array = TrailExpedition.getLocationDescriptors()
	var newSeed: int = int(TrailExpedition.getExpeditionSeed())
	_check(newDescriptors.size() == 3, "the fresh expedition saves three descriptors")
	_check(str(newDescriptors[0].session_id) != str(descriptors[0].session_id), "the fresh expedition uses new session ids")
	_check(newSeed >= 0 and newSeed != firstSeed, "a later departure rolls a fresh seed instead of reusing the departure cycle seed")
	for descriptor in newDescriptors:
		var session = TrailExpedition.getSession(str(descriptor.location_id))
		_check(session != null and session.harvestedInteractableIds.is_empty(), "no cleared/depleted state carries over")
		_check(!TrailExpedition.isLocationCleared(str(descriptor.location_id)), "the fresh Location is not cleared")

	print("\n--- Entering, harvesting and returning ---")
	var descriptor: Dictionary = newDescriptors[0]
	var locationId := str(descriptor.location_id)
	_check(sceneManager._resolveScenePath("wfc_location", { "location": locationId }) == str(descriptor.scene_path), "the expedition descriptor supplies the shared scene path")
	var overworld = sceneManager.get_current_scene()
	var player = overworld.get_node_or_null("Actors/PlayerOverworldActor")
	_check(player != null, "the Overworld player exists")
	await _probeEntranceOverlap(descriptor)
	# The party stands on this area's anchor tile when it enters.
	var walkCoordinates = load("res://Overworld/OverworldCoordinates.gd").makeHeadless()
	player.position = walkCoordinates.chunkTileToWorld(descriptor.anchor_chunk, descriptor.anchor_tile)
	walkCoordinates.dispose()
	await get_tree().physics_frame
	overworld._enterExpeditionLocation(player, descriptor)
	_check(await _awaitSceneKey("wfc_location"), "the generated herb Location loads")
	var map = sceneManager.get_current_scene()
	if !_check(sceneManager.currentSceneKey == "wfc_location" and map != null and map.has_method("getPlayer") and await _awaitReady(map), "the herb Location becomes resume-ready"):
		return
	_check(!map.isLocationEventOpen() and map.session.getChunkEventState(map.session.entryChunk).is_empty(), "the herb entry chunk opens and records no event")
	await _resolve_herb_event(map)
	var spawnCell: Vector2i = map._map().local_to_map(map.getPlayer().position)
	print("spawn=", map.getPlayer().position, " cell=", spawnCell, " inside=", map._isInsidePlayableArea(map.getPlayer().position), " walkable=", map._isWalkableTile(spawnCell), " entryChunk=", map.entryChunk, " current=", map.currentChunk, " border=", map.entryBorder)
	_check(map._isInsidePlayableArea(map.getPlayer().position), "the player spawns inside the playable grid")
	_check(map._isWalkableTile(spawnCell), "the player spawns on a walkable tile")
	_check(_borderSensorsOutside(map), "border sensors sit outside the playable grid")
	_check(_generatedNodeAlignment(map), "generated trees, herbs and the exit align with their tiles")
	_check(_arrivalClearanceRule(map), "arrival rejects one-tile pockets and accepts corridors")
	_check(map.session != null and str(map.session.instanceId) == str(descriptor.session_id), "the map is bound to the expedition session")
	_check(map.chunkSize == Vector2i(32, 64) and map.session.chunkSize == map.chunkSize, "the expedition herb Location uses 32x64 chunks")
	_check(map.session.layoutChunks.size() > 3, "the expedition herb Location keeps the generated Clearwater Grove layout")
	var overview = map.get_node_or_null("LocationOverviewMap")
	_check(overview != null and map.getOverviewMap() == overview, "the expedition-generated scene binds its overview")
	_check(overview != null and overview.session == map.session, "the overview reads the expedition session")
	_check(GeneratedLocations.getStaticSession(locationId) == null, "the expedition overview needs no static session")
	_check(overview != null and overview.graph.visibleNodeCount() == 1, "the expedition overview starts with the displayed entry chunk")
	_check(TrailExpedition.isLocationVisited(locationId), "entering the generated Location marks it visited")
	await _waitForChunk(map, str(descriptor.session_id))
	_check(str(map.session.instanceId).begins_with("expedition:%d:" % newSeed), "the recorded reachability regression uses departure seed %d" % newSeed)
	var reachability: Dictionary = _herbReachabilityReport(map)
	_check(bool(reachability.valid), "seed %s keeps every border, arrival and herb reachable: %s" % [
		str(map.session.sessionSeed), str(reachability.errors),
	])
	var source = _firstHerbSource(map)
	_check(source != null, "a persistent herb source is displayed")
	var harvestedSourceId := ""
	var pickedHerbName := ""
	if source != null:
		var sourceId := str(source.sourceId)
		harvestedSourceId = sourceId
		pickedHerbName = str(HerbDataScript.getHerb(str(source.herbId)).get("displayName", ""))
		_check(map.requestHerbHarvest(source), "the map opens Clean Cut for the source")
		await get_tree().process_frame
		var overlay = map.get_node_or_null("Minigame").get_child(0) if map.get_node_or_null("Minigame").get_child_count() > 0 else null
		_check(overlay != null, "the Clean Cut overlay is hosted by the Location")
		if overlay != null:
			var harvestResult: Dictionary = await _drivePerfectCut(overlay)
			await _nextFrames(3)
			var lootAfterCommit: int = TrailExpedition.getPendingLootTotal(QUEST_ID)
			_check(lootAfterCommit >= 4, "the harvest queues quest loot for the Trail Return")
			_check(map.session.isHarvested(sourceId), "the source is depleted by the owner")
			_check(_worldHerbSource(map, sourceId) == null, "the depleted plant is removed from the world")
			_check(is_instance_valid(overlay) and map._harvestOverlay == overlay, "the committed result remains open until acknowledged")
			_check(str(overlay._title.text).contains(pickedHerbName), "the held result names the harvested herb")
			var presented := false
			for _frame in 120:
				if overlay.isResultPresentationComplete():
					presented = true
					break
				await get_tree().process_frame
			_check(presented and str(overlay._harvestCount.text) == "12", "the held result counts up the committed herbs")
			_check(str(overlay._status.text) == "Quality 8", "the held result shows the committed quality")
			_check(str(overlay._prompt.text).contains("INTERACT to continue"), "the held result prompts for acknowledgement")
			var harvestPlayer = map.getPlayer()
			_check(harvestPlayer.paused, "the player remains paused while the result is held")
			_check(!map.requestChunkCrossing("right"), "chunk transitions are blocked while the result is held")
			_check(!sceneManager.canOpenJournal(), "the Journal is blocked while the result is held")
			sceneManager.toggleJournal()
			_check(!sceneManager.journal.isOpen, "Journal activation is ignored while the result is held")
			overlay._unhandled_input(_actionEvent("INTERACT"))
			await _nextFrames(2)
			_check(map._harvestOverlay == null and !is_instance_valid(overlay), "the result closes exactly once after confirmation")
			_check(!harvestPlayer.paused, "acknowledging the result returns player control")
			_check(sceneManager.canOpenJournal(), "the Journal reopens after acknowledgement")
			_check(TrailExpedition.getPendingLootTotal(QUEST_ID) == lootAfterCommit, "acknowledging the result grants nothing again")
			var duplicateHarvest: Dictionary = TrailExpedition.commitHerbHarvest(locationId, harvestResult)
			_check(!bool(duplicateHarvest.get("success", true)) and str(duplicateHarvest.get("reason", "")) == "already_harvested", "a duplicate harvest is refused")
			_check(TrailExpedition.getPendingLootTotal(QUEST_ID) == lootAfterCommit, "the duplicate pays nothing")
		# Depletion survives leaving and revisiting the chunk.
		var transition = map.get_node_or_null("ChunkTransition")
		_check(transition is CanvasLayer and is_equal_approx(float(transition.FADE_SECONDS), 0.5), "expedition crossings use the shared half-second chunk fade")
		_check(map.requestChunkCrossing("right"), "a crossing away from the chunk is accepted")
		_check(map.getTransitionState() == LocationMapBase.TransitionState.FADING_OUT and map.getPlayer().paused and map.blocksJournal(), "an expedition crossing locks controls in FADING_OUT")
		await _awaitChunk(map, Vector2i(1, 0))
		_check(map.getTransitionState() == LocationMapBase.TransitionState.ACTIVE and !map.getPlayer().paused, "the expedition fade sequence restores control after arrival")
		await _resolve_herb_event(map)
		_check(map.requestChunkCrossing("left"), "the party returns to the entry chunk")
		await _awaitChunk(map, Vector2i.ZERO)
		await _resolve_herb_event(map)
		_check(_worldHerbSource(map, sourceId) == null, "the depleted source does not respawn on revisit")
		_check(map.requestChunkCrossing("right"), "the party crosses back to the event-bearing chunk before saving")
		await _awaitChunk(map, Vector2i(1, 0))
		await _resolve_herb_event(map)

	print("\n--- Save and Continue inside the expedition Location ---")
	var recordedChunk: Vector2i = map.currentChunk
	var recordedPosition: Vector2 = map.getPlayer().position
	var recordedEventState: Dictionary = map.session.getChunkEventState(recordedChunk)
	var previousMapId: int = map.get_instance_id()
	_check(not recordedEventState.is_empty() and bool(recordedEventState.get("resolved", false)), "the expedition discovered chunk holds its resolved event plan")
	_check(Locations.captureResumeCheckpoint("wfc_location", recordedPosition), "a safe boundary captures the expedition resume")
	var saved: Dictionary = SaveGame.save()
	if !bool(saved.get("success", false)):
		printerr("  save rejected: %s / %s" % [str(saved.get("reason", "")), SaveGame.getLastError()])
	_check(bool(saved.get("success", false)), "the expedition-owned session saves")
	sceneManager.change_scene("main_menu")
	_check(await _awaitSceneKey("main_menu"), "Continue starts from the production Main Menu")
	_check(sceneManager.continueGame(), "Continue accepts the expedition resume")
	var continued = await _awaitCurrentScene()
	var continuedReady: bool = continued != null and await _awaitReady(continued)
	if !_check(continuedReady, "the continued herb Location becomes ready"):
		return
	_check(continued.get_instance_id() != previousMapId, "Continue replaces the previous Location scene")
	_check(continued.name == "ClearwaterGroveExpedition", "Continue loads the shared Clearwater Grove expedition scene instead of a runtime-id path")
	_check(str(Locations.currentLocation) == locationId, "Continue restores the runtime Location id")
	_check(continued.currentChunk == recordedChunk, "Continue restores the recorded herb chunk")
	_check(continued.session != null and str(continued.session.instanceId) == str(descriptor.session_id), "Continue restores the expedition session")
	_check(continued.session.isHarvested(harvestedSourceId), "depletion survives Continue")
	_check(continued.session.getChunkEventState(recordedChunk) == recordedEventState, "Continue preserves the expedition chunk event plan")
	map = continued
	_check(map.requestChunkCrossing("left"), "the continued party returns to the entry chunk for the Overworld exit")
	await _awaitChunk(map, Vector2i.ZERO)
	await _resolve_herb_event(map)

	print("\n--- Exact Overworld return ---")
	var anchorChunk: Vector2i = descriptor.anchor_chunk
	var anchorTile: Vector2i = descriptor.anchor_tile
	_check(await _leaveThroughExit(map), "the explicit exit returns to the Overworld")
	for _frame in 30:
		await get_tree().physics_frame
	var returnedOverworld = sceneManager.get_current_scene()
	var returnedPlayer = returnedOverworld.get_node_or_null("Actors/PlayerOverworldActor") if returnedOverworld != null else null
	_check(sceneManager.currentSceneKey == "overworld" and !sceneManager.transitioning, "the Overworld remains active after return physics settle")
	_check(returnedOverworld != null and returnedOverworld.has_method("removeFarawayObjects"), "return physics settle does not spawn another generated map")
	_check(!is_instance_valid(map), "the exited generated Location stays closed after physics settle")
	_check(returnedPlayer != null, "the Overworld player remains present after physics settle")
	# The Overworld restores the entrance through the shared cell<->tile mapping,
	# so the returned anchor is the same tile the party entered from.
	var coordinates = load("res://Overworld/OverworldCoordinates.gd").makeHeadless()
	var mapped: Dictionary = coordinates.cellToChunkTile(coordinates.worldToCell(coordinates.chunkTileToWorld(anchorChunk, anchorTile)))
	coordinates.dispose()
	var expectedChunk: Vector2i = mapped.get("chunk", anchorChunk)
	var expectedTile: Vector2i = mapped.get("tile", anchorTile)
	_check(returnedOverworld != null and returnedOverworld.currentChunk == expectedChunk, "the returned player stays in the entrance chunk after physics settle")
	var returnEntranceWorld: Vector2 = returnedOverworld._getCoordinates().chunkTileToWorld(expectedChunk, expectedTile) if returnedOverworld != null else Vector2.ZERO
	_check(returnedPlayer != null and returnedPlayer.position.distance_to(returnEntranceWorld) < 1.0, "the player remains at the exact entrance tile after physics settle")
	_check(_expeditionEntranceGeometryValid(returnedOverworld, newDescriptors), "the returned Overworld restores every entrance marker and collision diamond")
	var returnArea = _expeditionAreaMap(returnedOverworld).get(locationId, null)
	_check(returnArea != null and !bool(returnArea.get_meta("entry_armed", true)), "the return entrance stays disarmed until the player leaves it")
	var movedAway: bool = await _moveOverworldPlayer(returnedOverworld, anchorChunk, Vector2i(2, 2))
	for _frame in 2:
		await get_tree().physics_frame
	var armedArea = _expeditionAreaMap(returnedOverworld).get(locationId, null)
	_check(movedAway, "the player moves clear of the return tile")
	_check(armedArea != null and armedArea == returnArea, "leaving within the same chunk keeps the return entrance")
	_check(armedArea != null and bool(armedArea.get_meta("entry_armed", false)), "the entrance re-arms after the player leaves the return tile")
	if Overworld.spawnChunk != expectedChunk or Overworld.spawnTile != expectedTile:
		printerr("FAIL: the return anchor is the exact entrance tile (expected %s/%s, got %s/%s)" % [
			str(expectedChunk), str(expectedTile), str(Overworld.spawnChunk), str(Overworld.spawnTile)
		])
		failures += 1
	else:
		print("PASS: the return anchor is the exact entrance tile")



func _prepareQuest() -> void:
	Quests.startQuest(QUEST_ID)
	for objectiveId in ["arrive_in_lazysprings", "plan_the_continental_robbery"]:
		Quests.completeObjective(QUEST_ID, objectiveId)
	Locations.enterTown("Lazysprings")


func _departFromLazysprings() -> bool:
	_prepareQuest()
	# A previous herb visit leaves the party out on the Overworld; the departure
	# interaction only starts a Trail from the Town context.
	Locations.enterTown("Lazysprings")
	# The party stands at the Lazysprings entrance when it departs, so the
	# Overworld re-entry anchor is the Town tile and the herb anchors are streamed.
	Overworld.setSpawn(Vector2i(8, 17), Vector2i(22, 38))
	departure.playerNearby = true
	departure.activate()
	var deadline := Time.get_ticks_msec() + 20000
	while sceneManager.currentSceneKey != "overworld" and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	while sceneManager.transitioning and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return sceneManager.currentSceneKey == "overworld"


func _expeditionAreaCount() -> int:
	return _expeditionAreaMap(sceneManager.get_current_scene()).size()


## Dynamic areas of the live Overworld keyed by exact Location id.
## param: overworld Node, or null when another scene is active.
func _expeditionAreaMap(overworld: Node) -> Dictionary:
	var areas := {}
	if overworld == null or sceneManager.currentSceneKey != "overworld":
		return areas
	var locations = overworld.get_node_or_null("Locations")
	if locations == null:
		return areas
	for child in locations.get_children():
		if child.is_in_group("expedition_locations"):
			areas[str(child.name)] = child
	return areas


## Teleports the real Overworld player and waits for the chunk stream to settle.
## param: overworld Node; chunk/tile Vector2i destination.
func _moveOverworldPlayer(overworld: Node, chunk: Vector2i, tile: Vector2i) -> bool:
	if overworld == null:
		return false
	var player = overworld.get_node_or_null("Actors/PlayerOverworldActor")
	if player == null:
		return false
	player.position = overworld._getCoordinates().chunkTileToWorld(chunk, tile)
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		if overworld.currentChunk == chunk and !overworld.loadingChunk:
			return true
		await get_tree().process_frame
	return false


## Every active descriptor must own a correctly anchored entrance marker plus the
## authored tile diamond and the player-body-level diamond. The real-body overlap
## probe remains focused on one descriptor.
## param: overworld Node; descriptors Array of saved descriptor Dictionaries.
func _expeditionEntranceGeometryValid(overworld: Node, descriptors: Array) -> bool:
	if overworld == null or sceneManager.currentSceneKey != "overworld":
		return false
	var areas: Dictionary = _expeditionAreaMap(overworld)
	var activeDescriptors := []
	for value in descriptors:
		if !(value is Dictionary):
			continue
		var candidate: Dictionary = value
		var chunk = candidate.get("anchor_chunk", null)
		if chunk is Vector2i and OverworldChunkStreamCache.isKept(chunk, overworld.currentChunk, overworld.currentlyLoadedChunks):
			activeDescriptors.append(candidate)
	if areas.size() != activeDescriptors.size():
		return false
	var bodyOffset: Vector2 = overworld._playerBodyOffset()
	for value in activeDescriptors:
		var descriptor: Dictionary = value
		var locationId := str(descriptor.get("location_id", ""))
		var area = areas.get(locationId, null)
		if area == null:
			return false
		var expectedPosition: Vector2 = overworld._getCoordinates().chunkTileToWorld(
			descriptor.anchor_chunk, descriptor.anchor_tile)
		if area.position != expectedPosition:
			return false
		var marker = area.get_node_or_null("Marker")
		var markerSprite = marker.get_node_or_null("Sprite2D") if marker != null else null
		if marker == null or !marker.is_visible_in_tree() or marker.z_index <= 0:
			return false
		if marker.get("icon") == null or markerSprite == null or markerSprite.texture == null:
			return false
		if markerSprite.texture.resource_path != "res://Assets/Icons/ClearwaterGroveIcon.png":
			return false
		if !marker.scale.is_equal_approx(Vector2.ONE):
			return false
		var authoredDiamond := false
		var bodyDiamond := false
		var diamondCount := 0
		for child in area.get_children():
			if !(child is CollisionShape2D):
				continue
			diamondCount += 1
			if child.disabled or !(child.shape is ConvexPolygonShape2D) or child.shape.points.size() < 4:
				return false
			if child.position.is_zero_approx():
				authoredDiamond = true
			elif !bodyOffset.is_zero_approx() and child.position.is_equal_approx(bodyOffset):
				bodyDiamond = true
			else:
				return false
		if !authoredDiamond:
			return false
		if bodyOffset.is_zero_approx():
			if diamondCount != 1:
				return false
		elif diamondCount != 2 or !bodyDiamond:
			return false
	return true


## The authored anchors are production content: each must be inside its own
## chunk, land on a walkable cell, and sit outside the Lazysprings town chunk.
func _checkAuthoredAnchors() -> void:
	var coordinates := OverworldCoordinates.makeHeadless()
	var reader := OverworldChunkReader.new(coordinates)
	var tileSet: TileSet = load(WorldData.TEMPLATE_TILESET_PATH)
	var cellsByChunk := {}
	var chunks := {}
	for anchorValue in ClearwaterGroveExpeditionPlan.ANCHORS:
		var anchor: Dictionary = anchorValue
		var chunk: Vector2i = anchor.chunk
		chunks[chunk] = true
		if !cellsByChunk.has(chunk):
			var packed = load("res://Overworld/Overworld Chunks/#%d#%d.tscn" % [chunk.x, chunk.y])
			var cells: PackedInt32Array = reader.readCells(chunk, packed)
			var byCell := {}
			var index := 0
			while index + 5 < cells.size():
				byCell[Vector2i(cells[index], cells[index + 1])] = Vector3i(cells[index + 2], cells[index + 3], cells[index + 4])
				index += 6
			cellsByChunk[chunk] = byCell
		var tile: Vector2i = anchor.tile
		_check(tile.x >= 0 and tile.y >= 0 and tile.x < HelperVariables.overworldChunkSize.x and tile.y < HelperVariables.overworldChunkSize.y, "herb anchor %s/%s is inside its chunk" % [str(chunk), str(tile)])
		var cell: Vector2i = coordinates.chunkTileToCell(chunk, tile)
		var record: Vector3i = (cellsByChunk[chunk] as Dictionary).get(cell, Vector3i(-1, -1, -1))
		_check(record.x >= 0, "herb anchor %s/%s has terrain" % [str(chunk), str(tile)])
		_check(_walkableAnchor(tileSet, record), "herb anchor %s/%s is walkable" % [str(chunk), str(tile)])
	_check(!chunks.has(Vector2i(8, 17)), "herb anchors stay out of the Lazysprings town chunk")
	_check(chunks.size() == 3, "the herb anchors use the three surrounding chunks")
	coordinates.dispose()


func _walkableAnchor(tileSet: TileSet, tile: Vector3i) -> bool:
	if tile.x < 0 or !tileSet.has_source(tile.x):
		return false
	var source := tileSet.get_source(tile.x) as TileSetAtlasSource
	if source == null:
		return false
	var coords := Vector2i(tile.y, tile.z)
	if !source.has_tile(coords):
		return false
	var data := source.get_tile_data(coords, 0)
	return data == null or data.get_collision_polygons_count(0) == 0


## The real player body must trigger an expedition entrance by standing on the
## marked tile; the one-tile area also carries a body-level diamond for the
## Overworld actor's offset collision shape.
func _probeEntranceOverlap(descriptor: Dictionary) -> void:
	print("\n--- Walking onto an expedition entrance ---")
	var overworld = sceneManager.get_current_scene()
	var player = overworld.get_node_or_null("Actors/PlayerOverworldActor")
	var area = overworld.get_node_or_null("Locations/" + str(descriptor.location_id))
	if !_check(player != null and area != null, "the Overworld player and the entrance area exist"):
		return
	var connections: Array = area.body_entered.get_connections()
	for connection in connections:
		area.body_entered.disconnect(connection.callable)
	var originalArmed := bool(area.get_meta("entry_armed", true))
	area.set_meta("entry_armed", false)
	var coordinates := OverworldCoordinates.makeHeadless()
	var anchorWorld: Vector2 = coordinates.chunkTileToWorld(descriptor.anchor_chunk, descriptor.anchor_tile)
	coordinates.dispose()
	var marker = area.get_node_or_null("Marker")
	var markerSprite = marker.get_node_or_null("Sprite2D") if marker != null else null
	_check(marker != null and marker.is_visible_in_tree() and marker.z_index > 0 and markerSprite != null and markerSprite.texture != null, "the entrance marker draws above the map with its herb icon")
	var bodyShape = player.get_node_or_null("CollisionShape2D")
	var originalPosition: Vector2 = player.position
	player.position = anchorWorld
	for _frame in 4:
		await get_tree().physics_frame
	_check(area.overlaps_body(player), "the player body triggers the entrance while standing on the marked tile")
	if bodyShape is CollisionShape2D:
		player.position = anchorWorld - bodyShape.position
		for _frame in 4:
			await get_tree().physics_frame
		_check(area.overlaps_body(player), "the entrance also triggers from the approach side")
	player.position = originalPosition
	for _frame in 2:
		await get_tree().physics_frame
	if is_instance_valid(area):
		for connection in connections:
			area.body_entered.connect(connection.callable)
		area.set_meta("entry_armed", originalArmed)


## The Off-Trail entry path must refuse without a scene change.
func _tryEnterOffTrail(descriptor: Dictionary) -> bool:
	var overworld = sceneManager.get_current_scene()
	if overworld == null or sceneManager.currentSceneKey != "overworld":
		return false
	var player = overworld.get_node_or_null("Actors/PlayerOverworldActor")
	if player == null:
		return false
	overworld._enterExpeditionLocation(player, descriptor)
	return sceneManager.currentSceneKey == "overworld"


func _awaitSceneKey(sceneKey: String) -> bool:
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		if sceneManager.currentSceneKey == sceneKey and !sceneManager.transitioning:
			return true
		await get_tree().process_frame
	return false


## Every required opening, recorded safe arrival and herb must share one gameplay
## component in each generated chunk. This is the production-seed reachability gate.
func _herbReachabilityReport(map) -> Dictionary:
	var generated: Array = map.generatedChunks.keys()
	var errors: Array[String] = Reachability.layoutErrors(
		map.generatedChunks, generated, map.chunkSize)
	return { "valid": errors.is_empty(), "errors": errors }


## Each generated border sensor must sit outside the playable grid; a sensor
## inside it would fire phantom chunk crossings while the player walks.
func _borderSensorsOutside(map) -> bool:
	var exits = map.get_node_or_null("Entities/Exits")
	if exits == null:
		return false
	for area in exits.get_children():
		for child in area.get_children():
			if child is CollisionShape2D and map._isInsidePlayableArea(child.global_position):
				return false
	return true


## Every generated tree, herb and the exit must map back to the tile it was
## authored on; a neighbour-centre polygon would shift blocking hitboxes a cell.
func _generatedNodeAlignment(map) -> bool:
	var tileMap = map._map()
	var checked := 0
	for node in map.get_node("Entities/Interactables").get_children():
		var source := str(node.get("sourceId"))
		if source.is_empty():
			continue
		var parts := source.split("|")
		if parts.size() < 3:
			continue
		var tileParts := str(parts[2]).split(",")
		if tileParts.size() != 2:
			continue
		var authored := Vector2i(int(tileParts[0]), int(tileParts[1]))
		if tileMap.local_to_map(node.position) != authored:
			print("ALIGN MISMATCH node=", node.name, " cell=", tileMap.local_to_map(node.position), " authored=", authored)
			return false
		checked += 1
	for node in map.get_node("Entities/Interactables").get_children():
		if str(node.get("sourceId")).is_empty() and str(node.name).contains("GeneratedLocationExit"):
			if tileMap.local_to_map(node.position) != tileMap.local_to_map(map.getPlayer().position):
				return false
			checked += 1
	var vegetationByTile := {}
	for entryValue in map.generatedChunks.get(map.currentChunk, {}).get("vegetation", []):
		var entry: Dictionary = entryValue
		vegetationByTile[entry.get("tile", Vector2i.ZERO)] = entry
	for tree in map.get_node("Entities/OutdoorObjects").get_children():
		if !(tree is OutdoorObject):
			print("ALIGN MISMATCH tree=", tree.name, " uses ", tree.get_class(), " instead of OutdoorObject")
			return false
		var treeCell: Vector2i = tileMap.local_to_map(tree.position)
		if !vegetationByTile.has(treeCell) or tree.position != tileMap.map_to_local(treeCell):
			print("ALIGN MISMATCH tree=", tree.name, " cell=", treeCell, " position=", tree.position)
			return false
		var vegetationEntry: Dictionary = vegetationByTile[treeCell]
		var presentation: Dictionary = map._vegetationPresentation(
			str(map.generatedChunks.get(map.currentChunk, {}).get("generationType", "")),
			str(vegetationEntry.get("kind", "tree"))
		)
		var sprite = tree.get_node_or_null("Sprite2D")
		var expectedOffset: Vector2 = map._vegetationSpriteOffset(presentation, str(vegetationEntry.get("kind", "tree")), sprite.texture if sprite != null else null)
		if sprite == null or sprite.offset != expectedOffset:
			print("ALIGN MISMATCH tree=", tree.name, " sprite_offset=", sprite.offset if sprite != null else "missing")
			return false
		checked += 1
	return checked > 0


## The arrival rule must reject a walkable tile with no second walkable
## neighbour (a one-tile pocket) and accept a two-neighbour corridor tile.
func _arrivalClearanceRule(map) -> bool:
	var saved = map.generatedChunks.get(map.currentChunk)
	var tiles := {}
	for y in range(0, 48):
		for x in range(0, 24):
			tiles[Vector2i(x, y)] = 3
	tiles[Vector2i(10, 10)] = 1
	tiles[Vector2i(10, 11)] = 1
	tiles[Vector2i(10, 12)] = 1
	map.generatedChunks[map.currentChunk] = { "tiles": tiles }
	var pocketRejected: bool = !map._isValidArrivalTile(Vector2i(10, 10))
	var corridorAccepted: bool = map._isValidArrivalTile(Vector2i(10, 11))
	map.generatedChunks[map.currentChunk] = saved
	return pocketRejected and corridorAccepted


## Waits for a completed transition and returns the live generated map.
func _awaitCurrentScene():
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		if sceneManager != null and !sceneManager.transitioning:
			var scene: Node = sceneManager.get_current_scene()
			if scene != null and scene.has_method("isResumeReady"):
				return scene
	return null


func _awaitReady(map) -> bool:
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline and is_instance_valid(map) and !map.isResumeReady():
		await get_tree().process_frame
	var ready: bool = is_instance_valid(map) and map.isResumeReady()
	if !ready:
		print("READY TIMEOUT map=", map, " key=", sceneManager.currentSceneKey, " transitioning=", sceneManager.transitioning, " state=", map.getTransitionState() if map != null and map.has_method("getTransitionState") else -1, " chunks=", map.generatedChunks.size() if map != null and "generatedChunks" in map else -1, " session=", map.session if map != null and "session" in map else null, " player=", map.getPlayer() if map != null and map.has_method("getPlayer") else null)
	return ready


func _waitForChunk(map, sessionId: String) -> void:
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		if map.session != null and str(map.session.instanceId) == sessionId and map.generatedChunks.size() > 1 and map.isGenerationIdle():
			return
		await get_tree().process_frame


func _firstHerbSource(map):
	for node in map.get_node("Entities/Interactables").get_children():
		if str(node.get("sourceId")) != "" and node.has_method("activate") and node.get("herbId") != null:
			return node
	return null


func _worldHerbSource(map, sourceId: String):
	for node in map.get_node("Entities/Interactables").get_children():
		if str(node.get("sourceId")) == sourceId:
			return node
	return null


## Four perfect cuts through the real overlay; returns the one owner result.
func _drivePerfectCut(overlay) -> Dictionary:
	var results := []
	overlay.finished.connect(func(result): results.append(result))
	for index in 4:
		overlay._marker = float(overlay._bands[overlay._cutIndex])
		overlay._resolveCut()
		if index < 3:
			overlay._startCut()
	await get_tree().process_frame
	return results[0] if results.size() == 1 else {}


func _resolve_herb_event(map) -> void:
	for _frame in 2:
		await get_tree().process_frame
	if map == null or !map.has_method("isLocationEventOpen") or !map.isLocationEventOpen():
		return
	var view: Dictionary = Events.getView()
	var eventId := str(view.get("event_id", ""))
	var zone := str(map._locationEventZone())
	var definition: Dictionary = Events.catalog.getEvent("location", zone, eventId)
	var choiceId := _flavor_choice_id(definition, str(view.get("step_id", "")))
	if choiceId != "":
		Events.choose(choiceId)
		Events.acknowledge()
	elif Events.isActive():
		Events.cancelActive()
	await _nextFrames(3)


func _flavor_choice_id(definition: Dictionary, stepId: String) -> String:
	var steps: Dictionary = definition.get("steps", {})
	var step: Dictionary = steps.get(stepId, {})
	for choiceValue in step.get("choices", []):
		if !(choiceValue is Dictionary):
			continue
		var choice: Dictionary = choiceValue
		if choice.has("next_step"):
			continue
		var outcome: Dictionary = choice.get("outcome", {})
		if str(outcome.get("kind", "")) in ["none", "text"]:
			return str(choice.get("id", ""))
	return ""


func _awaitChunk(map, chunk: Vector2i) -> bool:
	var deadline := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline:
		if map.currentChunk == chunk and map.getTransitionState() == 0:
			return true
		await get_tree().physics_frame
	return false


func _actionEvent(action: String) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	return event


func _leaveThroughExit(map) -> bool:
	var exit = null
	for node in map.get_node("Entities/Interactables").get_children():
		if node.get("sourceId") == null and node.has_method("activate"):
			exit = node
			break
	if exit == null:
		return false
	var player = map.getPlayer()
	player.position = exit.position
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	if !is_instance_valid(exit) or !exit.canActivate():
		return false
	exit.activate()
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		if sceneManager.currentSceneKey == "overworld" and !sceneManager.transitioning:
			return true
		await get_tree().process_frame
	return false


func _nextFrames(count: int) -> void:
	for index in count:
		await get_tree().process_frame


func _resetSession() -> void:
	Party.resetForNewGame()
	Quests.resetForNewGame()
	Locations.resetForNewGame(4242)
	TrailExpedition.resetForNewGame()
	QuestFund.resetForNewGame()
	GeneratedLocations.releaseAllStaticSessions()
	Quests.loadCatalog(load(CATALOG_PATH))


func _cleanup() -> void:
	SaveGame.deleteSave()
	_resetSession()
	SaveGame.deleteSave()
	if departure != null and is_instance_valid(departure):
		var departureNode = departure
		departureNode.queue_free()
		if departureNode.is_inside_tree():
			await departureNode.tree_exited
	if sceneManager != null and is_instance_valid(sceneManager):
		var manager = sceneManager
		manager.queue_free()
		if manager.is_inside_tree():
			await manager.tree_exited
	await get_tree().process_frame
	var music = get_node_or_null("/root/MusicPlayer")
	if music != null and music.has_method("shutdown"):
		music.shutdown()
	if Overworld._coordinates != null:
		Overworld._coordinates.dispose()
		Overworld._coordinates = null
	await get_tree().process_frame
	await get_tree().create_timer(0.1).timeout
	Locations.generationSeedOverride = _prior_generation_seed_override
	storage.cleanup()


func _check(condition: bool, message: String) -> bool:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
	return condition

