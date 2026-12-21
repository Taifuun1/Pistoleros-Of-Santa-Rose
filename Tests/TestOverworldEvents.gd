extends Node

## Scene-run validation for Overworld event cadence, canonical Zone pools and
## explicit outcome dispatch. Requires the project autoloads (Overworld,
## Locations, OverworldEvents). Run as TestOverworldEvents.tscn.

const ResolverScript = preload("res://Overworld/OverworldEventOutcomeResolver.gd")
const ZoneCatalogScript = preload("res://Overworld/OverworldZoneCatalog.gd")
const EventsScriptPath := "res://Globals/OverworldEvents.gd"
const GENERIC_EVENT_FILE := "res://Data/Events/GenericEvents.gd"
## Hard bound for the cadence search: ~0.15% per tick means a real trigger lands
## long before this, so reaching the bound is a failure rather than a bad seed.
const CADENCE_TICK_BOUND := 50000
## Representative chunk per canonical Zone (matches the ZoneData bands).
const ZONE_CHUNKS := {
	"kipley_wilds": Vector2i(5, 15),
	"cassidy_hills": Vector2i(0, 13),
	"oakley_peak": Vector2i(0, 0),
	"wild_west": Vector2i(0, 8),
	"urie_prairie": Vector2i(9, 0),
	"tillhill_marsh": Vector2i(9, 20),
}


## Minimal Overworld stand-in so cadence and Zone resolution never depend on a
## live Overworld scene.
class FakeOverworld:
	extends Node

	var chunk := Vector2i(8, 12)

	func _init() -> void:
		var actors := Node.new()
		actors.name = "Actors"
		add_child(actors)
		var player := Node2D.new()
		player.name = "PlayerOverworldActor"
		actors.add_child(player)

	func local_to_map(_position: Vector2) -> Vector2i:
		return chunk


var failures := 0
var _fake = null


func _ready() -> void:
	_fake = FakeOverworld.new()
	add_child(_fake)
	OverworldEvents.overworldProvider = _fake
	await _run()
	_cleanup()
	await get_tree().process_frame
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _run() -> void:
	_testCadenceWithInjectedRng()
	_testZonePoolMapping()
	_testEnabledOutcomes()
	_testExpandedOutcomes()
	_testUnavailableOutcomes()


func _testCadenceWithInjectedRng() -> void:
	print("--- Event cadence with an injected RNG ---")
	var triggered := []
	var handle := func(eventId: String, _data: Dictionary): triggered.append(eventId)
	OverworldEvents.event_triggered.connect(handle)

	var firstTick := _firstTriggerTick(4242)
	_check(firstTick > 0, "a reachable event fires within the cadence bound (tick %d)" % firstTick)
	_check(triggered.size() == 1, "exactly one event fires before the popup closes (%s)" % [triggered])
	_check(OverworldEvents.event_active, "a triggered event marks itself active")
	_check(OverworldEvents.distance_since_last_event == 0.0, "the trigger resets the distance counter")

	# An active event blocks every new roll until the popup closes.
	OverworldEvents.add_distance(500.0)
	_check(OverworldEvents.distance_since_last_event == 0.0 and OverworldEvents.event_active, "an active event blocks new triggers")
	OverworldEvents.on_event_closed()
	_check(!OverworldEvents.event_active, "closing the event releases the cadence lock")

	var secondTick := _firstTriggerTick(4242)
	_check(firstTick == secondTick, "the same injected seed fires on the same tick (%d vs %d)" % [firstTick, secondTick])
	_check(triggered.size() == 2, "each fresh cadence run fires exactly once")

	# Sub-minimum steps accumulate without consuming RNG.
	OverworldEvents.resetEventState()
	OverworldEvents.rng = _seededRng(7)
	OverworldEvents.add_distance(0.4)
	_check(OverworldEvents.distance_since_last_event == 0.4 and !OverworldEvents.event_active, "a sub-minimum step accumulates without rolling")
	OverworldEvents.event_triggered.disconnect(handle)


func _firstTriggerTick(value: int) -> int:
	OverworldEvents.resetEventState()
	OverworldEvents.rng = _seededRng(value)
	for tick in range(1, CADENCE_TICK_BOUND + 1):
		OverworldEvents.add_distance(1.0)
		if OverworldEvents.event_active:
			return tick
	return -1


func _seededRng(value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = value
	return rng


func _testZonePoolMapping() -> void:
	print("\n--- Canonical Zone pools map exactly ---")
	var catalog = ZoneCatalogScript.new()
	var zoneFiles: Dictionary = _zoneEventFiles()
	var generic := _loadEvents(GENERIC_EVENT_FILE)
	var authoredByZone := {}
	for zoneId in zoneFiles:
		authoredByZone[zoneId] = _loadEvents(zoneFiles[zoneId]).keys()
	_check(catalog.zoneIds().size() == 6, "the catalog declares the six canonical Zones")
	for zoneId in catalog.zoneIds():
		var pool: Dictionary = OverworldEvents.get_event_pool_for_zone(zoneId)
		for genericId in generic:
			_check(pool.has(genericId), "Zone '%s' merges generic event '%s'" % [zoneId, genericId])
		if zoneFiles.has(zoneId):
			for eventId in authoredByZone[zoneId]:
				_check(pool.has(eventId), "Zone '%s' includes its authored event '%s'" % [zoneId, eventId])
	for zoneId in catalog.zoneIds():
		var pool: Dictionary = OverworldEvents.get_event_pool_for_zone(zoneId)
		for otherZone in authoredByZone:
			if otherZone == zoneId:
				continue
			for eventId in authoredByZone[otherZone]:
				_check(!pool.has(eventId), "Zone '%s' never receives '%s' from '%s'" % [zoneId, eventId, otherZone])


func _testEnabledOutcomes() -> void:
	print("\n--- Every enabled outcome executes once ---")
	var catalog = ZoneCatalogScript.new()
	var resolver = ResolverScript.new()
	var launches := []
	var sceneTransitions := []
	Party.resetForNewGame()
	Party.setInventoryManagementAllowed(true)
	Party.inventory = []
	Party._nextInstanceNumber = 1
	Party.money = 0
	Locations.resetForNewGame()
	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	OverworldEvents.rng = _seededRng(99)
	OverworldEvents.resetEventState()
	OverworldEvents.encounterLauncher = func(request): launches.append(request); return true
	OverworldEvents.sceneChanger = func(scene): sceneTransitions.append(scene.duplicate(true)); return { "success": true, "reason": "" }
	var enabled := 0
	for zoneId in _zoneEventFiles():
		var events := _loadEvents(_zoneEventFiles()[zoneId])
		_fake.chunk = ZONE_CHUNKS.get(zoneId, Vector2i(8, 12))
		for eventId in events:
			var eventData: Dictionary = events[eventId]
			for choice in eventData.get("choices", []):
				if !(choice is Dictionary) or !choice.has("outcome"):
					continue
				enabled += 1
				var validation: Dictionary = resolver.canResolve(choice, catalog)
				_check(validation.success, "choice '%s' in '%s' validates (%s)" % [choice.get("label", ""), eventId, validation.get("reason", "")])
				launches.clear()
				sceneTransitions.clear()
				var resolution: Dictionary = OverworldEvents.resolve_event_choice(eventId, eventData, choice)
				_check(resolution.success, "choice '%s' in '%s' resolves (%s)" % [choice.get("label", ""), eventId, resolution.get("reason", "")])
				var kind := str(validation.get("kind", ""))
				if kind == "encounter":
					_check(launches.size() == 1, "one launch per enabled encounter choice")
					if launches.size() == 1:
						_check(launches[0].isValid() and launches[0].zoneId == zoneId, "the launched request keeps its canonical Zone")
						_check(launches[0].source == "overworld_event", "the launched request keeps its source")
				else:
					_check(launches.is_empty(), "a non-encounter choice launches no Shootout")
				if kind == "scene":
					_check(sceneTransitions.size() == 1, "one typed transition per enabled scene choice")
				else:
					_check(sceneTransitions.is_empty(), "a non-scene choice changes no scene")
	_check(enabled > 0, "at least one production outcome is enabled (%d)" % enabled)
	OverworldEvents.encounterLauncher = Callable()
	OverworldEvents.sceneChanger = Callable()
	Locations.resetForNewGame()
	Party.resetForNewGame()


func _testExpandedOutcomes() -> void:
	print("\n--- Loot, injury, recovery, quest and scene outcomes ---")
	_testEventLoot()
	_testEventInjuryAndRecovery()
	_testEventQuestAndScene()


func _testEventLoot() -> void:
	Party.resetForNewGame()
	Party.setInventoryManagementAllowed(true)
	Party.inventory = []
	Party._nextInstanceNumber = 1
	Party.money = 25
	Locations.resetForNewGame()
	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	_fake.chunk = ZONE_CHUNKS["wild_west"]
	OverworldEvents.rng = _seededRng(11)
	OverworldEvents.resetEventState()
	var lootChoice := {
		"label": "Search",
		"result": "test_loot",
		"outcome": {
			"kind": "loot", "money": 10,
			"items": [
				{ "kind": "item", "definition_id": "paregoric", "quantity": 2 },
				{ "kind": "resource", "definition_id": "gold_nugget", "quantity": 1 },
			],
		},
	}
	var loot: Dictionary = OverworldEvents.resolve_event_choice("Test Loot", {}, lootChoice)
	_check(bool(loot.get("success", false)) and int(loot.get("money", 0)) == 10, "an On-Trail loot outcome resolves its money")
	_check(int(Party.money) == 35 and Party.inventory.size() == 2, "loot money and item stacks land in Party")
	_check((loot.get("overflow", []) as Array).is_empty(), "a fitting loot bundle reports no overflow")

	Party.inventory = []
	Party._nextInstanceNumber = 1
	Party.money = 25
	for index in 24:
		Party.inventory.append({
			"instanceId": "filler_%d" % index, "definitionId": "frontier_cache_map",
			"itemType": "map", "quantity": 1,
		})
	var overflowBefore: Array = Party.inventory.duplicate(true)
	var overflowChoice := {
		"label": "Search",
		"result": "test_overflow",
		"outcome": { "kind": "loot", "money": 5, "items": [{ "kind": "item", "definition_id": "paregoric", "quantity": 1 }] },
	}
	var overflowResult: Dictionary = OverworldEvents.resolve_event_choice("Test Overflow", {}, overflowChoice)
	_check(bool(overflowResult.get("success", false)), "a full inventory still resolves the loot choice")
	_check(int(Party.money) == 30 and Party.inventory == overflowBefore, "full-inventory loot credits money only and keeps the inventory")
	_check((overflowResult.get("overflow", []) as Array).size() == 1, "overflow is returned explicitly for presentation")
	var popupSource := FileAccess.get_file_as_string("res://UI/OverworldEvent/OverworldEventPopup.gd")
	_check(popupSource.contains("overflow") and popupSource.contains("Inventory full"), "the event popup presents overflow explicitly")

	Locations.resetForNewGame()
	var offTrailInventory: Array = Party.inventory.duplicate(true)
	var offTrailMoney: int = int(Party.money)
	var offTrail: Dictionary = OverworldEvents.resolve_event_choice("Test Loot", {}, lootChoice)
	_check(!bool(offTrail.get("success", true)) and str(offTrail.get("reason", "")) == "off_trail", "Off-Trail loot is refused")
	_check(Party.inventory == offTrailInventory and int(Party.money) == offTrailMoney, "the Off-Trail loot refusal changes nothing")


func _testEventInjuryAndRecovery() -> void:
	Party.resetForNewGame()
	Party.setInventoryManagementAllowed(true)
	Locations.resetForNewGame()
	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	Party.party["Walker Langley"]["injuryDamage"] = 0
	var injuryChoice := { "kind": "injury", "amount": 4 }
	var injury: Dictionary = OverworldEvents.resolve_event_choice("Test Injury", {}, { "outcome": injuryChoice })
	_check(bool(injury.get("success", false)) and int(Party.party["Walker Langley"].injuryDamage) == 4, "an On-Trail injury outcome adds canonical injury damage")
	var memberInjury := { "kind": "injury", "amount": 2, "member": "Walker Langley" }
	var targeted: Dictionary = OverworldEvents.resolve_event_choice("Test Injury", {}, { "outcome": memberInjury })
	_check(bool(targeted.get("success", false)) and int(Party.party["Walker Langley"].injuryDamage) == 6, "a targeted injury outcome applies to the named member")
	var unknownMember: Dictionary = OverworldEvents.resolve_event_choice("Test Injury", {}, { "outcome": { "kind": "injury", "amount": 1, "member": "Nobody" } })
	_check(!bool(unknownMember.get("success", true)) and str(unknownMember.get("reason", "")) == "unknown_member", "an unknown injury target is rejected")
	Locations.resetForNewGame()
	var offTrailInjury: Dictionary = OverworldEvents.resolve_event_choice("Test Injury", {}, { "outcome": injuryChoice })
	_check(!bool(offTrailInjury.get("success", true)) and str(offTrailInjury.get("reason", "")) == "off_trail", "an Off-Trail injury outcome is refused")
	_check(int(Party.party["Walker Langley"].injuryDamage) == 6, "the Off-Trail injury refusal changes no member")
	var recoverChoice := { "kind": "recover", "amount": 4, "member": "Walker Langley" }
	var recovered: Dictionary = OverworldEvents.resolve_event_choice("Test Recover", {}, { "outcome": recoverChoice })
	_check(bool(recovered.get("success", false)) and int(Party.party["Walker Langley"].injuryDamage) == 2, "a recovery outcome reduces canonical injury damage")
	var invalidRecover := ResolverScript.new().canResolve({ "outcome": { "kind": "recover", "amount": 0 } }, ZoneCatalogScript.new())
	_check(!bool(invalidRecover.get("success", true)), "a non-positive recovery amount fails validation")


func _testEventQuestAndScene() -> void:
	var catalog = ZoneCatalogScript.new()
	var resolver = ResolverScript.new()
	var productionCatalog = load("res://Data/Quests/QuestCatalog.tres")
	Quests.loadCatalog(productionCatalog)
	Quests.resetForNewGame()
	var startChoice := { "kind": "quest", "action": "start", "quest_id": "pistoleros_regroup" }
	var started: Dictionary = OverworldEvents.resolve_event_choice("Test Quest", {}, { "outcome": startChoice })
	_check(bool(started.get("success", false)) and Quests.isQuestKnown("pistoleros_regroup"), "a quest start outcome routes through Quests")
	var duplicateStart: Dictionary = OverworldEvents.resolve_event_choice("Test Quest", {}, { "outcome": startChoice })
	_check(!bool(duplicateStart.get("success", true)) and str(duplicateStart.get("reason", "")) == "quest_unavailable", "a duplicate quest start is refused")
	var completeChoice := { "kind": "quest", "action": "complete_objective", "quest_id": "pistoleros_regroup", "objective_id": "find_gwyneth" }
	var completed: Dictionary = OverworldEvents.resolve_event_choice("Test Quest", {}, { "outcome": completeChoice })
	_check(bool(completed.get("success", false)) and Quests.isObjectiveCompleted("pistoleros_regroup", "find_gwyneth"), "a quest objective outcome routes through Quests")
	var unknownQuest: Dictionary = OverworldEvents.resolve_event_choice("Test Quest", {}, { "outcome": { "kind": "quest", "action": "start", "quest_id": "missing_quest" } })
	_check(!bool(unknownQuest.get("success", true)) and str(unknownQuest.get("reason", "")) == "quest_unavailable", "an unavailable quest outcome is refused")
	_check(!bool(resolver.canResolve({ "outcome": { "kind": "quest", "action": "complete_objective", "quest_id": "bank_robbery" } }, catalog).success), "quest outcome validation requires an objective id")
	Quests.resetForNewGame()

	var changed := []
	OverworldEvents.sceneChanger = func(scene): changed.append(scene.duplicate(true)); return { "success": true, "reason": "" }
	Locations.resetForNewGame()
	var townScene := {
		"kind": "scene", "sceneKey": "pregenerated_location", "location": "Lazysprings",
		"isTown": true, "playerPosition": Vector2i(320, 320),
	}
	var townResult: Dictionary = OverworldEvents.resolve_event_choice("Test Scene", {}, { "outcome": townScene })
	_check(bool(townResult.get("success", false)) and changed.size() == 1 and str(changed[0].get("location", "")) == "Lazysprings", "a town scene outcome resolves Off Trail")
	var nonTownScene := {
		"kind": "scene", "sceneKey": "pregenerated_location", "location": "Clearwater Grove",
		"isTown": false, "playerPosition": Vector2i(10, 10),
	}
	var blocked: Dictionary = OverworldEvents.resolve_event_choice("Test Scene", {}, { "outcome": nonTownScene })
	_check(!bool(blocked.get("success", true)) and str(blocked.get("reason", "")) == "off_trail" and changed.size() == 1, "a non-town scene outcome is rejected Off Trail")
	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	var allowed: Dictionary = OverworldEvents.resolve_event_choice("Test Scene", {}, { "outcome": nonTownScene })
	_check(bool(allowed.get("success", false)) and changed.size() == 2 and str(changed[1].get("location", "")) == "Clearwater Grove", "an On-Trail non-town scene outcome resolves")
	_check(!bool(resolver.canResolve({ "outcome": { "kind": "scene", "sceneKey": "shootout" } }, catalog).success), "an unsupported scene outcome key fails validation")
	OverworldEvents.sceneChanger = Callable()
	Locations.resetForNewGame()


func _testUnavailableOutcomes() -> void:
	print("\n--- Legacy choices are migrated; malformed outcomes stay unavailable ---")
	var catalog = ZoneCatalogScript.new()
	var resolver = ResolverScript.new()
	var files := [GENERIC_EVENT_FILE]
	for zoneId in _zoneEventFiles():
		files.append(_zoneEventFiles()[zoneId])
	var legacy := 0
	for filePath in files:
		var events := _loadEvents(filePath)
		for eventId in events:
			for choice in events[eventId].get("choices", []):
				if choice is Dictionary and !choice.has("outcome"):
					legacy += 1
	_check(legacy == 0, "no legacy result-only choices remain authored (%d)" % legacy)
	var syntheticLegacy := resolver.canResolve({ "label": "Legacy", "result": "old_style" }, catalog)
	_check(!syntheticLegacy.success and str(syntheticLegacy.get("reason", "")) == "missing_outcome", "a result-only choice without an outcome is still unavailable")
	var malformedOutcomes := [
		{ "kind": "bogus" },
		{ "kind": "loot" },
		{ "kind": "loot", "money": 0, "items": [] },
		{ "kind": "loot", "money": 5, "items": [{ "kind": "item", "definition_id": "missing_item", "quantity": 1 }] },
		{ "kind": "injury", "amount": 0 },
		{ "kind": "recover", "amount": -1 },
		{ "kind": "quest", "action": "complete_objective", "quest_id": "bank_robbery" },
		{ "kind": "scene", "sceneKey": "shootout" },
		{ "kind": "scene", "sceneKey": "pregenerated_location", "location": "", "isTown": true, "playerPosition": Vector2i.ZERO },
	]
	for outcome in malformedOutcomes:
		_check(!resolver.canResolve({ "outcome": outcome }, catalog).success, "malformed outcome %s is unavailable" % [outcome])
	_check(!resolver.canResolve({}, catalog).success, "a choice without an outcome is unavailable")
	_check(resolver.canResolve({ "outcome": { "kind": "none" } }, catalog).success, "the explicit flavor outcome stays available")
	_check(resolver.canResolve({ "outcome": { "kind": "text" } }, catalog).success, "the text flavor alias is accepted")
	_check(resolver.canResolve({ "outcome": { "kind": "recover", "amount": 2 } }, catalog).success, "a recovery outcome validates")

	# The popup must route through the shared dispatcher, never an actor no-op.
	var popupSource := FileAccess.get_file_as_string("res://UI/OverworldEvent/OverworldEventPopup.gd")
	_check(popupSource.contains("can_resolve_choice") and popupSource.contains("resolve_event_choice"), "the popup routes choices through the shared dispatcher")
	_check(popupSource.contains("on_event_closed"), "the popup releases the cadence lock when it closes")
	_check(popupSource.contains("_show_overflow_result"), "the popup shows loot overflow before continuing")


func _zoneEventFiles() -> Dictionary:
	return load(EventsScriptPath).ZONE_EVENT_FILES


func _loadEvents(path: String) -> Dictionary:
	var script = load(path)
	if script == null:
		return {}
	var holder = script.new()
	if holder == null:
		return {}
	var events = holder.get("events") if ("events" in holder) else null
	if holder is Node:
		holder.free()
	return events.duplicate(true) if events is Dictionary else {}


func _cleanup() -> void:
	OverworldEvents.encounterLauncher = Callable()
	OverworldEvents.sceneChanger = Callable()
	OverworldEvents.overworldProvider = null
	OverworldEvents.resetEventState()
	Locations.resetForNewGame()
	Quests.resetForNewGame()
	Party.resetForNewGame()
	if _fake != null and is_instance_valid(_fake):
		_fake.queue_free()
	_fake = null
	if Overworld._coordinates != null:
		Overworld._coordinates.dispose()
		Overworld._coordinates = null


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
