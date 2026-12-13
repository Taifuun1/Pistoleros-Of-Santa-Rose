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

	print("\n--- Authored Overworld anchors ---")
	_checkAuthoredAnchors()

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
	_check(_expeditionMarkersVisible(), "every dynamic area shows its entrance marker")
	var overworldScene = sceneManager.get_current_scene()
	if overworldScene != null and overworldScene.has_method("removeFarawayObjects"):
		overworldScene.removeFarawayObjects()
		await _nextFrames(2)
	_check(_expeditionAreaCount() == 3, "chunk cleanup never frees expedition areas")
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
	if !_check(sceneManager.currentSceneKey == "wfc_location" and map != null and map.has_method("getPlayer") and await _awaitReady(map), "the herb Location becomes resume-ready"):
		return
	var spawnCell: Vector2i = map._map().local_to_map(map.getPlayer().position)
	print("spawn=", map.getPlayer().position, " cell=", spawnCell, " inside=", map._isInsidePlayableArea(map.getPlayer().position), " walkable=", map._isWalkableTile(spawnCell), " entryChunk=", map.entryChunk, " current=", map.currentChunk, " border=", map.entryBorder)
	_check(map._isInsidePlayableArea(map.getPlayer().position), "the player spawns inside the playable grid")
	_check(map._isWalkableTile(spawnCell), "the player spawns on a walkable tile")
	_check(_borderSensorsOutside(map), "border sensors sit outside the playable grid")
	_check(_generatedNodeAlignment(map), "generated trees, herbs and the exit align with their tiles")
	_check(_treePhysicsAlignment(map), "tree bodies collide at the trunk base, not the old tile-origin point")
	_check(await _treeGapClearance(map), "the player fits through a tight one-tile tree gap")
	_check(_arrivalClearanceRule(map), "arrival rejects one-tile pockets and accepts corridors")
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


## Every active dynamic area must carry the visible entrance marker.
func _expeditionMarkersVisible() -> bool:
	var overworld = sceneManager.get_current_scene()
	if overworld == null or sceneManager.currentSceneKey != "overworld":
		return false
	var locations = overworld.get_node_or_null("Locations")
	if locations == null:
		return false
	for child in locations.get_children():
		if !child.is_in_group("expedition_locations"):
			continue
		var marker = child.get_node_or_null("Marker")
		if marker == null or marker.get("icon") == null:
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
	for anchorValue in HerbTrailPlan.ANCHORS:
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
	for connection in connections:
		area.body_entered.connect(connection.callable)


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
		var collision = tree.get_node_or_null("CollisionShape2D")
		if collision == null or !(collision.shape is ConvexPolygonShape2D):
			print("ALIGN MISMATCH tree=", tree.name, " has no convex tile footprint")
			return false
		var halfTile := Vector2(tileMap.tile_set.tile_size) * 0.5
		var expectedPoints := PackedVector2Array([
			Vector2.ZERO,
			Vector2(-halfTile.x, halfTile.y),
			Vector2(0, tileMap.tile_set.tile_size.y),
			Vector2(halfTile.x, halfTile.y),
		])
		var entry: Dictionary = vegetationByTile[treeCell]
		if collision.position != Vector2.ZERO or collision.shape.points != expectedPoints:
			print("ALIGN MISMATCH tree=", tree.name, " collision_pos=", collision.position, " points=", collision.shape.points, " expected=", expectedPoints)
			return false
		if collision.disabled == bool(entry.get("blocking", true)):
			print("ALIGN MISMATCH tree=", tree.name, " blocking=", entry.get("blocking", true), " disabled=", collision.disabled)
			return false
		var sprite = tree.get_node_or_null("Sprite2D")
		if sprite == null or sprite.offset != Vector2(0, -36):
			print("ALIGN MISMATCH tree=", tree.name, " sprite_offset=", sprite.offset if sprite != null else "missing")
			return false
		checked += 1
	return checked > 0


func _treePhysicsAlignment(map) -> bool:
	var space = map.get_world_2d().direct_space_state
	var tileMap = map._map()
	for tree in map.get_node("Entities/OutdoorObjects").get_children():
		var collision = tree.get_node_or_null("CollisionShape2D")
		if collision == null or collision.disabled:
			continue
		var groundCenter: Vector2 = tree.global_position + Vector2(0, tileMap.tile_set.tile_size.y * 0.5)
		var baseHit := _pointQueryHits(space, groundCenter, tree)
		var oldOriginHit := _pointQueryHits(space, tree.global_position + Vector2(0, -2), tree)
		if !baseHit or oldOriginHit:
			print("PHYSICS ALIGN MISMATCH tree=", tree.name, " base_hit=", baseHit, " old_origin_hit=", oldOriginHit, " center=", groundCenter)
			return false
		return true
	return false


func _treeGapClearance(map) -> bool:
	var tileMap = map._map()
	var tree = load("res://Location/Outdoor Object/OutdoorObject.tscn").instantiate()
	tree.collisionOffset = Vector2.ZERO
	tree.get_node("CollisionShape2D").shape = map._tileCollisionShape()
	tree.collision_layer = 2
	tree.collision_mask = 7
	map.add_child(tree)
	var treeCell := Vector2i(100, 100)
	tree.position = tileMap.map_to_local(treeCell)
	await get_tree().physics_frame
	var groundOffset := Vector2(0, tileMap.tile_set.tile_size.y * 0.5)
	var midpoint: Vector2 = (tileMap.map_to_local(treeCell + Vector2i(0, 1)) + tileMap.map_to_local(treeCell + Vector2i(0, 2))) * 0.5 + groundOffset
	var playerShape := CircleShape2D.new()
	playerShape.radius = 5.0
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = playerShape
	query.transform = Transform2D(0, midpoint)
	query.collision_mask = 2
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var space = map.get_world_2d().direct_space_state
	var gapBlocked := false
	for hit in space.intersect_shape(query):
		if hit.get("collider") == tree:
			gapBlocked = true
	query.transform = Transform2D(0, tree.global_position + groundOffset)
	var trunkHit := false
	for hit in space.intersect_shape(query):
		if hit.get("collider") == tree:
			trunkHit = true
	if gapBlocked or !trunkHit:
		print("GAP CLEARANCE MISMATCH blocked=", gapBlocked, " trunk_hit=", trunkHit, " midpoint=", midpoint, " tree=", tree.position, " points=", tree.get_node("CollisionShape2D").shape.points)
	tree.queue_free()
	await get_tree().physics_frame
	return !gapBlocked and trunkHit


func _pointQueryHits(space: PhysicsDirectSpaceState2D, point: Vector2, collider: Object) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = point
	query.collision_mask = 2
	query.collide_with_areas = false
	query.collide_with_bodies = true
	for hit in space.intersect_point(query):
		if hit.get("collider") == collider:
			return true
	return false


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

