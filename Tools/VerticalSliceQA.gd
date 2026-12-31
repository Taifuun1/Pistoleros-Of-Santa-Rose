extends Node

## Local QA helper for the Trail/encounter vertical slice.
##
## Registered as the `VerticalSliceQA` autoload. Its shortcuts require a debug
## build and stay inert in release builds.
##
## O: print authoritative state
## Ctrl+Shift+E: force the authored Wild West event
## Ctrl+Shift+L: force the authored loot event
## Ctrl+Shift+G: debug-launch WildWestRaiders through the real SceneManager
## Ctrl+Shift+T: start a Trail from a Town
## Ctrl+Shift+D: enter Donnafolk Cave, a generated Location with guaranteed events
## Ctrl+Shift+I: fill carried inventory to capacity
## Ctrl+Shift+Backspace: drop all carried stacks and clear belt reservations
## Ctrl+Shift+M: return to the main menu without restarting the process

const WILD_WEST_EVENT := "wild_west_cache_raiders"
const LOOT_EVENT := "abandoned_wagon"
const WILD_WEST_RAIDERS := "res://Data/Shootout/Encounters/WildWestRaiders.gd"
const EVENT_LOCATION_ID := "Donnafolk Caves"
const EVENT_LOCATION_DEFINITION := "DonnafolkCave"
const EVENT_LOCATION_INPUT_SET := "Donnafolk Cave"
const EVENT_LOCATION_SCENE := "res://Location/Location Generation/Donnafolk Cave/DonnafolkCave.tscn"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _shortcut_input(event: InputEvent) -> void:
	if !OS.is_debug_build():
		return
	if !(event is InputEventKey) or !event.pressed or event.echo:
		return
	var key := (event as InputEventKey).keycode
	if key == KEY_O:
		print_state()
		get_viewport().set_input_as_handled()
		return
	if !event.ctrl_pressed or !event.shift_pressed:
		return
	match key:
		KEY_E:
			force_wild_west_event()
		KEY_L:
			force_loot_event()
		KEY_G:
			launch_debug_wild_west()
		KEY_T:
			start_trail_from_town()
		KEY_D:
			enter_generated_event_location()
		KEY_I:
			fill_inventory()
		KEY_BACKSPACE:
			clear_inventory()
		KEY_M:
			return_to_main_menu()
		_:
			return
	get_viewport().set_input_as_handled()


func print_state() -> void:
	var locations = _singleton("Locations")
	var party = _singleton("Party")
	var events = _singleton("OverworldEvents")
	var music = _singleton("MusicPlayer")
	var overworld = _singleton("Overworld")
	var discovery = _singleton("Discovery")
	var vendors = _singleton("Vendors")
	var shootoutGlobals = _singleton("Shootout")
	var manager := get_tree().root.get_node_or_null("SceneManager")
	var origin := {}
	var pendingShootout := false
	if manager != null:
		origin = manager.get("_shootoutContext").get("origin", {})
		pendingShootout = bool(manager.call("hasPendingShootout"))
		if manager.has_method("get_current_scene"):
			var scene = manager.call("get_current_scene")
			if scene != null and scene.get("encounterName") != null:
				print("[VerticalSliceQA] shootout=", scene.get("encounterName"), " zone=", scene.get("encounterZoneId"), " lootEnabled=", scene.get("encounterLootEnabled"), " consumed=", scene.get("consumedBeltItems"))
	print("[VerticalSliceQA] locations=", locations.exportState(), " townContext=", locations.isCurrentLocationTown())
	print("[VerticalSliceQA] party money=", party.money, " inventory=", party.inventory)
	print("[VerticalSliceQA] belt=", party.getBeltSnapshot("Walker Langley"))
	print("[VerticalSliceQA] events active=", events.event_active, " distance=", events.distance_since_last_event)
	print("[VerticalSliceQA] music track=", music.currentTrackId, " zone=", music.currentZone, " stack=", music.musicStack)
	print("[VerticalSliceQA] overworld position=", overworld.getOverworldMapPosition())
	print("[VerticalSliceQA] discovery=", discovery.exportState(), " vendors=", vendors.exportState())
	print("[VerticalSliceQA] pendingRequest=", shootoutGlobals.get("pendingRequest"))
	print("[VerticalSliceQA] pendingShootout=", pendingShootout, " origin=", origin)


func force_wild_west_event() -> void:
	_force_overworld_event(WILD_WEST_EVENT)


func force_loot_event() -> void:
	_force_overworld_event(LOOT_EVENT)


func _force_overworld_event(eventId: String) -> void:
	var events = _singleton("OverworldEvents")
	var pool: Dictionary = events.call("get_event_pool_for_zone", "wild_west")
	if !pool.has(eventId):
		push_warning("VerticalSliceQA: event '%s' is not present in the Zone pool." % eventId)
		return
	events.distance_since_last_event = 0.0
	var service = get_tree().root.get_node_or_null("Events")
	if service != null:
		var started: Dictionary = service.start({
			"surface": "overworld", "event_id": eventId, "zone_id": "wild_west",
			"source_id": "overworld:%s" % eventId, "origin": { "sceneKey": "overworld" },
			"definition": pool[eventId],
			"runtime_context": { "zoneId": "wild_west", "origin": { "sceneKey": "overworld" } },
		})
		if !bool(started.get("success", false)):
			push_warning("VerticalSliceQA: event '%s' was not started (%s)." % [eventId, str(started.get("reason", "unknown"))])
			return
	events.event_triggered.emit(str(pool[eventId].get("title", eventId)), pool[eventId])


func enter_generated_event_location() -> void:
	var manager := get_tree().root.get_node_or_null("SceneManager")
	if manager == null or !manager.has_method("change_scene"):
		push_warning("VerticalSliceQA: SceneManager is unavailable.")
		return
	var locations = _singleton("Locations")
	if locations == null:
		push_warning("VerticalSliceQA: Locations is unavailable.")
		return
	if !bool(locations.call("isOnTrail")):
		locations.call("enterTown", "Lazysprings")
		locations.call("startTrail")
	locations.call("enterNonTownLocation", EVENT_LOCATION_ID)
	var generated = _singleton("GeneratedLocations")
	if generated != null and generated.has_method("releaseStaticSession"):
		generated.call("releaseStaticSession", EVENT_LOCATION_ID)
	manager.call("change_scene", "wfc_location", {
		"location": EVENT_LOCATION_ID,
		"scenePath": EVENT_LOCATION_SCENE,
		"definitionId": EVENT_LOCATION_DEFINITION,
		"inputSetId": EVENT_LOCATION_INPUT_SET,
	})


func launch_debug_wild_west() -> void:
	var manager := get_tree().root.get_node_or_null("SceneManager")
	if manager == null or !manager.has_method("launchShootout"):
		push_warning("VerticalSliceQA: SceneManager is unavailable.")
		return
	var launched: bool = manager.call("launchShootout", {
		"encounterPath": WILD_WEST_RAIDERS,
		"zoneId": "wild_west",
		"source": "debug",
		"sourceId": "vertical-slice-qa",
		"progression": { "band": "early" },
	})
	if !launched:
		push_warning("VerticalSliceQA: SceneManager rejected the debug Wild West launch.")


func start_trail_from_town() -> void:
	var locations = _singleton("Locations")
	var helper = _singleton("HelperFunctions")
	var result: Dictionary = locations.call("startTrail")
	if bool(result.get("success", false)):
		helper.call("changeScene", "overworld")
	else:
		push_warning("VerticalSliceQA: Trail start rejected (%s)." % str(result.get("reason", "unknown")))


func fill_inventory() -> void:
	var party = _singleton("Party")
	var generator = _singleton("ItemGeneration")
	var snapshotForCapacity: Dictionary = party.call("getInventorySnapshot")
	var capacity := int(snapshotForCapacity.get("capacity", 24))
	var allowed := bool(party.inventoryManagementAllowed)
	party.call("setInventoryManagementAllowed", true)
	var guard := 0
	while party.inventory.size() < capacity and guard < 100:
		var item: Dictionary = generator.call("generateItem", {
			"itemType": "equipment",
			"rarity": "common",
			"zone": "anywhere",
		})
		if item.is_empty():
			break
		var result: Dictionary = party.call("addItems", [item])
		if !bool(result.get("success", false)) or (result.get("accepted", []) as Array).is_empty():
			push_warning("VerticalSliceQA: inventory fill stopped at %s." % str(result.get("reason", "no_acceptance")))
			break
		guard += 1
	party.call("setInventoryManagementAllowed", allowed)


func clear_inventory() -> void:
	var party = _singleton("Party")
	var snapshot: Dictionary = party.call("getInventorySnapshot")
	var allowed := bool(party.inventoryManagementAllowed)
	party.call("setInventoryManagementAllowed", true)
	for memberValue in snapshot.get("members", []):
		if !(memberValue is Dictionary):
			continue
		var memberKey := str(memberValue.get("key", ""))
		for entryValue in memberValue.get("belt", {}).get("entries", []):
			if entryValue is Dictionary:
				party.call("unreserveBeltItem", memberKey, str(entryValue.get("instanceId", "")))
	for itemValue in snapshot.get("items", []):
		if itemValue is Dictionary:
			party.call("dropItem", str(itemValue.get("instanceId", "")), int(itemValue.get("quantity", 0)))
	party.call("setInventoryManagementAllowed", allowed)


func return_to_main_menu() -> void:
	var manager := get_tree().root.get_node_or_null("SceneManager")
	if manager == null or !manager.has_method("change_scene"):
		push_warning("VerticalSliceQA: SceneManager is unavailable; cannot return to the main menu.")
		return
	manager.call("change_scene", "main_menu")


func _singleton(singletonName: String) -> Node:
	return get_tree().root.get_node_or_null(singletonName)
