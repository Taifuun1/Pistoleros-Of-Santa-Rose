extends Node

## Scene-run validation for dynamic visual parties (Docs/System Design/Overworld
## Spawns.md): seeded pure planning, weighted selection, eligibility/caps,
## group composition, placement validation, lifetimes, content validation and
## live Overworld ownership/cleanup/rollback. Run as TestOverworldSpawns.tscn.

const DirectorScript = preload("res://Overworld/OverworldSpawnDirector.gd")
const SpawnDataScript = preload("res://Data/Overworld/SpawnData.gd")
const ZoneCatalogScript = preload("res://Overworld/OverworldZoneCatalog.gd")
const SceneManagerScene := preload("res://Nodes/Scene Manager/SceneManager.tscn")

const RABBIT_CHUNK := Vector2i(8, 16)

var failures := 0
var sceneManager: Node
var _placementCoordinates = null


func _ready() -> void:
	_runPlannerTests()
	await _runSceneTests()
	await _cleanup()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _runPlannerTests() -> void:
	print("--- Production spawn data ---")
	var production = DirectorScript.new(SpawnDataScript.new().data, ZoneCatalogScript.new(), 7)
	_check(production.errors.is_empty(), "production spawn data validates: %s" % [production.errors])
	_check(production.tickSeconds() == 10.0 and production.positionAttempts() == 12, "top-level cadence and attempt budget load")
	_check(production._validPartiesByZone.has("kipley_wilds"), "Kipley Wilds authors the legacy rabbit area")

	print("\n--- Seeded repeatability and deterministic ordering ---")
	var context = _placementContext(RABBIT_CHUNK)
	var firstDirector = DirectorScript.new(_fixtureData({"spawn_chance": 1.0}), ZoneCatalogScript.new(), 1234)
	var secondDirector = DirectorScript.new(_fixtureData({"spawn_chance": 1.0}), ZoneCatalogScript.new(), 1234)
	var firstPlan = firstDirector.planTick([RABBIT_CHUNK], [], 10.0, context)
	var secondPlan = secondDirector.planTick([RABBIT_CHUNK], [], 10.0, context)
	_check(firstPlan == secondPlan and firstPlan.size() == 1, "same seed and context produce an identical plan")
	firstDirector.seedRng(1234)
	secondDirector.seedRng(1234)
	var reversedPlan = firstDirector.planTick([RABBIT_CHUNK, RABBIT_CHUNK], [], 10.0, context)
	var repeatedPlan = secondDirector.planTick([RABBIT_CHUNK], [], 10.0, context)
	_check(reversedPlan == repeatedPlan, "duplicate loaded chunk entries are deduplicated deterministically")

	print("\n--- Weighted selection and chance semantics ---")
	var weightedDirector = DirectorScript.new(_fixtureData({
		"spawn_chance": 1.0,
		"parties": [
			_party("common", 3.0, 1),
			_party("rare", 1.0, 1),
		],
	}), ZoneCatalogScript.new(), 99)
	var counts := { "common": 0, "rare": 0 }
	for index in 400:
		var plans = weightedDirector.planTick([RABBIT_CHUNK], [], float(index), context)
		if plans.size() == 1:
			counts[plans[0].definitionId] = int(counts.get(plans[0].definitionId, 0)) + 1
	_check(counts.common > counts.rare, "higher weight is selected more often (%s)" % str(counts))
	_check(counts.common < 380 and counts.rare > 20, "weighted distribution is reasonably close to 3:1 (%s)" % str(counts))

	var zeroChance = DirectorScript.new(_fixtureData({"spawn_chance": 0.0}), ZoneCatalogScript.new(), 1)
	var zeroChanceState: int = zeroChance.rng.state
	_check(zeroChance.planTick([RABBIT_CHUNK], [], 0.0, context).is_empty(), "spawn_chance 0 never spawns")
	_check(zeroChance.rng.state == zeroChanceState, "spawn_chance 0 skips the roll entirely")
	var fullChance = DirectorScript.new(_fixtureData({"spawn_chance": 1.0}), ZoneCatalogScript.new(), 1)
	_check(fullChance.planTick([RABBIT_CHUNK], [], 0.0, context).size() == 1, "spawn_chance 1 attempts one party per Zone per tick")

	var zeroWeightData = _fixtureData({"spawn_chance": 1.0, "parties": [_party("zero", 0.0, 1)]})
	var zeroWeight = DirectorScript.new(zeroWeightData, ZoneCatalogScript.new(), 2)
	_check(zeroWeight.planTick([RABBIT_CHUNK], [], 0.0, context).is_empty(), "zero-weight party never spawns")


	print("\n--- Eligibility, caps and normalized weights ---")
	var cappedData = _fixtureData({"spawn_chance": 1.0, "max_parties": 2, "max_actors": 4})
	var capped = DirectorScript.new(cappedData, ZoneCatalogScript.new(), 3)
	var aliveRecords = [
		{ "definitionId": "rabbit_single", "zone": "kipley_wilds", "actorCount": 1 },
		{ "definitionId": "rabbit_pair", "zone": "kipley_wilds", "actorCount": 2 },
	]
	_check(capped.planTick([RABBIT_CHUNK], aliveRecords, 0.0, context).is_empty(), "max_parties blocks a full Zone")
	var actorCapRecords = [
		{ "definitionId": "other", "zone": "kipley_wilds", "actorCount": 4 },
	]
	_check(capped.planTick([RABBIT_CHUNK], actorCapRecords, 0.0, context).is_empty(), "max_actors blocks a full Zone")

	var maxAliveData = _fixtureData({"spawn_chance": 1.0})
	maxAliveData.zones.kipley_wilds.parties[0].max_alive = 1
	maxAliveData.zones.kipley_wilds.parties[1].weight = 0.0
	var maxAlive = DirectorScript.new(maxAliveData, ZoneCatalogScript.new(), 4)
	_check(maxAlive.planTick([RABBIT_CHUNK], [{ "definitionId": "rabbit_single", "zone": "kipley_wilds", "actorCount": 1 }], 0.0, context).is_empty(), "max_alive blocks a definition")

	var blockedData = _fixtureData({
		"spawn_chance": 1.0,
		"parties": [
			_party("blocked", 100.0, 1, 1),
			_party("fallback", 1.0, 1),
		],
	})
	var blocked = DirectorScript.new(blockedData, ZoneCatalogScript.new(), 5)
	var blockedRecords = [{ "definitionId": "blocked", "zone": "kipley_wilds", "actorCount": 1 }]
	_check(blocked.planTick([RABBIT_CHUNK], blockedRecords, 0.0, context)[0].definitionId == "fallback", "blocked high-weight entries are removed before weights normalize")

	print("\n--- Group composition, offsets and population scope ---")
	var groupData = _fixtureData({
		"spawn_chance": 1.0,
		"parties": [{
			"id": "group", "weight": 1.0, "members": [
				{ "type": "Animals", "name": "Fluffy Rabbit", "count": 2 },
			],
		}],
	})
	var group = DirectorScript.new(groupData, ZoneCatalogScript.new(), 6)
	var groupPlan = group.planTick([RABBIT_CHUNK], [], 5.0, context)
	_check(groupPlan.size() == 1 and groupPlan[0].members.size() == 2, "member counts expand into a complete group")
	_check(groupPlan[0].members[0].offset != groupPlan[0].members[1].offset, "formation offsets keep group members distinct")
	var offsets = group.formationOffsets(4)
	_check(offsets == [Vector2(-8, 0), Vector2(8, 0), Vector2(-24, 0), Vector2(24, 0)], "formation offsets follow the documented cross layout")
	_check(group.planTick([RABBIT_CHUNK], [], 5.0, _placementContext(RABBIT_CHUNK, true)).is_empty(), "reserved Location tiles reject placement")
	_check(group.planTick([RABBIT_CHUNK], [], 5.0, _placementContext(RABBIT_CHUNK, false, true)).is_empty(), "on-screen candidates are rejected")
	_check(group.planTick([RABBIT_CHUNK], [], 5.0, _placementContext(RABBIT_CHUNK, false, false, true)).is_empty(), "player-near candidates are rejected")
	_check(group.planTick([RABBIT_CHUNK], [], 5.0, _placementContext(RABBIT_CHUNK, false, false, false, false)).is_empty(), "chunks without present terrain are skipped")

	print("\n--- Lifetimes ---")
	var lifetimeData = _fixtureData({"spawn_chance": 1.0})
	lifetimeData.zones.kipley_wilds.parties = [{
		"id": "short", "weight": 1.0, "lifetime_seconds": [12.0, 12.0],
		"members": [{ "type": "Animals", "name": "Fluffy Rabbit", "count": 1 }],
	}]
	var lifetime = DirectorScript.new(lifetimeData, ZoneCatalogScript.new(), 8)
	var lifetimePlan = lifetime.planTick([RABBIT_CHUNK], [], 30.0, context)
	_check(lifetimePlan.size() == 1 and is_equal_approx(float(lifetimePlan[0].expiresAt), 42.0), "equal lifetime bounds roll exactly")

	print("\n--- Content validation ---")
	_check(_validationErrors({"duplicate": true}).size() > 0, "duplicate party ids are diagnosed")
	var badWeight = _fixtureData()
	badWeight.zones.kipley_wilds.parties[0].weight = -1.0
	_check(DirectorScript.new(badWeight, ZoneCatalogScript.new(), 1).errors.size() > 0, "negative weight is diagnosed")
	var badCount = _fixtureData()
	badCount.zones.kipley_wilds.parties[0].members[0].count = 0
	_check(DirectorScript.new(badCount, ZoneCatalogScript.new(), 1).errors.size() > 0, "zero member count is diagnosed")
	var badLifetime = _fixtureData()
	badLifetime.zones.kipley_wilds.parties[0].lifetime_seconds = [10.0, 5.0]
	_check(DirectorScript.new(badLifetime, ZoneCatalogScript.new(), 1).errors.size() > 0, "reversed lifetime is diagnosed")
	var badActor = _fixtureData()
	badActor.zones.kipley_wilds.parties[0].members[0].name = "Missing Animal"
	_check(DirectorScript.new(badActor, ZoneCatalogScript.new(), 1).errors.size() > 0, "unknown animation asset is diagnosed")
	var oversized = _fixtureData({"max_actors": 1})
	oversized.zones.kipley_wilds.parties[0].members[0].count = 2
	_check(DirectorScript.new(oversized, ZoneCatalogScript.new(), 1).errors.size() > 0, "party larger than max_actors is diagnosed")



func _runSceneTests() -> void:
	print("\n--- Live Overworld ownership, visual-only actors and rollback ---")
	sceneManager = SceneManagerScene.instantiate()
	sceneManager.initialScene = ""
	sceneManager.autosaveEnabled = false
	get_tree().root.add_child.call_deferred(sceneManager)
	await get_tree().process_frame
	await get_tree().process_frame
	sceneManager.change_scene("overworld")
	var deadline := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		if sceneManager.currentSceneKey == "overworld" and !sceneManager.transitioning:
			break
	var overworld = sceneManager.get_current_scene()
	_check(overworld != null and overworld.has_method("_applyVisualPartyPlan"), "the production Overworld owns the visual-party adapter")
	if overworld == null:
		return
	_check(overworld.get_node_or_null("Spawnpoints") == null, "the legacy Spawnpoints root is removed")
	_check(overworld.get_node_or_null("Actors/VisualSpawns") != null, "VisualSpawns is the party parent")
	var timer = overworld.get_node_or_null("Timers/VisualSpawnTimer")
	_check(timer != null and timer.wait_time == overworld._visualSpawnDirector.tickSeconds(), "the persistent visual spawn timer uses the data cadence")

	var spawnRoot: Node2D = overworld.get_node("Actors/VisualSpawns")
	for partyId in overworld._visualPartiesById.keys().duplicate():
		overworld._despawnVisualParty(partyId)
	var beforeChildren: int = spawnRoot.get_child_count()
	var beforeRecords: int = overworld._visualPartiesById.size()
	var beforeActorIds: int = Overworld.overworldActorIdCount
	var brokenPlan := {
		"partyId": 9901, "definitionId": "broken", "zone": "kipley_wilds", "chunk": overworld.currentChunk,
		"anchor": Vector2.ZERO, "expiresAt": INF,
		"members": [{ "type": "Animals", "name": "Missing Actor", "offset": Vector2.ZERO }],
	}
	_check(!overworld._applyVisualPartyPlan(brokenPlan), "an invalid member rejects the plan")
	_check(spawnRoot.get_child_count() == beforeChildren and overworld._visualPartiesById.size() == beforeRecords, "rollback leaves no partial party or population record")
	_check(Overworld.overworldActorIdCount == beforeActorIds, "rollback does not consume actor ids")

	var validPlan := {
		"partyId": 9902, "definitionId": "rabbit_pair", "zone": "kipley_wilds", "chunk": overworld.currentChunk,
		"anchor": Vector2.ZERO, "expiresAt": INF,
		"members": [
			{ "type": "Animals", "name": "Fluffy Rabbit", "offset": Vector2(-8, 0) },
			{ "type": "Animals", "name": "Fluffy Rabbit", "offset": Vector2(8, 0) },
		],
	}
	_check(overworld._applyVisualPartyPlan(validPlan), "a valid party attaches as one root")
	var partyRoot = overworld._visualPartiesById.get(9902, {}).get("node", null)
	_check(partyRoot is Node2D and partyRoot.get_parent() == spawnRoot and partyRoot.get_child_count() == 2, "members live under one VisualParty root")
	if partyRoot is Node2D:
		for actor in partyRoot.get_children():
			_check(actor is Node2D and !(actor is CollisionObject2D), "spawned members are non-colliding Node2D visuals")
			_check(!actor.has_method("process_event_result"), "visual actors expose no event-result hook")
	overworld._visualPartiesById[9902]["chunk"] = Vector2i(99, 99)
	overworld._despawnVisualPartiesOutsideLoaded()
	_check(!overworld._visualPartiesById.has(9902) and spawnRoot.get_child_count() == beforeChildren, "chunk unload despawns the whole party")
	await get_tree().process_frame
	_check(spawnRoot.get_child_count() == beforeChildren, "detached party nodes finish freeing cleanly")


func _placementContext(chunk: Vector2i, reserved := false, onScreen := false, nearPlayer := false, presentTerrain := true) -> Dictionary:
	if _placementCoordinates == null:
		_placementCoordinates = OverworldCoordinates.makeHeadless()
	var coordinates = _placementCoordinates
	var tiles := {}
	var chunkSize := Vector2i(64, 32)
	if presentTerrain and nearPlayer:
		chunkSize = Vector2i(1, 1)
		tiles[Vector2i.ZERO] = true
	elif presentTerrain:
		for x in chunkSize.x:
			for y in chunkSize.y:
				tiles[Vector2i(x, y)] = true
	var chunkTiles := {}
	var reservedTiles := {}
	if presentTerrain:
		chunkTiles[chunk] = tiles
		reservedTiles[chunk] = {}
		if reserved:
			for tile in tiles:
				reservedTiles[chunk][tile] = true
	var anchorTile := Vector2i(30, 16) if chunkSize.x > 1 else Vector2i.ZERO
	var anchor: Vector2 = coordinates.chunkTileToWorld(chunk, anchorTile)
	var visibleRect := Rect2(99999, 99999, 160, 90)
	if onScreen:
		visibleRect = Rect2(Vector2(-1000000, -1000000), Vector2(2000000, 2000000))
	return {
		"chunk_size": chunkSize,
		"chunk_tiles": chunkTiles,
		"reserved_tiles": reservedTiles,
		"visible_rect": visibleRect,
		"player_position": anchor if nearPlayer else Vector2(99999, 99999),
		"coordinates": coordinates,
	}



func _fixtureData(overrides := {}) -> Dictionary:
	var zone := {
		"spawn_chance": 1.0,
		"max_parties": 4,
		"max_actors": 12,
		"parties": [
			_party("rabbit_single", 1.0, 1),
			_party("rabbit_pair", 1.0, 2),
		],
	}
	for key in overrides:
		if key == "parties":
			zone[key] = overrides[key]
		elif key == "spawn_chance" or key == "max_parties" or key == "max_actors":
			zone[key] = overrides[key]
	return {
		"tick_seconds": 10.0,
		"position_attempts": 12,
		"offscreen_margin_pixels": 32.0,
		"minimum_player_distance": 96.0,
		"zones": { "kipley_wilds": zone },
	}


func _party(partyId: String, weight: float, count: int, maxAlive := 0) -> Dictionary:
	var party = {
		"id": partyId, "weight": weight, "lifetime_seconds": [30.0, 60.0],
		"members": [{ "type": "Animals", "name": "Fluffy Rabbit", "count": count }],
	}
	if maxAlive > 0:
		party["max_alive"] = maxAlive
	return party


func _validationErrors(options: Dictionary) -> Array:
	var data = _fixtureData()
	if bool(options.get("duplicate", false)):
		data.zones.kipley_wilds.parties[1].id = "rabbit_single"
	return DirectorScript.new(data, ZoneCatalogScript.new(), 1).errors


func _cleanup() -> void:
	if is_instance_valid(sceneManager) and sceneManager.currentSceneKey == "overworld":
		sceneManager.change_scene("main_menu")
		var deadline := Time.get_ticks_msec() + 5000
		while Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
			if sceneManager.currentSceneKey == "main_menu":
				break
	Locations.resetForNewGame()
	Overworld.resetForNewGame()
	Party.resetForNewGame()
	if is_instance_valid(sceneManager):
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
	if _placementCoordinates != null:
		_placementCoordinates.dispose()
		_placementCoordinates = null
	await get_tree().process_frame
	await get_tree().create_timer(0.1).timeout


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
