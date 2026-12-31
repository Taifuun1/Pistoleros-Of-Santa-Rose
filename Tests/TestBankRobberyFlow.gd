extends Node

## Drives the complete production Bank Robbery path
## (Docs/System Design/Iterative/Bank Robbery Implementation Plan.md, B5):
## Lazysprings arrival -> saloon plan -> Trail departure -> Texas Freedom ranch
## fight -> three herb Locations -> Trail Return (fund objective) -> Lazysprings
## join -> Snakeflats travel -> bank robbery -> Sheriff escape -> saloon return.
## Production triggers, doors, cutscenes, Shootouts and Clean Cut are used; only
## the prologue prerequisite is pre-completed by its own suite.

const SceneManagerScene = preload("res://Nodes/Scene Manager/SceneManager.tscn")
const TestStorage = preload("res://Tests/Support/TestStorage.gd")
const CATALOG_PATH := "res://Data/Quests/QuestCatalog.tres"
const QUEST_ID := "bank_robbery"
const PROLOGUE_ID := "pistoleros_regroup"
const LAZYSPRINGS_CHUNK := Vector2i(8, 17)
const LAZYSPRINGS_TILE := Vector2i(22, 38)
const FUND_TARGET := 200
const Reachability = preload("res://Location/Location Generation/Chunk Generation/ChunkReachability.gd")

var failures := 0
var sceneManager: Node
var storage = null


func _ready() -> void:
	storage = TestStorage.new("TestBankRobberyFlow")
	storage.configure(SaveGame)
	_check(storage.isIsolated(SaveGame), "bank robbery flow uses the isolated test storage root")
	SaveGame.deleteSave()
	sceneManager = SceneManagerScene.instantiate()
	sceneManager.initialScene = ""
	sceneManager.autosaveEnabled = false
	get_tree().root.add_child.call_deferred(sceneManager)
	await get_tree().process_frame
	await get_tree().process_frame
	await _run()
	await _cleanup()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _run() -> void:
	_fixture()
	print("--- Arrival starts the Bank Robbery ---")
	_check(await _arrival(), "the Lazysprings arrival trigger starts the quest")
	_check(Quests.isQuestKnown(QUEST_ID) and !Quests.isQuestCompleted(QUEST_ID), "Bank Robbery is active")
	_check(Quests.isObjectiveCompleted(QUEST_ID, "arrive_in_lazysprings"), "arriving completes its objective")

	print("\n--- Saloon plan opens the fork ---")
	_check(await _saloonPlan(), "the saloon building door and plan cutscene complete")
	_check(Quests.isObjectiveCompleted(QUEST_ID, "plan_the_continental_robbery"), "the plan objective is complete")
	var available: Array = Quests.getAvailableObjectiveIds(QUEST_ID)
	_check(available.has("raise_robbery_funds") and available.has("get_horses_from_texas_freedom"), "both fork branches are available, got %s" % [available])

	print("\n--- Trail departure seeds the herb expedition ---")
	_check(await _departOnTrail(), "the Lazysprings Trail departure reaches the Overworld")
	_check(Locations.isOnTrail(), "the Trail is active")
	_check(TrailExpedition.hasExpedition(), "the herb expedition is seeded")
	var descriptors: Array = TrailExpedition.getLocationDescriptors()
	_check(descriptors.size() == 3, "three herb Locations are saved")

	print("\n--- Texas Freedom ranch branch ---")
	_check(await _ranchBranch(), "the ranch confrontation, standoff and escape complete")
	_check(Quests.isObjectiveCompleted(QUEST_ID, "get_horses_from_texas_freedom"), "the horses objective is complete")
	_check(sceneManager.currentSceneKey == "overworld", "the escape returns to the Overworld")

	print("\n--- Herb Locations raise the fund ---")
	_check(await _harvestAllHerbLocations(descriptors), "all three herb Locations are harvested")
	_check(TrailExpedition.getPendingLootTotal(QUEST_ID) >= FUND_TARGET, "the harvest covers the %d-unit fund, got %d" % [FUND_TARGET, TrailExpedition.getPendingLootTotal(QUEST_ID)])
	_check(await _trailReturn(), "the confirmed Trail Return returns to Lazysprings")
	_check(QuestFund.getFund(QUEST_ID) >= FUND_TARGET, "the fund reaches its target")
	_check(Quests.isObjectiveCompleted(QUEST_ID, "raise_robbery_funds"), "the Trail Return completes the fund objective")
	_check(!Locations.isOnTrail(), "entering the return Town ends the Trail")

	print("\n--- Lazysprings join ---")
	_check(bool(Cutscene.playedCutscenes.get("Brewery After Money", false)), "the Trail Return join beat played")
	_check(Quests.isObjectiveCompleted(QUEST_ID, "prepare_for_snakeflats"), "the join objective is complete")

	print("\n--- Snakeflats travel and robbery ---")
	_check(await _departForSnakeflats(), "the second Trail reaches Snakeflats")
	_check(Quests.isObjectiveCompleted(QUEST_ID, "travel_to_snakeflats"), "the travel objective is complete")
	var moneyBefore: int = int(Party.money)
	_check(await _robTheBank(), "the bank robbery cutscene completes and hands back to town")
	_check(Quests.isObjectiveCompleted(QUEST_ID, "rob_the_snakeflats_bank"), "the robbery objective is complete")
	_check(int(Party.money) == moneyBefore + 500, "the bank pays exactly 500 once, got %d" % (int(Party.money) - moneyBefore))

	print("\n--- Sheriff escape ---")
	_check(await _escapeSnakeflats(), "the Sheriff ambush victory and escape chain complete")
	_check(Quests.isObjectiveCompleted(QUEST_ID, "escape_snakeflats"), "the escape objective is complete")
	_check(sceneManager.currentSceneKey == "overworld", "the escape returns to the Overworld")

	print("\n--- Return to the Lazysprings saloon ---")
	_check(await _returnToSaloon(), "the final saloon beat completes the quest")
	_check(Quests.isObjectiveCompleted(QUEST_ID, "return_to_lazysprings"), "the return objective is complete")
	_check(Quests.isQuestCompleted(QUEST_ID), "Bank Robbery is completed exactly once")
	_check(int(Party.money) == moneyBefore + 500, "no later beat pays extra money")
	_check(!TrailExpedition.hasExpedition(), "no expedition is left behind")


func _fixture() -> void:
	Party.resetForNewGame()
	Quests.resetForNewGame()
	Locations.resetForNewGame()
	TrailExpedition.resetForNewGame()
	QuestFund.resetForNewGame()
	Cutscene.resetForNewGame()
	GeneratedLocations.releaseAllStaticSessions()
	Quests.loadCatalog(load(CATALOG_PATH))
	Quests.startQuest(PROLOGUE_ID)
	for objectiveId in ["find_gwyneth", "find_aiyana", "find_manuel", "find_morrison", "regroup_pistoleros_of_santa_rose"]:
		Quests.completeObjective(PROLOGUE_ID, objectiveId)
	Overworld.setSpawn(LAZYSPRINGS_CHUNK, LAZYSPRINGS_TILE)
	HelperFunctions.changeScene("overworld")


func _arrival() -> bool:
	if !await _awaitSceneKey("overworld"):
		return false
	var trigger = _overworldTrigger("Bank Robbery Arrival")
	_check(trigger != null and trigger.canFire(), "the authored Overworld approach trigger is ready")
	var overworld = sceneManager.get_current_scene()
	var area = overworld.get_node_or_null("Locations/Lazysprings") if overworld != null else null
	if !_check(area != null, "the Lazysprings town area is streamed on the Overworld"):
		return false
	# Entering the Town from any approach plays its authored arrival beat.
	_enterArea(area)
	if !await _awaitSceneKey("cutscene"):
		return false
	if !await _finishCutscene():
		return false
	return await _awaitLocation("Lazysprings")


func _saloonPlan() -> bool:
	var door = _findNode("SaloonDoor")
	if !_check(door != null, "the saloon building door exists"):
		return false
	if !_check(_entry_beat_names(door).has("Talk at Saloon"), "the saloon door authors the plan entry beat"):
		return false
	door.playerNearby = true
	door.activate()
	if !_check(await _awaitNextSceneKey() == "cutscene", "the plan beat plays before the saloon loads"):
		return false
	if !await _finishCutscene():
		return false
	if !await _awaitLocation("Lazysprings Saloon"):
		return false
	var street = _findNode("Street Door")
	if !_check(street != null, "the saloon street door exists"):
		return false
	street.playerNearby = true
	street.activate()
	return await _awaitLocation("Lazysprings")


func _departOnTrail() -> bool:
	var departure = _findNode("TrailDeparture")
	if !_check(departure != null, "the Lazysprings Trail departure exists"):
		return false
	departure.playerNearby = true
	departure.activate()
	return await _awaitSceneKey("overworld")


func _ranchBranch() -> bool:
	var overworld = sceneManager.get_current_scene()
	var area = overworld.get_node_or_null("Locations/Texas Freedom Ranch")
	if !_check(area != null, "the Overworld has the Texas Freedom Ranch anchor"):
		return false
	_enterArea(area)
	if !_check(await _awaitNextSceneKey() == "cutscene", "the ranch beat plays on the Overworld anchor"):
		return false
	if !_check(await _finishCutscene(), "the ranch beat finishes"):
		return false
	if !_check(await _awaitSceneKey("shootout"), "the ranch beat hands straight off to the standoff"):
		return false
	if !_check(await _resolveShootout(), "the standoff Shootout resolves"):
		return false
	if !_check(await _awaitSceneKey("overworld"), "the Shootout returns to the Overworld"):
		return false
	if !_check(Quests.isObjectiveCompleted(QUEST_ID, "get_horses_from_texas_freedom"), "the standoff completes the horses objective"):
		return false
	if !_check(await _ensureCutscene("Texas Freedom Fight End"), "the after-fight beat opens on the anchor"):
		return false
	if !_check(await _finishCutscene(), "the after-fight chain finishes"):
		return false
	return await _awaitSceneKey("overworld")



func _harvestAllHerbLocations(descriptors: Array) -> bool:
	for descriptor in descriptors:
		var overworld = sceneManager.get_current_scene()
		var player = _overworldPlayer(overworld)
		if !_check(overworld != null and player != null, "the Overworld is available before entering a herb Location"):
			return false
		overworld._enterExpeditionLocation(player, descriptor)
		if !await _awaitSceneKey("wfc_location"):
			return false
		var map = sceneManager.get_current_scene()
		if !await _awaitReady(map):
			return false
		await _resolve_location_event(map)
		if !await _harvestLocation(map):
			return false
		if !_check(await _leaveGenerated(map), "herb Location '%s' exits to the Overworld" % str(descriptor.location_id)):
			return false
		if TrailExpedition.getPendingLootTotal(QUEST_ID) >= FUND_TARGET:
			break
	return TrailExpedition.getPendingLootTotal(QUEST_ID) >= FUND_TARGET


func _harvestLocation(map) -> bool:
	if !await _harvestChunk(map):
		return false
	if !await _cross(map, "right"):
		return false
	if !await _harvestChunk(map):
		return false
	if !await _cross(map, "left"):
		return false
	if !await _cross(map, "bottom"):
		return false
	if !await _harvestChunk(map):
		return false
	return await _cross(map, "top")


func _harvestChunk(map) -> bool:
	var player = map.getPlayer()
	var originalMask: int = player.collision_mask if player != null else 0
	if player != null:
		player.collision_mask = 0
	map._setSensorsEnabled(false)
	await get_tree().physics_frame
	var harvested := true
	for node in _herbNodes(map):
		if !is_instance_valid(node):
			continue
		var targetCell: Vector2i = map._map().local_to_map(node.position)
		if !await _walkToCell(map, targetCell):
			printerr("  herb traversal failed for ", _sourceIdForNode(node), " at ", targetCell)
			harvested = false
			break
		await get_tree().physics_frame
		await get_tree().physics_frame
		if !is_instance_valid(node) or !node.canActivate():
			printerr("  herb proximity failed for ", _sourceIdForNode(node), " player=", map.getPlayer().position, " herb=", node.position if is_instance_valid(node) else Vector2.ZERO)
			harvested = false
			break
		node.activate()
		await get_tree().process_frame
		var overlay = _harvestOverlay(map)
		if overlay == null:
			printerr("  herb overlay failed for ", _sourceIdForNode(node))
			continue
		await _drivePerfectCuts(overlay)
		await get_tree().process_frame
		if !is_instance_valid(overlay) or map._harvestOverlay != overlay:
			printerr("  held herb result missing for ", _sourceIdForNode(node))
			harvested = false
			break
		overlay._unhandled_input(_actionEvent("INTERACT"))
		await get_tree().process_frame
		if map._harvestOverlay != null or map.getPlayer().paused:
			printerr("  herb result did not acknowledge for ", _sourceIdForNode(node))
			harvested = false
			break
	if player != null and is_instance_valid(player):
		player.collision_mask = originalMask
	map._setSensorsEnabled(true)
	await get_tree().physics_frame
	return harvested


func _sourceIdForNode(node) -> String:
	return str(node.get("sourceId")) if is_instance_valid(node) else "invalid"


## Follows the gameplay ground path with the real CharacterBody2D and Input
## actions, so herb proximity is reached through player movement rather than a
## direct harvest request.
func _walkToCell(map, targetCell: Vector2i) -> bool:
	var tileMap: TileMap = map._map()
	var tiles: Dictionary = map.generatedChunks[map.currentChunk].tiles
	var startCell: Vector2i = tileMap.local_to_map(map.getPlayer().position)
	var path := Reachability.groundPath(tiles, startCell, targetCell)
	if path.is_empty():
		printerr("  walk path missing from ", startCell, " to ", targetCell)
		return false
	var player = map.getPlayer()
	for cell in path:
		if cell == startCell:
			continue
		var targetPosition: Vector2 = tileMap.map_to_local(cell)
		var frames := 0
		while player.position.distance_to(targetPosition) > 2.0 and frames < 120:
			frames += 1
			var delta: Vector2 = targetPosition - player.position
			var pressed := []
			if delta.x > 1.0:
				pressed.append("MOVE_RIGHT")
			elif delta.x < -1.0:
				pressed.append("MOVE_LEFT")
			if delta.y > 1.0:
				pressed.append("MOVE_DOWN")
			elif delta.y < -1.0:
				pressed.append("MOVE_UP")
			for action in pressed:
				Input.action_press(action)
			await get_tree().physics_frame
			for action in pressed:
				Input.action_release(action)
		if player.position.distance_to(targetPosition) > 8.0:
			var colliders := []
			for index in player.get_slide_collision_count():
				var collision = player.get_slide_collision(index)
				var collider = collision.get_collider()
				colliders.append("%s:%s" % [collider.name if collider != null else "null", collider.get_class() if collider != null else "null"])
			printerr("  walk stopped ", player.position, " target ", targetPosition, " cell ", cell, " frames ", frames,
				" current=", tileMap.local_to_map(player.position), " paused=", player.paused,
				" slideCollisions=", colliders)
			return false
		startCell = cell
	return true


func _cross(map, direction: String) -> bool:
	var before = map.currentChunk
	if !map.requestChunkCrossing(direction):
		return false
	for _index in 600:
		await get_tree().physics_frame
		if map.currentChunk != before and map.getTransitionState() == 0:
			await _resolve_location_event(map)
			return true
	return false


func _resolve_location_event(map) -> void:
	for _frame in 2:
		await get_tree().process_frame
	if map == null or !map.has_method("isLocationEventOpen") or !map.isLocationEventOpen():
		return
	var view: Dictionary = Events.getView()
	var event_id := str(view.get("event_id", ""))
	var zone := str(map._locationEventZone())
	var definition: Dictionary = Events.catalog.getEvent("location", zone, event_id)
	var choice_id := _flavor_choice_id(definition, str(view.get("step_id", "")))
	if choice_id != "":
		Events.choose(choice_id)
		Events.acknowledge()
	elif Events.isActive():
		Events.cancelActive()
	for _frame in 3:
		await get_tree().process_frame


func _flavor_choice_id(definition: Dictionary, step_id: String) -> String:
	var steps: Dictionary = definition.get("steps", {})
	var step: Dictionary = steps.get(step_id, {})
	for choice_value in step.get("choices", []):
		if !(choice_value is Dictionary):
			continue
		var choice: Dictionary = choice_value
		if choice.has("next_step"):
			continue
		var outcome: Dictionary = choice.get("outcome", {})
		if str(outcome.get("kind", "")) in ["none", "text"]:
			return str(choice.get("id", ""))
	return ""


func _leaveGenerated(map) -> bool:
	await _resolve_location_event(map)
	var exit = null
	for node in map.get_node("Entities/Interactables").get_children():
		if node.has_method("activate") and node.get("sourceId") == null:
			exit = node
			break
	if exit == null:
		printerr("  exit interactable missing")
		return false
	var player = map.getPlayer()
	player.position = exit.position
	for _frame in 3:
		await get_tree().physics_frame
	if !is_instance_valid(exit) or !exit.canActivate():
		printerr("  exit not activatable player=", player.position, " exit=", exit.position, " enabled=", exit.enabled, " nearby=", exit.playerNearby, " playerPaused=", player.paused, " treePaused=", get_tree().paused, " eventOpen=", map.isLocationEventOpen(), " state=", map.getTransitionState())
		return false
	exit.activate()
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		if sceneManager.currentSceneKey == "overworld" and !sceneManager.transitioning:
			return true
		await get_tree().process_frame
	printerr("  exit did not reach Overworld: key=", sceneManager.currentSceneKey, " transitioning=", sceneManager.transitioning)
	return false


func _trailReturn() -> bool:
	var overworld = sceneManager.get_current_scene()
	var area = overworld.get_node_or_null("Locations/Lazysprings") if overworld != null else null
	if !_check(area != null, "the Overworld has the Lazysprings return entrance"):
		return false
	_enterArea(area)
	await get_tree().process_frame
	var screen = _trailReturnScreen(overworld)
	if !_check(screen != null, "the Trail Return screen opens on the pending loot"):
		return false
	screen.confirm()
	if !_check(await _awaitNextSceneKey() == "cutscene", "the confirmed return plays the join beat before Lazysprings loads"):
		return false
	if !await _finishCutscene():
		return false
	return await _awaitLocation("Lazysprings")


func _departForSnakeflats() -> bool:
	if !await _departOnTrail():
		return false
	if !_check(!TrailExpedition.hasExpedition(), "a completed fund objective seeds no herb expedition"):
		return false
	var overworld = sceneManager.get_current_scene()
	var area = overworld.get_node_or_null("Locations/Snakeflats") if overworld != null else null
	if !_check(area != null, "the Overworld has the Snakeflats entrance"):
		return false
	_enterArea(area)
	if !_check(await _awaitNextSceneKey() == "cutscene", "the arrival beat plays before Snakeflats loads"):
		return false
	if !await _finishCutscene():
		return false
	return await _awaitLocation("Snakeflats")


func _robTheBank() -> bool:
	var door = _findNode("Bank Door")
	if !_check(door != null, "the Snakeflats bank door exists"):
		return false
	door.playerNearby = true
	door.activate()
	if !_check(await _awaitNextSceneKey() == "cutscene", "the bank beat plays before the bank loads"):
		return false
	if !await _finishCutscene():
		return false
	return await _awaitLocation("Snakeflats")


func _escapeSnakeflats() -> bool:
	var ambush = _findNode("Sheriff Ambush")
	if !_check(ambush != null, "the Sheriff ambush trigger exists"):
		return false
	_enterArea(ambush)
	if !_check(ambush.canActivate(), "the ambush opens for the escape objective"):
		return false
	ambush.activate()
	if !await _awaitSceneKey("shootout"):
		return false
	if !await _resolveShootout():
		return false
	if !await _awaitLocation("Snakeflats"):
		return false
	if !await _ensureCutscene("After Fight"):
		return false
	if !await _finishCutscene():
		return false
	return await _awaitSceneKey("overworld")


func _returnToSaloon() -> bool:
	var overworld = sceneManager.get_current_scene()
	var area = overworld.get_node_or_null("Locations/Lazysprings") if overworld != null else null
	if !_check(area != null, "the Overworld has the Lazysprings return entrance"):
		return false
	_enterArea(area)
	if !await _awaitLocation("Lazysprings"):
		return false
	var door = _findNode("SaloonDoor")
	if !_check(door != null, "the saloon building door is usable for the return beat"):
		return false
	door.playerNearby = true
	door.activate()
	if !_check(await _awaitNextSceneKey() == "cutscene", "the return beat plays before the saloon loads"):
		return false
	if !await _finishCutscene():
		return false
	return await _awaitLocation("Lazysprings")



func _resolveShootout() -> bool:
	var shootout = sceneManager.get_current_scene()
	if !_check(shootout != null and shootout.has_method("presentFightResults"), "the authored Shootout loads"):
		return false
	shootout.battleOver = true
	shootout.presentFightResults({
		"winningSide": Shootout.TEAM_PLAYER,
		"fled": false,
		"outcome": "victory",
		"party": {},
		"rodeoLoot": {},
		"loot": { "money": 0, "items": [] },
	})
	shootout._on_end_screen_continue_pressed()
	for _index in 1200:
		await get_tree().process_frame
		if sceneManager.currentSceneKey != "shootout" and !sceneManager.transitioning:
			return true
	return false


func _finishCutscene() -> bool:
	var root = sceneManager.get_current_scene()
	if root == null or sceneManager.currentSceneKey != "cutscene":
		return false
	root.set_process(false)
	for _index in 4000:
		await get_tree().process_frame
		if !is_instance_valid(root) or sceneManager.currentSceneKey != "cutscene":
			return true
		if !bool(root.narrativeCommitted):
			root.advanceScene()
	return false


func _ensureCutscene(displayName: String) -> bool:
	var trigger = _cutsceneTrigger(displayName)
	if !_check(trigger != null, "'%s' has an authored trigger" % displayName):
		return false
	if trigger.has_method("canFire"):
		if !_check(bool(trigger.canFire()), "'%s' trigger passes its gate" % displayName):
			return false
	_enterArea(trigger)
	return await _awaitSceneKey("cutscene")


func _enterArea(area) -> void:
	if area == null:
		return
	var player = _currentPlayer()
	if player != null:
		area.body_entered.emit(player)


## The first scene key loaded after the current one, once its transition settles.
## Returns "" on timeout.
func _awaitNextSceneKey() -> String:
	var previousKey: String = sceneManager.currentSceneKey
	for _index in 900:
		await get_tree().process_frame
		if sceneManager.currentSceneKey != previousKey and !sceneManager.transitioning:
			return sceneManager.currentSceneKey
	return ""


## The authored entry-beat cutscene names on a door or chunk Location entry.
func _entry_beat_names(node) -> Array:
	var names := []
	var beats = node.get("entryBeats")
	if !(beats is Array):
		return names
	for value in beats:
		if value is Dictionary:
			names.append(str(value.get("name", "")))
	return names


func _currentPlayer():
	if sceneManager.currentSceneKey == "overworld":
		return _overworldPlayer(sceneManager.get_current_scene())
	for actor in get_tree().get_nodes_in_group("location_player"):
		if actor is Node2D and sceneManager.get_current_scene().is_ancestor_of(actor):
			return actor
	return null


func _overworldPlayer(overworld):
	if overworld == null:
		return null
	return overworld.get_node_or_null("Actors/PlayerOverworldActor")


func _overworldTrigger(triggerName: String):
	var overworld = sceneManager.get_current_scene()
	if overworld == null:
		return null
	return overworld.get_node_or_null("Triggers/" + triggerName)


func _findNode(nodeName: String):
	var scene = sceneManager.get_current_scene()
	if scene == null:
		return null
	return scene.find_child(nodeName, true, false)


func _cutsceneTrigger(displayName: String):
	var scene = sceneManager.get_current_scene()
	if scene == null:
		return null
	for node in scene.find_children("*", "Area2D", true, false):
		if str(node.get("cutsceneName")) == displayName:
			return node
	return null


func _locationRoot() -> Node:
	var scene = sceneManager.get_current_scene()
	if scene == null or scene.get_child_count() == 0:
		return null
	return scene.get_child(0)


func _currentLocationName() -> String:
	var value = Locations.currentLocation
	if value is Dictionary:
		return str((value as Dictionary).get("location", ""))
	return str(value)


func _herbNodes(map) -> Array:
	var herbs := []
	var host = map.get_node_or_null("Entities/Interactables")
	if host == null:
		return herbs
	for node in host.get_children():
		if node.has_method("activate") and node.get("herbId") != null and str(node.get("sourceId")) != "":
			herbs.append(node)
	return herbs


func _harvestOverlay(map):
	var host = map.get_node_or_null("Minigame")
	if host == null or host.get_child_count() == 0:
		return null
	return host.get_child(0)


func _drivePerfectCuts(overlay) -> void:
	for index in 4:
		overlay._marker = float(overlay._bands[overlay._cutIndex])
		overlay._resolveCut()
		if index < 3:
			overlay._startCut()
	await get_tree().process_frame


func _actionEvent(action: String) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	return event


func _trailReturnScreen(overworld):
	if overworld == null:
		return null
	for child in overworld.get_children():
		if child.has_method("confirm") and child.get("townId") != null:
			return child
	return null


func _awaitReady(map) -> bool:
	for _index in 1200:
		if !is_instance_valid(map):
			return false
		if map.isResumeReady():
			return true
		await get_tree().process_frame
	return false


func _awaitSceneKey(sceneKey: String, maxFrames := 2400) -> bool:
	for _index in maxFrames:
		if sceneManager.currentSceneKey == sceneKey and !sceneManager.transitioning:
			return true
		await get_tree().process_frame
	return false


func _awaitLocation(locationName: String, maxFrames := 2400) -> bool:
	for _index in maxFrames:
		var scene = sceneManager.get_current_scene()
		if sceneManager.currentSceneKey == "pregenerated_location" and !sceneManager.transitioning and _currentLocationName() == locationName:
			# The key can change a frame before the Location is live; require the
			# instantiated scene so node lookups cannot hit the previous scene.
			if scene != null and scene.find_child("PlayerActor", true, false) != null:
				return true
		await get_tree().process_frame
	return false


func _cleanup() -> void:
	SaveGame.deleteSave()
	Party.resetForNewGame()
	Quests.resetForNewGame()
	Locations.resetForNewGame()
	TrailExpedition.resetForNewGame()
	QuestFund.resetForNewGame()
	Cutscene.resetForNewGame()
	GeneratedLocations.releaseAllStaticSessions()
	SaveGame.deleteSave()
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
	storage.cleanup()


func _check(condition: bool, message: String) -> bool:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
	return condition

