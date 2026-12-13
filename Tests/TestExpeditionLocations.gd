extends Node

## Scene-run proof of the production herb-trail slice
## (Docs/System Design/Generated Location Polish.md §15 B3.5b).
##
## Covers the authored descriptor set, the Lazysprings departure preflight and
## seeding, the dynamic Overworld areas (spawn, removal, reseed), entry with the
## explicit generated context, Clean Cut harvesting through the Location map,
## persisted depletion, the exact return anchor and Off-Trail refusal.
## Run as TestExpeditionLocations.tscn.

const SceneManagerScene = preload("res://Nodes/Scene Manager/SceneManager.tscn")
const TrailDepartureScene = preload("res://Location/Entities/Trail/TrailDeparture.tscn")
const HerbTrailPlan = preload("res://Data/Herbs/HerbTrailPlan.gd")
const CATALOG_PATH := "res://Data/Quests/QuestCatalog.tres"
const MAP_MANIFEST := "res://Data/Overworld/OverworldMapData.tres"
const SAVE_PATH := "user://expedition_locations_test.json"
const QUEST_ID := "bank_robbery"

var failures := 0
var sceneManager: Node
var departure: Node


func _ready() -> void:
	SaveGame.savePath = SAVE_PATH
	SaveGame.activeSlot = ""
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
	var plan: Array = HerbTrailPlan.buildDescriptors(1234)
	_check(bool(HerbTrailPlan.validateDescriptors(plan).get("success", false)), "the authored descriptor set validates")
	_check(plan.size() == 3, "three herb Locations are authored")
	var ids := {}
	var anchors := {}
	var definitions := {}
	for descriptor in plan:
		ids[str(descriptor.location_id)] = true
		anchors["%s|%s" % [str(descriptor.anchor_chunk), str(descriptor.anchor_tile)]] = true
		definitions[str(descriptor.definition_id)] = true
		_check(str(descriptor.input_set_id) == "Clearwater Grove", "%s shares the Clearwater Grove input set" % str(descriptor.location_id))
		_check(str(descriptor.scene_path) == HerbTrailPlan.SCENE_PATH, "%s uses the shared herb scene" % str(descriptor.location_id))
	_check(ids.size() == 3 and anchors.size() == 3 and definitions.size() == 3, "ids, anchors and definitions are distinct")
	var duplicate := plan.duplicate(true)
	duplicate[1].location_id = duplicate[0].location_id
	_check(!bool(HerbTrailPlan.validateDescriptors(duplicate).get("success", true)), "duplicate Location ids are rejected")
	var missing := plan.duplicate(true)
	missing[0].definition_id = "MissingHerbDefinition"
	_check(!bool(HerbTrailPlan.validateDescriptors(missing).get("success", true)), "a missing generation definition is rejected")

	print("\n--- Lazysprings departure seeds the expedition ---")
	_prepareQuest()
	var started: bool = await _departFromLazysprings()
	_check(started, "the eligible departure starts the Trail and reaches the Overworld")
	_check(Locations.isOnTrail(), "the Trail is active")
	_check(TrailExpedition.hasExpedition(), "the herb expedition is seeded")
	var descriptors: Array = TrailExpedition.getLocationDescriptors()
	_check(descriptors.size() == 3, "exactly three descriptors are saved")
	_check(TrailExpedition.getReturnTownId() == "Lazysprings", "the return Town is the departure Town")
	for descriptor in descriptors:
		var session = TrailExpedition.getSession(str(descriptor.location_id))
		_check(session != null, "%s owns a generated session" % str(descriptor.location_id))
		if session != null:
			_check(session.layoutChunks.size() == 3, "the session keeps its small authored layout")
			_check(!session.isHarvested("anything"), "a fresh session carries no depletion")

	print("\n--- Dynamic Overworld areas ---")
	await _nextFrames(3)
	_check(_expeditionAreaCount() == 3, "three dynamic areas spawn at the saved anchors")
	var manifest = load(MAP_MANIFEST)
	_check(manifest.resolveLocation(str(descriptors[0].location_id)).is_empty(), "expedition Locations never enter the map manifest")

	print("\n--- Off-Trail refusal ---")
	Locations.endTrail()
	await _nextFrames(3)
	_check(_expeditionAreaCount() == 0, "ending the Trail removes the dynamic areas")
	_check(!TrailExpedition.hasExpedition(), "ending the Trail discards the expedition")
	var offTrailRefused := _tryEnterOffTrail(descriptors[0])
	_check(offTrailRefused, "an Off-Trail enter request is refused without changing scenes")


	print("\n--- Future departures reseed, never reuse ---")
	var secondSeed: int = HerbTrailPlan.departureSeed(Locations.trailDepartureId + 1)
	var reseeded: bool = await _departFromLazysprings()
	_check(reseeded, "a later eligible departure seeds a fresh expedition")
	var newDescriptors: Array = TrailExpedition.getLocationDescriptors()
	_check(newDescriptors.size() == 3, "the fresh expedition saves three descriptors")
	_check(str(newDescriptors[0].session_id) != str(descriptors[0].session_id), "the fresh expedition uses new session ids")
	_check(int(TrailExpedition.getExpeditionSeed()) == secondSeed, "the departure seed is deterministic for the departure cycle")
	for descriptor in newDescriptors:
		var session = TrailExpedition.getSession(str(descriptor.location_id))
		_check(session != null and session.harvestedInteractableIds.is_empty(), "no cleared/depleted state carries over")
		_check(!TrailExpedition.isLocationCleared(str(descriptor.location_id)), "the fresh Location is not cleared")

	print("\n--- Entering, harvesting and returning ---")
	var descriptor: Dictionary = newDescriptors[0]
	var locationId := str(descriptor.location_id)
	var overworld = sceneManager.get_current_scene()
	var player = overworld.get_node_or_null("Actors/PlayerOverworldActor")
	_check(player != null, "the Overworld player exists")
	# The party stands on this area's anchor tile when it enters.
	var walkCoordinates = load("res://Overworld/OverworldCoordinates.gd").makeHeadless()
	player.position = walkCoordinates.chunkTileToWorld(descriptor.anchor_chunk, descriptor.anchor_tile)
	walkCoordinates.dispose()
	await get_tree().physics_frame
	overworld._enterExpeditionLocation(player, descriptor)
	_check(await _awaitSceneKey("wfc_location"), "the generated herb Location loads")
	var map = sceneManager.get_current_scene()
	_check(map != null and await _awaitReady(map), "the herb Location becomes resume-ready")
	_check(map.session != null and str(map.session.instanceId) == str(descriptor.session_id), "the map is bound to the expedition session")
	_check(TrailExpedition.isLocationVisited(locationId), "entering the generated Location marks it visited")
	await _waitForChunk(map, str(descriptor.session_id))
	var source = _firstHerbSource(map)
	_check(source != null, "a persistent herb source is displayed")
	var harvestedSourceId := ""
	if source != null:
		var sourceId := str(source.sourceId)
		harvestedSourceId = sourceId
		_check(map.requestHerbHarvest(source), "the map opens Clean Cut for the source")
		await get_tree().process_frame
		var overlay = map.get_node_or_null("Minigame").get_child(0) if map.get_node_or_null("Minigame").get_child_count() > 0 else null
		_check(overlay != null, "the Clean Cut overlay is hosted by the Location")
		if overlay != null:
			await _drivePerfectCut(overlay)
			await _nextFrames(3)
			_check(TrailExpedition.getPendingLootTotal(QUEST_ID) >= 4, "the harvest queues quest loot for the Trail Return")
			_check(map.session.isHarvested(sourceId), "the source is depleted by the owner")
			_check(_worldHerbSource(map, sourceId) == null, "the depleted plant is removed from the world")
			var lootBefore: int = TrailExpedition.getPendingLootTotal(QUEST_ID)
			var duplicateHarvest: Dictionary = TrailExpedition.commitHerbHarvest(locationId, sourceId, QUEST_ID, 4)
			_check(!bool(duplicateHarvest.get("success", true)), "a duplicate harvest is refused")
			_check(TrailExpedition.getPendingLootTotal(QUEST_ID) == lootBefore, "the duplicate pays nothing")
		# Depletion survives leaving and revisiting the chunk.
		_check(map.requestChunkCrossing("right"), "a crossing away from the chunk is accepted")
		await _awaitChunk(map, Vector2i(1, 0))
		_check(map.requestChunkCrossing("left"), "the party returns to the entry chunk")
		await _awaitChunk(map, Vector2i.ZERO)
		_check(_worldHerbSource(map, sourceId) == null, "the depleted source does not respawn on revisit")

	print("\n--- Save and Continue inside the expedition Location ---")
	var recordedChunk: Vector2i = map.currentChunk
	var recordedPosition: Vector2 = map.getPlayer().position
	_check(Locations.captureResumeCheckpoint("wfc_location", recordedPosition), "a safe boundary captures the expedition resume")
	var saved: Dictionary = SaveGame.save()
	if !bool(saved.get("success", false)):
		printerr("  save rejected: %s / %s" % [str(saved.get("reason", "")), SaveGame.getLastError()])
	_check(bool(saved.get("success", false)), "the expedition-owned session saves")
	_check(sceneManager.continueGame(), "Continue accepts the expedition resume")
	var continued = await _awaitCurrentScene()
	var continuedReady: bool = continued != null and await _awaitReady(continued)
	if !_check(continuedReady, "the continued herb Location becomes ready"):
		return
	_check(continued.currentChunk == recordedChunk, "Continue restores the recorded herb chunk")
	_check(continued.session != null and str(continued.session.instanceId) == str(descriptor.session_id), "Continue restores the expedition session")
	_check(continued.session.isHarvested(harvestedSourceId), "depletion survives Continue")
	map = continued

	print("\n--- Exact Overworld return ---")
	var anchorChunk: Vector2i = descriptor.anchor_chunk
	var anchorTile: Vector2i = descriptor.anchor_tile
	_check(await _leaveThroughExit(map), "the explicit exit returns to the Overworld")
	_check(sceneManager.currentSceneKey == "overworld", "the Overworld is active again")
	# The Overworld restores the entrance through the shared cell<->tile mapping,
	# so the returned anchor is the same tile the party entered from.
	var coordinates = load("res://Overworld/OverworldCoordinates.gd").makeHeadless()
	var mapped: Dictionary = coordinates.cellToChunkTile(coordinates.worldToCell(coordinates.chunkTileToWorld(anchorChunk, anchorTile)))
	coordinates.dispose()
	var expectedChunk: Vector2i = mapped.get("chunk", anchorChunk)
	var expectedTile: Vector2i = mapped.get("tile", anchorTile)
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
	# The party stands at the Lazysprings entrance when it departs, so the
	# Overworld re-entry anchor is the Town tile and the herb anchors are streamed.
	Overworld.setSpawn(Vector2i(8, 17), Vector2i(22, 38))
	departure.activate()
	var deadline := Time.get_ticks_msec() + 20000
	while sceneManager.currentSceneKey != "overworld" and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	while sceneManager.transitioning and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return sceneManager.currentSceneKey == "overworld"


func _expeditionAreaCount() -> int:
	var overworld = sceneManager.get_current_scene()
	if overworld == null or sceneManager.currentSceneKey != "overworld":
		return 0
	var locations = overworld.get_node_or_null("Locations")
	if locations == null:
		return 0
	var count := 0
	for child in locations.get_children():
		if child.is_in_group("expedition_locations"):
			count += 1
	return count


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
	return is_instance_valid(map) and map.isResumeReady()


func _waitForChunk(map, sessionId: String) -> void:
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		if map.session != null and str(map.session.instanceId) == sessionId and map.generatedChunks.size() >= map.session.layoutChunks.size():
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


## Four perfect cuts through the real overlay so the owner commits the result.
func _drivePerfectCut(overlay) -> void:
	for index in 4:
		overlay._marker = float(overlay._bands[overlay._cutIndex])
		overlay._resolveCut()
		if index < 3:
			overlay._startCut()
	await get_tree().process_frame


func _awaitChunk(map, chunk: Vector2i) -> bool:
	var deadline := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline:
		if map.currentChunk == chunk and map.getTransitionState() == 0:
			return true
		await get_tree().physics_frame
	return false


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
	Locations.resetForNewGame()
	TrailExpedition.resetForNewGame()
	QuestFund.resetForNewGame()
	GeneratedLocations.releaseAllStaticSessions()
	Quests.loadCatalog(load(CATALOG_PATH))


func _cleanup() -> void:
	SaveGame.deleteSave()
	_resetSession()
	SaveGame.deleteSave()
	if departure != null and is_instance_valid(departure):
		departure.queue_free()
	if sceneManager != null and is_instance_valid(sceneManager):
		sceneManager.queue_free()
	await get_tree().process_frame


func _check(condition: bool, message: String) -> bool:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
	return condition

