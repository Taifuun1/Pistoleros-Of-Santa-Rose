extends Node

## Scene-run validation for Overworld event cadence, canonical Zone pools and
## explicit outcome dispatch. Requires the project autoloads (Overworld,
## Locations, OverworldEvents). Run as TestOverworldEvents.tscn.

const ResolverScript = preload("res://Events/EventOutcomeResolver.gd")
const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const ZoneCatalogScript = preload("res://Overworld/OverworldZoneCatalog.gd")
const EventsScriptPath := "res://Globals/OverworldEvents.gd"
const GENERIC_EVENT_FILE := "res://Data/Events/Overworld/GenericEvents.gd"
## Hard bound for the cadence search: the roll spacing is authored, so a real
## trigger lands well before this bound.
const CADENCE_ROLL_BOUND := 200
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
	_testCurrentCadenceAndSurfaceCharacterization()
	_testEnabledOutcomes()
	_testExpandedOutcomes()
	_testUnavailableOutcomes()


func _testCadenceWithInjectedRng() -> void:
	print("--- Event cadence with an injected RNG ---")
	Locations.resetForNewGame()
	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	var triggered := []
	var handle := func(eventId: String, _data: Dictionary): triggered.append(eventId)
	OverworldEvents.event_triggered.connect(handle)

	var firstDistance := _firstTriggerDistance(4242)
	var minimum: float = OverworldEvents.MINIMUM_DISTANCE_BEFORE_ROLLS
	var interval: float = OverworldEvents.DISTANCE_BETWEEN_ROLLS
	_check(firstDistance >= minimum, "a reachable event waits for the minimum distance (%.1f)" % firstDistance)
	var spacing := (firstDistance - minimum) / interval
	_check(abs(spacing - round(spacing)) < 0.001, "the trigger lands on a completed roll interval boundary")
	_check(triggered.size() == 1, "exactly one event fires before the session closes (%s)" % [triggered])
	_check(OverworldEvents.event_active, "a triggered event marks itself active")
	_check(OverworldEvents.distance_since_last_event == 0.0, "the trigger resets the distance counter")

	OverworldEvents.add_distance(500.0)
	_check(OverworldEvents.distance_since_last_event == 0.0 and OverworldEvents.event_active, "an active event blocks new triggers")
	OverworldEvents.on_event_closed()
	_check(!OverworldEvents.event_active, "closing the event releases the cadence lock")

	var secondDistance := _firstTriggerDistance(4242)
	_check(is_equal_approx(firstDistance, secondDistance), "the same injected seed triggers at the same distance (%.1f vs %.1f)" % [firstDistance, secondDistance])
	_check(triggered.size() == 2, "each fresh cadence run fires exactly once")

	var missSeed := _firstRollMissSeed()
	_check(missSeed > 0, "a deterministic seed exists whose first roll misses")
	OverworldEvents.resetEventState()
	OverworldEvents.rng = _seededRng(missSeed)
	OverworldEvents.add_distance(minimum - 1.0)
	_check(OverworldEvents.distance_since_last_event == minimum - 1.0 and !OverworldEvents.event_active, "a sub-minimum distance accumulates without rolling")
	OverworldEvents.add_distance(1.0)
	_check(is_equal_approx(OverworldEvents.distance_since_last_event, minimum) and !OverworldEvents.event_active, "the first completed minimum performs exactly one missed roll")
	OverworldEvents.add_distance(interval - 1.0)
	_check(is_equal_approx(OverworldEvents.distance_since_last_event, minimum + interval - 1.0) and !OverworldEvents.event_active, "no second roll occurs before the next completed interval")

	var sampleSeeds := 300
	var hits := 0
	for seedValue in range(1, sampleSeeds + 1):
		OverworldEvents.resetEventState()
		OverworldEvents.rng = _seededRng(seedValue)
		OverworldEvents.add_distance(minimum)
		if OverworldEvents.event_active:
			hits += 1
	var hitRate := float(hits) / float(sampleSeeds)
	_check(hits > 0 and hits < sampleSeeds, "seeded first-roll sampling produces both triggers and misses (%d/%d)" % [hits, sampleSeeds])
	_check(abs(hitRate - OverworldEvents.EVENT_CHANCE_PER_ROLL) < 0.08, "seeded sampling stays near the configured roll chance (%.3f)" % hitRate)

	OverworldEvents.resetEventState()
	OverworldEvents.rng = _seededRng(7)
	OverworldEvents.add_distance(0.4)
	_check(OverworldEvents.distance_since_last_event == 0.4 and !OverworldEvents.event_active, "a tiny On-Trail step accumulates without rolling")
	OverworldEvents.event_triggered.disconnect(handle)
	Locations.resetForNewGame()


func _firstTriggerDistance(value: int) -> float:
	OverworldEvents.resetEventState()
	OverworldEvents.rng = _seededRng(value)
	var distance: float = OverworldEvents.MINIMUM_DISTANCE_BEFORE_ROLLS
	OverworldEvents.add_distance(distance)
	if OverworldEvents.event_active:
		return distance
	for _index in range(1, CADENCE_ROLL_BOUND):
		OverworldEvents.add_distance(OverworldEvents.DISTANCE_BETWEEN_ROLLS)
		distance += OverworldEvents.DISTANCE_BETWEEN_ROLLS
		if OverworldEvents.event_active:
			return distance
	return -1.0


func _firstRollMissSeed() -> int:
	for seedValue in range(1, 100):
		OverworldEvents.resetEventState()
		OverworldEvents.rng = _seededRng(seedValue)
		OverworldEvents.add_distance(OverworldEvents.MINIMUM_DISTANCE_BEFORE_ROLLS)
		if !OverworldEvents.event_active:
			OverworldEvents.resetEventState()
			return seedValue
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


func _testCurrentCadenceAndSurfaceCharacterization() -> void:
	print("\n--- Events 5 cadence and catalog contract ---")
	var source := FileAccess.get_file_as_string(EventsScriptPath)
	_check(OverworldEvents.MINIMUM_DISTANCE_BEFORE_ROLLS > 0.0 and OverworldEvents.DISTANCE_BETWEEN_ROLLS > 0.0, "the distance cadence constants are positive")
	_check(OverworldEvents.EVENT_CHANCE_PER_ROLL > 0.0 and OverworldEvents.EVENT_CHANCE_PER_ROLL <= 1.0, "the roll chance is a positive probability")
	_check(source.contains("rng.randf() < EVENT_CHANCE_PER_ROLL"), "cadence consumes the local seeded RNG")
	_check(!source.contains("EVENT_CHANCE_PER_TICK") and !source.contains("MINIMUM_EVENT_DISTANCE"), "the old per-frame cadence knobs are removed")

	Locations.resetForNewGame()
	OverworldEvents.resetEventState()
	OverworldEvents.add_distance(10.0)
	_check(OverworldEvents.distance_since_last_event == 0.0 and !OverworldEvents.event_active, "Off-Trail movement neither accumulates nor triggers an event")
	var offTrailDistance: float = _firstTriggerDistance(4242)
	_check(offTrailDistance == -1.0 and OverworldEvents.distance_since_last_event == 0.0, "Off-Trail cadence stays inactive across the full roll bound")

	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	var onTrailDistance: float = _firstTriggerDistance(4242)
	print("EVENTS5 CADENCE: first trigger distance=%.1f" % onTrailDistance)
	_check(onTrailDistance > 0.0 and OverworldEvents.event_active, "an On-Trail event opens through the neutral session")
	_check(Events.isActive() and !Events.getView().is_empty(), "the active session exposes a readable view")
	OverworldEvents.on_event_closed()

	var generic: Dictionary = _loadEvents(GENERIC_EVENT_FILE)
	var zoneFiles: Dictionary = _zoneEventFiles()
	for zoneId in zoneFiles:
		var path := str(zoneFiles[zoneId])
		var pool: Dictionary = OverworldEvents.get_event_pool_for_zone(zoneId)
		var expectedSize := generic.size() + _loadEvents(path).size()
		_check(path.begins_with("res://Data/Events/Overworld/"), "Overworld Zone pool '%s' lives in the Overworld catalog namespace" % zoneId)
		_check(pool.size() == expectedSize, "pool '%s' merges generic and only its own Zone events" % zoneId)
		var canonicalPool: Dictionary = Events.catalog.getPool("overworld", zoneId)
		_check(canonicalPool.size() == expectedSize, "canonical pool '%s' retains the authored count" % zoneId)
	var locationPool: Dictionary = Events.catalog.getPool("location", "wild_west")
	_check(!locationPool.is_empty() and !locationPool.has("rattlesnake"), "Location catalog does not borrow Overworld events")
	_check(!OverworldEvents.has_method("get_location_event_pool_for_zone"), "Overworld cadence does not own a Location pool API")
	Locations.resetForNewGame()


func _testEnabledOutcomes() -> void:
	print("\n--- Every enabled production choice executes once ---")
	var catalog = ZoneCatalogScript.new()
	var resolver = ResolverScript.new()
	var launches := []
	var sceneTransitions := []
	Locations.resetForNewGame()
	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	OverworldEvents.rng = _seededRng(99)
	OverworldEvents.resetEventState()
	OverworldEvents.encounterLauncher = func(request): launches.append(request); return true
	OverworldEvents.sceneChanger = func(scene): sceneTransitions.append(scene.duplicate(true)); return { "success": true, "reason": "" }
	var enabled := 0
	var seen_kinds := {}
	var files := [GENERIC_EVENT_FILE]
	var zone_by_file := {}
	for zoneId in _zoneEventFiles():
		var path := str(_zoneEventFiles()[zoneId])
		files.append(path)
		zone_by_file[path] = zoneId
	for path in files:
		var zoneId := str(zone_by_file.get(path, "wild_west"))
		var events := _loadEvents(path)
		_fake.chunk = ZONE_CHUNKS.get(zoneId, Vector2i(8, 12))
		for eventId in events:
			var eventData: Dictionary = events[eventId]
			for stepIdValue in eventData.get("steps", {}):
				var step: Dictionary = eventData.steps[stepIdValue]
				for choice in step.get("choices", []):
					if !(choice is Dictionary) or !choice.has("outcome"):
						continue
					enabled += 1
					_seed_production_party()
					var validation: Dictionary = resolver.canResolve(choice, catalog)
					_check(validation.success, "choice '%s' in '%s' validates (%s)" % [choice.get("label", ""), eventId, validation.get("reason", "")])
					launches.clear()
					sceneTransitions.clear()
					var resolution: Dictionary = OverworldEvents.resolve_event_choice(eventId, eventData, choice)
					_check(resolution.success, "choice '%s' in '%s' resolves (%s)" % [choice.get("label", ""), eventId, resolution.get("reason", "")])
					var kind := str(validation.get("kind", ""))
					seen_kinds[kind] = true
					var outcomeValue = choice.get("outcome", {})
					var expectsEncounter := kind == "encounter"
					var expectsScene := kind == "scene"
					if kind == "sequence":
						expectsEncounter = _sequenceContainsKind(outcomeValue, "encounter")
						expectsScene = _sequenceContainsKind(outcomeValue, "scene")
					elif kind == "random":
						expectsEncounter = bool(resolution.get("launched", false))
						expectsScene = resolution.has("scene")
					if expectsEncounter:
						_check(launches.size() == 1, "one launch per enabled encounter choice")
						if launches.size() == 1:
							_check(launches[0].isValid() and launches[0].zoneId == zoneId, "the launched request keeps its canonical Zone: event=%s choice=%s expectedZone=%s requestZone=%s path=%s" % [eventId, str(choice.get("label", "")), zoneId, launches[0].zoneId, launches[0].encounterPath])
							_check(launches[0].source == "overworld_event", "the launched request keeps its source")
					else:
						_check(launches.is_empty(), "a non-encounter choice launches no Shootout")
					if expectsScene:
						_check(sceneTransitions.size() == 1, "one typed transition per enabled scene choice")
					else:
						_check(sceneTransitions.is_empty(), "a non-scene choice changes no scene")
	_check(enabled > 0, "at least one production outcome is enabled (%d)" % enabled)
	for kind in ["none", "encounter", "loot", "resource_loss", "modifier", "trade", "injury", "recover", "scene"]:
		_check(seen_kinds.has(kind), "production Overworld content exercises '%s'" % kind)
	OverworldEvents.encounterLauncher = Callable()
	OverworldEvents.sceneChanger = Callable()
	Locations.resetForNewGame()
	Party.resetForNewGame()


func _sequenceContainsKind(outcomeValue, kind: String) -> bool:
	if !(outcomeValue is Dictionary):
		return false
	var outcome: Dictionary = outcomeValue
	if str(outcome.get("kind", "")) == kind:
		return true
	if str(outcome.get("kind", "")) == "sequence":
		for childValue in outcome.get("outcomes", []):
			if _sequenceContainsKind(childValue, kind):
				return true
	return false


func _seed_production_party() -> void:
	Party.resetForNewGame()
	Party.setInventoryManagementAllowed(true)
	Party.inventory = []
	Party._nextInstanceNumber = 1
	Party.money = 25
	var item_catalog = ItemCatalogScript.new()
	for definitionId in ["pelt", "soil", "gold_nugget", "rock", "shovel"]:
		Party.addItems([item_catalog.makeStackable(definitionId, 1)])
	Party.applyEventTransaction({
		"money": 0, "items": [], "consume_resources": [],
		"modifiers": [{
			"definition_id": "shaken", "scope": "party", "member": "",
			"remaining_shootouts": 2, "source_id": "test:production_choice",
		}],
	})


func _testExpandedOutcomes() -> void:
	print("\n--- Loot, injury, recovery, quest, sequence and scene outcomes ---")
	_testEventLoot()
	_testEventInjuryAndRecovery()
	_testEventQuestAndScene()
	_testEventSequence()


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
	_check(!bool(overflowResult.get("success", true)) and str(overflowResult.get("reason", "")) == "insufficient_capacity", "a full inventory refuses the whole loot bundle")
	_check(int(Party.money) == 25 and Party.inventory == overflowBefore, "full-inventory refusal credits no money and changes no inventory")
	var popupSource := FileAccess.get_file_as_string("res://UI/Event/EventPopup.gd")
	_check(popupSource.contains("result_refused") and popupSource.contains("acknowledge"), "the shared popup presents refused and acknowledged held results")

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


func _testEventSequence() -> void:
	Party.resetForNewGame()
	Party.setInventoryManagementAllowed(true)
	Party.inventory = []
	Party._nextInstanceNumber = 1
	Party.money = 25
	Locations.resetForNewGame()
	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	Party.party["Walker Langley"]["injuryDamage"] = 0
	_fake.chunk = ZONE_CHUNKS["kipley_wilds"]
	var launches := []
	OverworldEvents.encounterLauncher = func(request): launches.append(request); return true
	var choice := {
		"id": "ambush_sequence",
		"outcome": {
			"kind": "sequence",
			"outcomes": [
				{ "kind": "injury", "amount": 2 },
				{ "kind": "loot", "money": 3 },
				{
					"kind": "encounter",
					"encounter": "res://Data/Shootout/Encounters/KipleyWildsOutlaw.gd",
					"zoneId": "kipley_wilds",
				},
			],
		},
	}
	var resolution: Dictionary = OverworldEvents.resolve_event_choice("Test Sequence", {}, choice)
	_check(
		bool(resolution.get("success", false)) and bool(resolution.get("launched", false)),
		"a direct sequence outcome resolves its trailing Shootout"
	)
	_check(
		(
			int(Party.party["Walker Langley"]["injuryDamage"]) == 2
			and Party.money == 28
			and launches.size() == 1
		),
		"the direct sequence applies loot, injury and exactly one Shootout"
	)
	_check(
		launches.size() == 1 and launches[0].isValid() and str(launches[0].source) == "overworld_event",
		"the direct sequence keeps a validated Overworld event request"
	)
	OverworldEvents.encounterLauncher = Callable()
	Locations.resetForNewGame()
	Party.resetForNewGame()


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
			var eventData: Dictionary = events[eventId]
			if eventData.has("choices"):
				legacy += 1
			for stepIdValue in eventData.get("steps", {}):
				var step: Dictionary = eventData.steps[stepIdValue]
				for choice in step.get("choices", []):
					if choice is Dictionary and !choice.has("outcome") and !choice.has("next_step"):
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
	var popupSource := FileAccess.get_file_as_string("res://UI/Event/EventPopup.gd")
	_check(popupSource.contains("eventsProvider.choose") and popupSource.contains("eventsProvider.acknowledge"), "the popup routes choices and acknowledgements through the Events service")
	_check(popupSource.contains("_setRefusal"), "the popup presents acknowledgement refusals")
	_check(popupSource.contains("_releasePresentation"), "the popup balances pause and music when the session closes")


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
	Events.resetForNewGame()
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
