extends Node

const SceneManagerScene = preload("res://Nodes/Scene Manager/SceneManager.tscn")
const HerbTrailPlan = preload("res://Data/Herbs/HerbTrailPlan.gd")
const SAVE_PATH := "user://location_event_flow_test.json"
const LOCATION := "Event Test Grove"
const PENDING_LOCATION := "Clearwater Grove"
const SCENE_PATH := "res://Location/Location Generation/Clearwater Grove/ClearwaterGrove.tscn"
const POOL_KEY := "location:wild_west"
const WILD_WEST_ANCHOR := Vector2i(8, 12)

var failures := 0
var sceneManager: Node
var _production_pool: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	SaveGame.savePath = SAVE_PATH
	SaveGame.activeSlot = ""
	SaveGame.deleteSave()
	Locations.resetForNewGame()
	GeneratedLocations.releaseAllStaticSessions()
	TrailExpedition.resetForNewGame()
	sceneManager = SceneManagerScene.instantiate()
	sceneManager.initialScene = ""
	sceneManager.autosaveEnabled = true
	get_node("/root").add_child.call_deferred(sceneManager)
	await get_tree().process_frame
	await get_tree().process_frame
	_production_pool = Events.catalog.getPool("location", "wild_west")
	await _run()
	await _cleanup()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _run() -> void:
	await _test_static_flavor_and_combat_return()
	await _test_pending_continue_restarts_step_one()
	await _test_expedition_combat_return()


func _set_pool(entries: Dictionary) -> void:
	Events.catalog._poolCache[POOL_KEY] = entries.duplicate(true)


func _flavor_pool() -> Dictionary:
	var pool := {
		"quiet_test": {
			"id": "quiet_test",
			"title": "Quiet Test",
			"weight": 1000000,
			"start_step": "start",
			"steps": {
				"start": {
					"text": "A quiet test event.",
					"image_type": "",
					"music": "",
					"choices": [
						{ "id": "rest", "label": "Rest", "result_text": "Rested", "outcome": { "kind": "none" } },
						{ "id": "move", "label": "Move", "result_text": "Moved", "outcome": { "kind": "none" } },
					],
				},
			},
		},
	}
	pool.merge(_encounter_pool(), true)
	return pool


func _encounter_pool() -> Dictionary:
	return {
		"combat_test": {
			"id": "combat_test",
			"title": "Combat Test",
			"weight": 1,
			"start_step": "start",
			"steps": {
				"start": {
					"text": "Armed riders block the test trail.",
					"image_type": "encounter",
					"music": "",
					"choices": [
						{ "id": "fight", "label": "Draw", "result_text": "Draw", "outcome": { "kind": "encounter", "poolZone": "wild_west" } },
						{ "id": "flee", "label": "Back away", "result_text": "Backed away", "outcome": { "kind": "none" } },
					],
				},
			},
		},
	}


func _start_static_test_setup(seedValue: int) -> void:
	Locations.resetForNewGame()
	GeneratedLocations.releaseAllStaticSessions()
	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	Locations.enterNonTownLocation(LOCATION)
	Overworld.spawnChunk = WILD_WEST_ANCHOR
	var session = GeneratedLocations.ensureStaticSession(
		LOCATION, "ClearwaterGrove", "Clearwater Grove", Vector2i(32, 64), Vector2i.ZERO)
	session.sessionSeed = seedValue
	session.setLayout([Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)])

func _test_static_flavor_and_combat_return() -> void:
	print("--- Static Location event offer, guards and revisit ---")
	_start_static_test_setup(8080)
	var session = GeneratedLocations.getStaticSession(LOCATION)
	_set_pool(_flavor_pool())
	var previous_scene_id: int = sceneManager.get_current_scene().get_instance_id() if sceneManager.get_current_scene() != null else 0
	sceneManager.change_scene("wfc_location", { "location": LOCATION, "scenePath": SCENE_PATH })
	_check(await _apply_rules_before_offer(previous_scene_id, { "chance": 100, "shootoutChance": 0 }), "the test event rules are applied before the initial offer")
	_check(await _await_scene_key("wfc_location"), "the generated Event test Location loads")
	var map = sceneManager.get_current_scene()
	if !_check(map != null and await _await_ready(map), "the map becomes resume-ready"):
		return
	_check(map.currentChunk == Vector2i.ZERO, "the event test begins in its entry chunk")
	_check(session.getChunkEventState(Vector2i.ZERO).is_empty(), "the entry chunk records no event plan")
	_check(!map.isLocationEventOpen() and !Events.isActive() and !get_tree().paused, "the entry chunk opens no Location event")
	_check(map.requestChunkCrossing("right"), "crossing to the first event-bearing chunk is accepted")
	_check(await _await_chunk(map, Vector2i(1, 0)), "the second chunk commits")
	var first_state: Dictionary = session.getChunkEventState(Vector2i(1, 0))
	_check(str(first_state.get("event_id", "")) == "quiet_test" and !bool(first_state.get("resolved", true)), "first discovery of a later chunk persists the planned event before UI")
	_check(map.isLocationEventOpen() and Events.isActive(), "the Location event opens after settled readiness")
	_check(str(Events.getView().get("surface", "")) == "location" and str(Events.getView().get("event_id", "")) == "quiet_test", "Events runs the Location surface session")
	_check(Events.session.getSourceId() == "%s:1,0:quiet_test" % LOCATION, "the event source id scopes Location, chunk and event")
	_check(map.blocksJournal() and !map.canOpenOverview(), "the active Location event blocks Journal and overview programmatically")
	_check(!map.requestChunkCrossing("right"), "the active Location event blocks border crossings programmatically")
	_check(!map.requestHerbHarvest(null), "the active Location event blocks harvest activation")
	_check(get_tree().paused, "the shared event popup pauses the tree")
	await _next_frames(3)
	_check(sceneManager.eventPopup.isOpen and sceneManager.eventPopup.visible, "the Location event renders in the shared popup")
	_check(sceneManager.eventPopup.get_viewport().gui_get_focus_owner() is Button, "the Location popup owns keyboard focus")
	_send_action("ui_accept")
	await _next_frames(2)
	_check(Events.isResultHeld(), "the focused keyboard choice selects 'rest'")
	_check(sceneManager.eventPopup.continueButton.has_focus(), "the held Location result focuses Continue")
	_send_action("ui_accept")
	await _next_frames(2)
	_check(!Events.isActive(), "the keyboard Continue commits and closes the flavor result")
	_check(bool(session.getChunkEventState(Vector2i(1, 0)).get("resolved", false)), "a committed flavor event resolves its chunk once")
	_check(!map.isLocationEventOpen() and !map.blocksJournal() and !get_tree().paused, "closing the event restores modal control")
	await _test_static_combat_return(map, session)


func _test_static_combat_return(map, session) -> void:
	print("\n--- Encounter event, modal guards and exact Shootout return ---")
	_set_pool(_encounter_pool())
	map.generationVariables["events"] = { "chance": 100, "shootoutChance": 100 }
	var place_callback := func(chunk):
		if chunk == Vector2i(2, 0):
			var arriving = map.getPlayer()
			arriving.position = _offset_walkable_position(map, arriving)
	map.chunkArrived.connect(place_callback)
	_check(map.requestChunkCrossing("right"), "crossing to the next undiscovered chunk is accepted")
	_check(await _await_chunk(map, Vector2i(2, 0)), "the destination chunk commits")
	if map.chunkArrived.is_connected(place_callback):
		map.chunkArrived.disconnect(place_callback)
	var combat_state: Dictionary = session.getChunkEventState(Vector2i(2, 0))
	_check(str(combat_state.get("event_id", "")) == "combat_test" and bool(combat_state.get("allows_shootout", false)) and !bool(combat_state.get("resolved", true)), "first discovery persists a pending shootout-capable plan")
	_check(map.isLocationEventOpen() and str(Events.getView().get("event_id", "")) == "combat_test", "the combat event opens after arrival settles")
	_check(!map.requestChunkCrossing("left") and !map.canOpenOverview() and map.blocksJournal(), "the combat modal guards every programmatic bypass")
	var player = map.getPlayer()
	var origin_position: Vector2 = player.global_position
	var origin_cell: Vector2i = map._map().local_to_map(origin_position)
	_check(origin_position.distance_to(map._map().map_to_local(origin_cell)) > 0.1, "the exact origin is not snapped to a tile center")
	await _next_frames(3)
	var fight_button: Button = _popup_choice_button("fight")
	_check(fight_button != null and sceneManager.eventPopup.visible, "the combat choice renders in the shared popup")
	_click_control(fight_button)
	await _next_frames(2)
	_check(Events.isResultHeld(), "a real mouse click holds the combat result")
	_check(!bool(session.getChunkEventState(Vector2i(2, 0)).get("resolved", true)), "an encounter does not resolve before its launcher accepts")
	_click_control(sceneManager.eventPopup.continueButton)
	await _next_frames(2)
	_check(!Events.isActive(), "mouse Continue hands off to the Shootout launcher")
	_check(bool(session.getChunkEventState(Vector2i(2, 0)).get("resolved", false)), "accepted Shootout launch resolves the chunk")
	_check(sceneManager.hasPendingShootout(), "the router owns the pending Shootout context")
	_check(await _await_scene_key("shootout"), "the Shootout scene loads")
	var shootout = sceneManager.get_current_scene()
	_check(shootout != null and str(shootout.encounterSource) == "location_event", "the Shootout keeps location_event source")
	_check(str(shootout.encounterSourceId).begins_with("%s:2,0:combat_test:" % LOCATION), "the Shootout source id carries the Location event identity")
	var origin: Dictionary = sceneManager._shootoutContext.get("origin", {})
	_check(str(origin.get("sceneKey", "")) == "wfc_location", "origin records the generated scene key")
	_check(str(origin.get("definitionId", "")) == "ClearwaterGrove" and str(origin.get("inputSetId", "")) == "Clearwater Grove", "origin records generation identity")
	_check(str(origin.get("generatedSessionId", "")) == session.instanceId, "origin records the owned session id")
	_check(origin.get("currentChunk", null) == Vector2i(2, 0), "origin records the exact chunk")
	_check(str(origin.get("scenePath", "")) == SCENE_PATH, "origin records the shared scene path")
	_check(origin.get("playerPosition", null) is Vector2 and (origin.playerPosition as Vector2).distance_to(origin_position) < 0.01, "origin records the exact player position")
	await _finish_shootout(shootout)
	_check(await _await_scene_key("wfc_location"), "the Shootout result returns to the generated Location")
	var returned = sceneManager.get_current_scene()
	if !_check(returned != null and await _await_ready(returned), "the returned generated map becomes ready"):
		return
	_check(returned.get_instance_id() != map.get_instance_id(), "return constructs a fresh generated map")
	_check(returned.currentChunk == Vector2i(2, 0) and returned.session.instanceId == session.instanceId, "return restores the exact static session and chunk")
	var returned_player = returned.getPlayer()
	_check(returned_player != null and returned_player.global_position.distance_to(origin_position) < 0.01, "return restores the exact player position")
	_check(!returned.isLocationEventOpen() and !Events.isActive(), "a resolved combat chunk does not reopen its event")
	_check(returned.requestChunkCrossing("left"), "the resolved chunk can cross away")
	_check(await _await_chunk(returned, Vector2i(1, 0)), "the party revisits the resolved flavor chunk")
	_check(!returned.isLocationEventOpen() and !Events.isActive(), "revisiting a resolved chunk never repeats its event")
	_check(returned.requestChunkCrossing("left"), "the party can cross back to the entry chunk")
	_check(await _await_chunk(returned, Vector2i.ZERO), "the party revisits the event-free entry chunk")
	_check(!returned.isLocationEventOpen() and !Events.isActive() and returned.session.getChunkEventState(Vector2i.ZERO).is_empty(), "the entry chunk stays event-free on revisit")
	await _next_frames(2)
	_check(!Events.isActive(), "no deferred offer reopens an event")


func _test_pending_continue_restarts_step_one() -> void:
	print("\n--- Continue reloads a pending chunk plan at step one ---")
	GeneratedLocations.releaseAllStaticSessions()
	Locations.enterNonTownLocation(PENDING_LOCATION)
	Overworld.spawnChunk = WILD_WEST_ANCHOR
	_set_pool(_production_pool)
	var session = GeneratedLocations.ensureStaticSession(
		PENDING_LOCATION, "ClearwaterGrove", "Clearwater Grove", Vector2i(32, 64), Vector2i.ZERO)
	session.sessionSeed = 6161
	session.setLayout([Vector2i(0, 0), Vector2i(1, 0)])
	session.discover(Vector2i(0, 0))
	session.currentChunk = Vector2i(1, 0)
	session.discover(Vector2i(1, 0))
	var record: Dictionary = session.setChunkEventState(Vector2i(1, 0), {
		"event_id": "prospectors_cache",
		"allows_shootout": false,
		"resolved": false,
	})
	_check(bool(record.get("success", false)), "the pending test plan is persisted")
	_check(Locations.captureResumeCheckpoint("wfc_location", Vector2(220.5, 420.25)), "a pending generated Location captures a checkpoint")
	var saved: Dictionary = SaveGame.save()
	_check(bool(saved.get("success", false)), "a format-2 pending session saves")
	_check(sceneManager.continueGame(), "Continue accepts the pending generated Location checkpoint")
	_check(await _await_scene_key("wfc_location"), "Continue loads the generated Location")
	var resumed = sceneManager.get_current_scene()
	if !_check(resumed != null and await _await_ready(resumed), "the continued map becomes ready"):
		return
	_check(resumed.session.instanceId == session.instanceId, "Continue restores the static session identity")
	_check(resumed.currentChunk == Vector2i(1, 0), "Continue restores the pending chunk")
	_check(resumed.isLocationEventOpen() and Events.isActive(), "the pending record reconstructs its event after readiness")
	var view: Dictionary = Events.getView()
	_check(str(view.get("event_id", "")) == "prospectors_cache", "the pending production Location event keeps its recorded id without rerolling")
	_check(str(view.get("step_id", "")) == "start" and int(view.get("step_number", 0)) == 1, "the pending event restarts at step one")
	var pending_state: Dictionary = resumed.session.getChunkEventState(Vector2i(1, 0))
	_check(!bool(pending_state.get("resolved", true)) and bool(get_tree().paused), "the pending record stays unresolved while its modal is open")
	var choices: Array = view.get("choices", [])
	_check(!choices.is_empty(), "the reloaded event offers choices")
	if choices.is_empty():
		return
	var gold_before: int = Party.getResourceQuantity("gold_nugget")
	await _next_frames(3)
	var claim_button: Button = _popup_choice_button("claim_prospector_cache")
	_check(claim_button != null and sceneManager.eventPopup.visible, "the reloaded production Location choice renders in the popup")
	_click_control(claim_button)
	await _next_frames(2)
	_check(Events.isResultHeld() and Party.getResourceQuantity("gold_nugget") == gold_before, "mouse choosing holds the production Location loot before Continue")
	_click_control(sceneManager.eventPopup.continueButton)
	await _next_frames(2)
	_check(!Events.isActive(), "mouse Continue commits the reloaded production Location event once")
	_check(Party.getResourceQuantity("gold_nugget") == gold_before + 1, "the production Location loot grants its resource stack")
	var resolved_state: Dictionary = resumed.session.getChunkEventState(Vector2i(1, 0))
	_check(bool(resolved_state.get("resolved", false)) and str(resolved_state.get("event_id", "")) == "prospectors_cache", "the continued event resolves its persisted record")
	_check(!resumed.isLocationEventOpen() and !Events.isActive() and !get_tree().paused, "the continued event closes and restores control")


func _test_expedition_combat_return() -> void:
	print("\n--- Expedition Location combat return through its descriptor ---")
	TrailExpedition.resetForNewGame()
	Locations.enterTown("Lazysprings")
	_check(bool(Locations.startTrail().get("success", false)), "a fresh Trail starts for the expedition test")
	var descriptor: Dictionary = HerbTrailPlan.buildDescriptors(777)[0]
	var started: Dictionary = TrailExpedition.startExpedition("bank_robbery", 777, [descriptor])
	if !_check(bool(started.get("success", false)), "the descriptor expedition starts"):
		return
	var location_id := str(descriptor.location_id)
	var session = TrailExpedition.getSession(location_id)
	_check(session != null, "TrailExpedition owns the generated session")
	if session == null:
		return
	Locations.enterNonTownLocation(location_id)
	Overworld.spawnChunk = WILD_WEST_ANCHOR
	_set_pool(_production_pool)
	var event_chunk := Vector2i(1, 0)
	session.currentChunk = event_chunk
	var pending: Dictionary = session.setChunkEventState(event_chunk, {
		"event_id": "canyon_waylayers",
		"allows_shootout": true,
		"resolved": false,
	})
	_check(bool(pending.get("success", false)), "the expedition chunk gets a pending encounter plan")
	sceneManager.change_scene("wfc_location", { "location": location_id })
	_check(await _await_scene_key("wfc_location"), "the expedition Location loads its descriptor scene")
	var map = sceneManager.get_current_scene()
	if !_check(map != null and await _await_ready(map), "the expedition map becomes ready"):
		return
	_check(map.name == "BankRobberyHerb", "the runtime id resolves through the descriptor scene path")
	_check(map.session == session and map.session.instanceId == str(descriptor.session_id), "the map binds the expedition-owned session")
	_check(map.isLocationEventOpen() and str(Events.getView().get("event_id", "")) == "canyon_waylayers", "the pending expedition event opens")
	var context: Dictionary = map.getShootoutOriginContext()
	var context_descriptor: Dictionary = context.get("descriptor", {})
	_check(str(context_descriptor.get("location_id", "")) == location_id and str(context_descriptor.get("session_id", "")) == str(descriptor.session_id), "the origin context carries the saved expedition descriptor")
	_check(str(context.get("scenePath", "")) == str(descriptor.scene_path), "the origin context carries the descriptor scene path")
	var player = map.getPlayer()
	var origin_position: Vector2 = player.global_position
	var fight_id := _choice_id_containing(Events.getView(), "fight")
	_check(fight_id != "" and Events.choose(fight_id).get("success", false), "the expedition combat choice enters its held result")
	var acknowledged: Dictionary = Events.acknowledge()
	_check(str(acknowledged.get("resolution", "")) == "encounter_launched", "the expedition combat launches the Shootout")
	_check(bool(session.getChunkEventState(event_chunk).get("resolved", false)), "the expedition chunk resolves on accepted launch")
	_check(await _await_scene_key("shootout"), "the expedition Shootout loads")
	var shootout = sceneManager.get_current_scene()
	var origin: Dictionary = sceneManager._shootoutContext.get("origin", {})
	_check(str(origin.get("descriptor", {}).get("location_id", "")) == location_id, "the Shootout origin keeps the expedition descriptor")
	_check(str(origin.get("definitionId", "")) == str(descriptor.definition_id) and str(origin.get("inputSetId", "")) == str(descriptor.input_set_id), "the Shootout origin keeps generator identity")
	_check(str(origin.get("generatedSessionId", "")) == str(descriptor.session_id), "the Shootout origin keeps the expedition session id")
	_check(origin.get("currentChunk", null) == event_chunk, "the Shootout origin keeps the expedition chunk")
	_check(str(origin.get("scenePath", "")) == str(descriptor.scene_path), "the Shootout origin keeps the shared descriptor scene")
	_check(origin.get("playerPosition", null) is Vector2 and (origin.playerPosition as Vector2).distance_to(origin_position) < 0.01, "the Shootout origin keeps the exact expedition player position")
	await _finish_shootout(shootout)
	_check(await _await_scene_key("wfc_location"), "the Shootout returns to the expedition Location")
	var returned = sceneManager.get_current_scene()
	if !_check(returned != null and await _await_ready(returned), "the returned expedition map becomes ready"):
		return
	_check(returned.name == "BankRobberyHerb", "return uses the shared descriptor scene instead of guessing from the runtime id")
	_check(returned.session.instanceId == str(descriptor.session_id) and returned.currentChunk == event_chunk, "return restores the expedition session and chunk")
	var returned_player = returned.getPlayer()
	_check(returned_player != null and returned_player.global_position.distance_to(origin_position) < 0.01, "return restores the exact expedition player position")
	_check(bool(returned.session.getChunkEventState(event_chunk).get("resolved", false)) and !returned.isLocationEventOpen(), "the returned expedition chunk stays resolved")
	_check(!TrailExpedition.getLocationDescriptor(location_id).is_empty(), "the expedition descriptor remains owned across combat")


func _popup_choice_button(choiceId: String) -> Button:
	for child in sceneManager.eventPopup.choiceList.get_children():
		if child is Button and str(child.get_meta("choice_id", "")) == choiceId:
			return child
	return null


func _send_action(action: String) -> void:
	var press := InputEventAction.new()
	press.action = action
	press.pressed = true
	Input.parse_input_event(press)
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	Input.parse_input_event(release)


func _click_control(control: Control) -> void:
	if control == null or !is_instance_valid(control):
		return
	var position := control.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	Input.parse_input_event(motion)
	var press := InputEventMouseButton.new()
	press.position = position
	press.global_position = position
	press.button_index = MOUSE_BUTTON_LEFT
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	press.pressed = true
	Input.parse_input_event(press)
	var release := InputEventMouseButton.new()
	release.position = position
	release.global_position = position
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	Input.parse_input_event(release)


func _offset_walkable_position(map, player) -> Vector2:
	var cell: Vector2i = map._map().local_to_map(player.position)
	if map._isWalkableTile(cell):
		return map._map().map_to_local(cell) + Vector2(0.75, -0.5)
	return player.position


func _apply_rules_before_offer(previousSceneId: int, rules: Dictionary) -> bool:
	var deadline := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline:
		var scene = sceneManager.get_current_scene() if sceneManager != null else null
		if scene != null and scene.get_instance_id() != previousSceneId and scene.has_method("getCurrentSession") and scene.getCurrentSession() != null:
			var variables = scene.get("generationVariables")
			if variables is Dictionary and !(variables as Dictionary).is_empty():
				(variables as Dictionary)["events"] = rules.duplicate(true)
				return true
		await get_tree().process_frame
	return false


func _choice_id(view: Dictionary, wanted: String) -> String:
	for choice in view.get("choices", []):
		if choice is Dictionary and str(choice.get("id", "")) == wanted:
			return wanted
	return wanted


func _choice_id_containing(view: Dictionary, fragment: String) -> String:
	for choice in view.get("choices", []):
		if choice is Dictionary and str(choice.get("id", "")).contains(fragment):
			return str(choice.id)
	return ""


func _finish_shootout(shootout) -> void:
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


func _await_scene_key(sceneKey: String, maxFrames := 1800) -> bool:
	var deadline := Time.get_ticks_msec() + 30000
	for _index in maxFrames:
		if sceneManager != null and sceneManager.currentSceneKey == sceneKey and !sceneManager.transitioning:
			return true
		if Time.get_ticks_msec() >= deadline:
			return false
		await get_tree().process_frame
	return false


func _await_ready(map, maxFrames := 1800) -> bool:
	var deadline := Time.get_ticks_msec() + 30000
	for _index in maxFrames:
		if !is_instance_valid(map):
			return false
		if map.isResumeReady():
			return true
		if Time.get_ticks_msec() >= deadline:
			return false
		await get_tree().process_frame
	return false


func _await_chunk(map, target: Vector2i, maxFrames := 1800) -> bool:
	var deadline := Time.get_ticks_msec() + 30000
	for _index in maxFrames:
		if !is_instance_valid(map):
			return false
		if map.currentChunk == target and map.getTransitionState() == 0 and map.isResumeReady():
			return true
		if Time.get_ticks_msec() >= deadline:
			return false
		await get_tree().process_frame
	return false


func _next_frames(count: int) -> void:
	for _index in count:
		await get_tree().process_frame


func _cleanup() -> void:
	get_tree().paused = false
	if Events.isActive():
		Events.resetForNewGame()
	if sceneManager != null and is_instance_valid(sceneManager):
		var manager = sceneManager
		manager.queue_free()
		if manager.is_inside_tree():
			await manager.tree_exited
	GeneratedLocations.releaseAllStaticSessions()
	TrailExpedition.resetForNewGame()
	Events.catalog._poolCache.erase(POOL_KEY)
	SaveGame.deleteSave()
	await get_tree().process_frame
	var music = get_node_or_null("/root/MusicPlayer")
	if music != null and music.has_method("shutdown"):
		music.shutdown()
	if Overworld._coordinates != null:
		Overworld._coordinates.dispose()
		Overworld._coordinates = null
	await get_tree().process_frame
	await get_tree().create_timer(0.1).timeout


func _check(condition: bool, message: String) -> bool:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
	return condition

