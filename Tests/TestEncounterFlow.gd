extends Node

## Scene-run validation for the encounter request/launch/return router: typed
## requests, deterministic pool selection, canonical Zone event dispatch, real
## Overworld → Shootout → same-position return, one-shot cleanup, failed-origin
## retry and a Location-ambush return.
## Run as TestEncounterFlow.tscn.

const SceneManagerScene = preload("res://Nodes/Scene Manager/SceneManager.tscn")
const RequestScript = preload("res://Shootout/EncounterRequest.gd")
const PoolScript = preload("res://Data/Shootout/EncounterPoolData.gd")
const ResolverScript = preload("res://Events/EventOutcomeResolver.gd")
const WildWestEventsScript = preload("res://Data/Events/Overworld/WildWestEvents.gd")
const KipleyWildsEventsScript = preload("res://Data/Events/Overworld/KipleyWildsEvents.gd")
const ZoneCatalogScript = preload("res://Overworld/OverworldZoneCatalog.gd")
const CoordinatesScript = preload("res://Overworld/OverworldCoordinates.gd")
const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const EquipmentDataScript = preload("res://Data/Items/EquipmentData.gd")
const WeaponDataScript = preload("res://Data/Items/WeaponData.gd")
const ItemGenerationScript = preload("res://Globals/ItemGeneration.gd")
const SceneReferencesScript = preload("res://Globals/SceneReferences.gd")
const BuilderScript = preload("res://Location/Location Generation/LocationEncounterRequestBuilder.gd")
const SessionScript = preload("res://Location/Location Generation/GeneratedLocationSession.gd")

const WILD_WEST_RAIDERS := "res://Data/Shootout/Encounters/WildWestRaiders.gd"
const WILD_WEST_RAIDER_CAMP := "res://Data/Shootout/Encounters/WildWestRaiderCamp.gd"
const LITTLEHILL_APPROACH := "res://Data/Shootout/Encounters/LittlehillApproach.gd"
const KIPLEY_WILDS_PATROL := "res://Data/Shootout/Encounters/KipleyWildsPatrol.gd"
const KIPLEY_WILDS_WAYLAY := "res://Data/Shootout/Encounters/KipleyWildsWaylay.gd"
const KIPLEY_WILDS_STANDOFF := "res://Data/Shootout/Encounters/KipleyWildsStandoff.gd"
const KIPLEY_WILDS_OUTLAW := "res://Data/Shootout/Encounters/KipleyWildsOutlaw.gd"
const KIPLEY_WILDS_ZONE := "kipley_wilds"
const CASSIDY_HILLS_PATROL := "res://Data/Shootout/Encounters/CassidyHillsPatrol.gd"
const CASSIDY_HILLS_WAYLAY := "res://Data/Shootout/Encounters/CassidyHillsWaylay.gd"
const CASSIDY_HILLS_STANDOFF := "res://Data/Shootout/Encounters/CassidyHillsStandoff.gd"
const CASSIDY_HILLS_ZONE := "cassidy_hills"
const CASSIDY_HILLS_EVENTS := "res://Data/Events/Overworld/CassidyHillsEvents.gd"
const OAKLEY_PATROL := "res://Data/Shootout/Encounters/OakleyPeakPatrol.gd"
const OAKLEY_WAYLAY := "res://Data/Shootout/Encounters/OakleyPeakWaylay.gd"
const OAKLEY_STANDOFF := "res://Data/Shootout/Encounters/OakleyPeakStandoff.gd"
const OAKLEY_ZONE := "oakley_peak"
const OAKLEY_EVENTS := "res://Data/Events/Overworld/OakleyPeakEvents.gd"
const URIE_PATROL := "res://Data/Shootout/Encounters/UriePrairiePatrol.gd"
const URIE_WAYLAY := "res://Data/Shootout/Encounters/UriePrairieWaylay.gd"
const URIE_STANDOFF := "res://Data/Shootout/Encounters/UriePrairieStandoff.gd"
const URIE_ZONE := "urie_prairie"
const URIE_EVENTS := "res://Data/Events/Overworld/UriePrairieEvents.gd"
const TILLHILL_PATROL := "res://Data/Shootout/Encounters/TillhillMarshPatrol.gd"
const TILLHILL_WAYLAY := "res://Data/Shootout/Encounters/TillhillMarshWaylay.gd"
const TILLHILL_STANDOFF := "res://Data/Shootout/Encounters/TillhillMarshStandoff.gd"
const TILLHILL_ZONE := "tillhill_marsh"
const TILLHILL_EVENTS := "res://Data/Events/Overworld/TillhillMarshEvents.gd"
const BOSS_ENCOUNTER := "res://Data/Shootout/Encounters/WyattGarrettShowdown.gd"
const PRODUCTION_QUEST_CATALOG := "res://Data/Quests/QuestCatalog.tres"
const QUEST_ID := "pistoleros_regroup"

var failures := 0
var sceneManager: Node


func _ready() -> void:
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
	_testRequestValidation()
	_testDirectLocationChunkBuilder()
	_testPoolSelection()
	_testEventOutcomeDispatch()
	_prepareSelectedFormation()
	await _testKipleyWildsRoute()
	await _testCassidyHillsRoute()
	await _testOakleyPeakRoute()
	await _testUriePrairieRoute()
	await _testTillhillMarshRoute()
	await _testBossRoute()
	await _testSceneRouter()
	await _testEventPopupEncounterReturn()
	await _testFailedReturnQuestResultOnce()
	await _testLocationAmbushRoute()
	await _testQuestEncounterProgression()


func _testRequestValidation() -> void:
	print("--- Encounter request validation ---")
	var validOptions := {
		"encounterPath": WILD_WEST_RAIDERS,
		"zoneId": "wild_west",
		"source": "overworld_event",
		"sourceId": "fight_cache_raiders",
		"origin": { "sceneKey": "overworld" },
		"progression": { "band": "early" },
		"trailState": Locations.exportState(),
		"seed": 7,
	}
	var catalog = ZoneCatalogScript.new()
	var request = RequestScript.make(validOptions, catalog, Locations)
	_check(request.isValid(), "a complete request validates")
	_check(request.reason() == "", "a valid request has no failure reason")
	var locationEventOptions = validOptions.duplicate(true)
	locationEventOptions.source = "location_event"
	_check(RequestScript.make(locationEventOptions, catalog, Locations).isValid(), "a generated-Location event source validates")
	var locationChunkOptions = validOptions.duplicate(true)
	locationChunkOptions.source = "location_chunk"
	locationChunkOptions.sourceId = "Event Test Grove:1,0:direct_shootout"
	_check(RequestScript.make(locationChunkOptions, catalog, Locations).isValid(), "a generated-Location direct chunk source validates")
	var dictionary: Dictionary = request.toDictionary()
	_check(dictionary.encounterPath == WILD_WEST_RAIDERS and dictionary.zoneId == "wild_west", "the snapshot keeps the encounter and Zone")
	_check(dictionary.source == "overworld_event" and dictionary.seed == 7, "the snapshot keeps source and seed")

	var badPath = validOptions.duplicate(true)
	badPath.encounterPath = "res://Data/Shootout/Encounters/DoesNotExist.gd"
	_check(RequestScript.make(badPath, catalog, Locations).reason() == "invalid_encounter", "a missing encounter is rejected")

	var noData = validOptions.duplicate(true)
	noData.encounterPath = "res://Tests/TestTrailState.gd"
	_check(RequestScript.make(noData, catalog, Locations).reason() == "missing_encounter_data", "a script without data is rejected")

	var badZone = validOptions.duplicate(true)
	badZone.zoneId = "not_a_zone"
	_check(RequestScript.make(badZone, catalog, Locations).reason() == "invalid_zone", "a non-canonical Zone is rejected")

	var badSource = validOptions.duplicate(true)
	badSource.source = "telepathy"
	_check(RequestScript.make(badSource, catalog, Locations).reason() == "invalid_source", "an unknown source is rejected")

	var badTrail = validOptions.duplicate(true)
	badTrail.trailState = { "onTrail": "yes", "trailDepartureId": 0, "lastTownId": "" }
	_check(RequestScript.make(badTrail, catalog, Locations).reason() == "invalid_trail_state", "a malformed Trail snapshot is rejected")

	var badSeed = validOptions.duplicate(true)
	badSeed.seed = -2
	_check(RequestScript.make(badSeed, catalog, Locations).reason() == "invalid_seed", "a negative seed is rejected")

	var noTrail = validOptions.duplicate(true)
	noTrail.erase("trailState")
	_check(RequestScript.make(noTrail, catalog, Locations).isValid(), "the Locations snapshot is captured when omitted")


func _testDirectLocationChunkBuilder() -> void:
	print("\n--- Direct location_chunk request builder ---")
	var catalog = ZoneCatalogScript.new()
	var pools = PoolScript.new()
	_check(pools.loadProductionPools().is_empty(), "production encounter pools load for direct selection")
	var session = SessionScript.create("Builder Test", "ClearwaterGrove", "Clearwater Grove", Vector2i(32, 64))
	session.instanceId = "static:builder_test"
	session.sessionSeed = 424242
	session.setLayout([Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)])
	var origin := { "sceneKey": "wfc_location", "location": "Builder Test", "currentChunk": Vector2i(1, 0) }
	var sourceId := "Builder Test:1,0:direct_shootout"
	var built: Dictionary = BuilderScript.build(session, Vector2i(1, 0), "wild_west", sourceId, origin, pools, catalog, Locations)
	_check(bool(built.get("success", false)) and built.request is RequestScript and built.request.isValid(), "the builder returns a validated canonical request")
	if bool(built.get("success", false)):
		var request = built.request
		_check(request.source == "location_chunk", "the request uses the direct location_chunk source")
		_check(request.zoneId == "wild_west" and request.sourceId == sourceId, "the request keeps the Zone and exact source id")
		_check(request.encounterPath in [WILD_WEST_RAIDERS, WILD_WEST_RAIDER_CAMP], "the request selects from the canonical Zone pool")
		_check(request.seedValue >= 0, "the request carries a nonnegative combat seed")
		_check(str(request.origin.get("sceneKey", "")) == "wfc_location", "the request keeps the captured Location origin")
	var replay: Dictionary = BuilderScript.build(session, Vector2i(1, 0), "wild_west", sourceId, origin, pools, catalog, Locations)
	_check(bool(replay.get("success", false)) and replay.request.encounterPath == built.request.encounterPath and replay.request.seedValue == built.request.seedValue, "the same session/chunk rebuilds the same direct encounter")
	var invalidChunk: Dictionary = BuilderScript.build(session, Vector2i(9, 9), "wild_west", sourceId, origin, pools, catalog, Locations)
	_check(!bool(invalidChunk.get("success", true)) and str(invalidChunk.get("reason", "")) == "invalid_chunk", "a chunk outside the session layout is rejected")
	var invalidZone: Dictionary = BuilderScript.build(session, Vector2i(1, 0), "nowhere", sourceId, origin, pools, catalog, Locations)
	_check(!bool(invalidZone.get("success", true)) and str(invalidZone.get("reason", "")) == "invalid_zone", "a non-canonical Zone is rejected")
	var missingContent: Dictionary = BuilderScript.build(session, Vector2i(1, 0), "wild_west", sourceId, origin, PoolScript.new(), catalog, Locations)
	_check(!bool(missingContent.get("success", true)) and str(missingContent.get("reason", "")) == "no_pool", "missing direct encounter content propagates as a content error")


func _testPoolSelection() -> void:
	print("\n--- Deterministic Wild West pool selection ---")
	var pools = PoolScript.new()
	_check(pools.loadProductionPools().is_empty(), "production pools load without errors")
	_check(pools.hasZone("wild_west"), "the Wild West pool is authored")
	var catalog = ZoneCatalogScript.new()

	var firstRng := RandomNumberGenerator.new()
	firstRng.seed = 12345
	var secondRng := RandomNumberGenerator.new()
	secondRng.seed = 12345
	var first: Dictionary = pools.selectEncounter("wild_west", firstRng, catalog)
	var second: Dictionary = pools.selectEncounter("wild_west", secondRng, catalog)
	_check(first.success and second.success, "valid pools select an encounter")
	_check(first.encounterPath == second.encounterPath, "the same seed selects the same encounter")
	_check(first.encounterPath in [WILD_WEST_RAIDERS, WILD_WEST_RAIDER_CAMP], "selection returns an authored Wild West encounter")

	var seen := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 999
	for index in 40:
		var selected: Dictionary = pools.selectEncounter("wild_west", rng, catalog)
		_check(selected.success, "random selection %d succeeds" % index)
		seen[selected.encounterPath] = true
	_check(seen.size() == 2, "both weighted Wild West encounters can be selected")

	var emptyPools = PoolScript.new()
	_check(emptyPools.selectEncounter("tillhill_marsh", rng, catalog).reason == "no_pool", "a Zone with no authored pool fails closed")
	_check(pools.selectEncounter("not_a_zone", rng, catalog).reason == "invalid_zone", "a non-canonical Zone fails closed")
	_check(pools.selectEncounter("wild_west", null, catalog).reason == "invalid_rng", "selection requires an injected RNG")

	print("\n--- Deterministic Kipley Wilds pool selection ---")
	_check(pools.hasZone(KIPLEY_WILDS_ZONE), "the Kipley Wilds pool is authored")
	var kipleyWildsFirst: Dictionary = pools.selectEncounter(KIPLEY_WILDS_ZONE, _seededRng(12345), catalog)
	var kipleyWildsSecond: Dictionary = pools.selectEncounter(KIPLEY_WILDS_ZONE, _seededRng(12345), catalog)
	_check(kipleyWildsFirst.success and kipleyWildsSecond.success, "valid Kipley Wilds pools select an encounter")
	_check(kipleyWildsFirst.encounterPath == kipleyWildsSecond.encounterPath, "the same seed selects the same Kipley Wilds encounter")
	_check(kipleyWildsFirst.encounterPath in [KIPLEY_WILDS_PATROL, KIPLEY_WILDS_WAYLAY, KIPLEY_WILDS_STANDOFF], "selection returns an authored Kipley Wilds encounter")
	var kipleyWildsSeen := {}
	var kipleyWildsRng := _seededRng(999)
	for index in 90:
		var kipleyWildsSelected: Dictionary = pools.selectEncounter(KIPLEY_WILDS_ZONE, kipleyWildsRng, catalog)
		_check(kipleyWildsSelected.success, "pines random selection %d succeeds" % index)
		kipleyWildsSeen[kipleyWildsSelected.encounterPath] = true
	_check(kipleyWildsSeen.size() == 3, "all three weighted Kipley Wilds encounters can be selected, got %s" % [kipleyWildsSeen])

	print("\n--- Deterministic Cassidy Hills pool selection ---")
	_check(pools.hasZone(CASSIDY_HILLS_ZONE), "the Cassidy Hills pool is authored")
	var cassidyHillsFirst: Dictionary = pools.selectEncounter(CASSIDY_HILLS_ZONE, _seededRng(12345), catalog)
	var cassidyHillsSecond: Dictionary = pools.selectEncounter(CASSIDY_HILLS_ZONE, _seededRng(12345), catalog)
	_check(cassidyHillsFirst.success and cassidyHillsSecond.success, "valid Cassidy Hills pools select an encounter")
	_check(cassidyHillsFirst.encounterPath == cassidyHillsSecond.encounterPath, "the same seed selects the same Cassidy Hills encounter")
	_check(cassidyHillsFirst.encounterPath in [CASSIDY_HILLS_PATROL, CASSIDY_HILLS_WAYLAY, CASSIDY_HILLS_STANDOFF], "selection returns an authored Cassidy Hills encounter")
	var cassidyHillsSeen := {}
	var cassidyHillsRng := _seededRng(999)
	for index in 90:
		var cassidyHillsSelected: Dictionary = pools.selectEncounter(CASSIDY_HILLS_ZONE, cassidyHillsRng, catalog)
		_check(cassidyHillsSelected.success, "Cassidy Hills random selection %d succeeds" % index)
		cassidyHillsSeen[cassidyHillsSelected.encounterPath] = true
	_check(cassidyHillsSeen.size() == 3, "all three weighted Cassidy Hills encounters can be selected, got %s" % [cassidyHillsSeen])

	print("\n--- Deterministic Oakley Peak pool selection ---")
	_check(pools.hasZone(OAKLEY_ZONE), "the Oakley Peak pool is authored")
	var oakleyFirst: Dictionary = pools.selectEncounter(OAKLEY_ZONE, _seededRng(12345), catalog)
	var oakleySecond: Dictionary = pools.selectEncounter(OAKLEY_ZONE, _seededRng(12345), catalog)
	_check(oakleyFirst.success and oakleySecond.success, "valid Oakley Peak pools select an encounter")
	_check(oakleyFirst.encounterPath == oakleySecond.encounterPath, "the same seed selects the same Oakley Peak encounter")
	_check(oakleyFirst.encounterPath in [OAKLEY_PATROL, OAKLEY_WAYLAY, OAKLEY_STANDOFF], "selection returns an authored Oakley Peak encounter")
	var oakleySeen := {}
	var oakleyRng := _seededRng(999)
	for index in 90:
		var oakleySelected: Dictionary = pools.selectEncounter(OAKLEY_ZONE, oakleyRng, catalog)
		_check(oakleySelected.success, "Oakley random selection %d succeeds" % index)
		oakleySeen[oakleySelected.encounterPath] = true
	_check(oakleySeen.size() == 3, "all three weighted Oakley Peak encounters can be selected, got %s" % [oakleySeen])

	print("\n--- Deterministic Urie Prairie pool selection ---")
	_check(pools.hasZone(URIE_ZONE), "the Urie Prairie pool is authored")
	var urieFirst: Dictionary = pools.selectEncounter(URIE_ZONE, _seededRng(12345), catalog)
	var urieSecond: Dictionary = pools.selectEncounter(URIE_ZONE, _seededRng(12345), catalog)
	_check(urieFirst.success and urieSecond.success, "valid Urie Prairie pools select an encounter")
	_check(urieFirst.encounterPath == urieSecond.encounterPath, "the same seed selects the same Urie Prairie encounter")
	_check(urieFirst.encounterPath in [URIE_PATROL, URIE_WAYLAY, URIE_STANDOFF], "selection returns an authored Urie Prairie encounter")
	var urieSeen := {}
	var urieRng := _seededRng(999)
	for index in 90:
		var urieSelected: Dictionary = pools.selectEncounter(URIE_ZONE, urieRng, catalog)
		_check(urieSelected.success, "Urie random selection %d succeeds" % index)
		urieSeen[urieSelected.encounterPath] = true
	_check(urieSeen.size() == 3, "all three weighted Urie Prairie encounters can be selected, got %s" % [urieSeen])

	print("\n--- Deterministic Tillhill Marsh pool selection ---")
	_check(pools.hasZone(TILLHILL_ZONE), "the Tillhill Marsh pool is authored")
	var tillhillFirst: Dictionary = pools.selectEncounter(TILLHILL_ZONE, _seededRng(12345), catalog)
	var tillhillSecond: Dictionary = pools.selectEncounter(TILLHILL_ZONE, _seededRng(12345), catalog)
	_check(tillhillFirst.success and tillhillSecond.success, "valid Tillhill Marsh pools select an encounter")
	_check(tillhillFirst.encounterPath == tillhillSecond.encounterPath, "the same seed selects the same Tillhill Marsh encounter")
	_check(tillhillFirst.encounterPath in [TILLHILL_PATROL, TILLHILL_WAYLAY, TILLHILL_STANDOFF], "selection returns an authored Tillhill Marsh encounter")
	var tillhillSeen := {}
	var tillhillRng := _seededRng(999)
	for index in 90:
		var tillhillSelected: Dictionary = pools.selectEncounter(TILLHILL_ZONE, tillhillRng, catalog)
		_check(tillhillSelected.success, "Tillhill random selection %d succeeds" % index)
		tillhillSeen[tillhillSelected.encounterPath] = true
	_check(tillhillSeen.size() == 3, "all three weighted Tillhill Marsh encounters can be selected, got %s" % [tillhillSeen])

func _testEventOutcomeDispatch() -> void:
	print("\n--- Canonical Zone pools and event outcomes ---")
	var catalog = ZoneCatalogScript.new()
	_check(OverworldEvents.get_zone_for_chunk(Vector2i(8, 12)) == "wild_west", "the spawn chunk resolves through the shared Zone catalog")
	var wildWestPool: Dictionary = OverworldEvents.get_event_pool_for_zone("wild_west")
	_check(wildWestPool.has("wild_west_cache_raiders"), "the Wild West event pool includes its authored event")
	_check(wildWestPool.has("rattlesnake"), "generic events are merged into every Zone pool")
	var swampPool: Dictionary = OverworldEvents.get_event_pool_for_zone("tillhill_marsh")
	_check(swampPool.has("quicksand"), "the swamp pool includes its authored event")
	_check(!swampPool.has("wild_west_cache_raiders"), "a Zone never receives another Zone's event")

	var wildWestData = WildWestEventsScript.new()
	var eventData: Dictionary = wildWestData.events["wild_west_cache_raiders"]
	var fightChoice: Dictionary = _choice_named(eventData, "fight_cache_raiders")
	var leaveChoice: Dictionary = _choice_named(eventData, "leave_cache_raiders")
	_check(!fightChoice.is_empty() and !leaveChoice.is_empty(), "canonical event choices resolve by stable id")
	var resolver = ResolverScript.new()
	_check(resolver.canResolve(fightChoice, catalog).success, "the encounter choice validates")
	_check(resolver.canResolve(leaveChoice, catalog).success, "the flavor-only choice validates")
	_check(OverworldEvents.can_resolve_choice(fightChoice).success, "the popup can enable the encounter choice")
	_check(!resolver.canResolve({ "label": "Legacy", "result": "legacy_result" }, catalog).success, "legacy result-only choices stay unavailable")

	var pools = PoolScript.new()
	pools.loadProductionPools()
	var launches := []
	var context := {
		"zoneId": "wild_west",
		"zoneCatalog": catalog,
		"origin": { "sceneKey": "overworld" },
		"trailState": Locations.exportState(),
		"progression": {},
		"rng": _seededRng(4321),
		"encounterPools": pools,
		"launchEncounter": func(request): launches.append(request); return true,
	}
	var fightResult: Dictionary = resolver.resolve("wild_west_cache_raiders", eventData, fightChoice, context)
	_check(fightResult.success and fightResult.launched, "the encounter choice launches")
	_check(launches.size() == 1, "exactly one request is launched")
	var launched = launches[0]
	_check(launched.isValid(), "the launched request is valid")
	_check(launched.encounterPath in [WILD_WEST_RAIDERS, WILD_WEST_RAIDER_CAMP], "the request resolves through the Wild West pool")
	_check(launched.zoneId == "wild_west" and launched.source == "overworld_event", "the request keeps Zone and source")
	_check(launched.sourceId == "wild_west_cache_raiders", "the request keeps the event identity")
	_check(launched.trailState.onTrail == false, "the request captures the Off-Trail state")

	var noneResult: Dictionary = resolver.resolve("wild_west_cache_raiders", eventData, leaveChoice, context)
	_check(noneResult.success and !noneResult.launched, "the flavor choice closes without launching")
	_check(launches.size() == 1, "the flavor choice adds no request")

	var failingContext = context.duplicate(true)
	failingContext.launchEncounter = func(_request): return false
	_check(resolver.resolve("wild_west_cache_raiders", eventData, fightChoice, failingContext).reason == "launch_failed", "a refused launch reports failure")

	var autoloadLaunches := []
	OverworldEvents.encounterLauncher = func(request): autoloadLaunches.append(request); return true
	OverworldEvents.resetEventState()
	var autoloadResult: Dictionary = OverworldEvents.resolve_event_choice("wild_west_cache_raiders", eventData, fightChoice)
	_check(autoloadResult.success and autoloadLaunches.size() == 1, "the production popup path launches through the dispatcher")
	OverworldEvents.encounterLauncher = Callable()
	wildWestData.free()

	print("\n--- The Kipley Wilds event outcome launches its encounter ---")
	var kipleyWildsPool = PoolScript.new()
	kipleyWildsPool.loadProductionPools()
	var kipleyWildsData = KipleyWildsEventsScript.new()
	var outlawData: Dictionary = kipleyWildsData.events["kipley_wilds_outlaw_camp"]
	var outlawChoice: Dictionary = _choice_named(outlawData, "attack_outlaws")
	_check(resolver.canResolve(outlawChoice, catalog).success, "the Kipley Wilds encounter choice validates")
	var kipleyWildsLaunches := []
	var kipleyWildsContext := {
		"zoneId": KIPLEY_WILDS_ZONE,
		"zoneCatalog": catalog,
		"origin": { "sceneKey": "overworld" },
		"trailState": Locations.exportState(),
		"progression": {},
		"rng": _seededRng(8642),
		"encounterPools": kipleyWildsPool,
		"launchEncounter": func(request): kipleyWildsLaunches.append(request); return true,
	}
	var kipleyWildsResult: Dictionary = resolver.resolve("kipley_wilds_outlaw_camp", outlawData, outlawChoice, kipleyWildsContext)
	_check(kipleyWildsResult.success and kipleyWildsResult.launched, "the Kipley Wilds encounter choice launches")
	_check(kipleyWildsLaunches.size() == 1 and kipleyWildsLaunches[0].isValid(), "the launched Kipley Wilds request is valid")
	_check(kipleyWildsLaunches[0].encounterPath == KIPLEY_WILDS_OUTLAW, "the request resolves to the authored Kipley Wilds outlaw encounter")
	_check(kipleyWildsLaunches[0].zoneId == KIPLEY_WILDS_ZONE and kipleyWildsLaunches[0].source == "overworld_event", "the request keeps Zone and source")
	_check(kipleyWildsLaunches[0].sourceId == "kipley_wilds_outlaw_camp", "the request keeps the event identity")
	kipleyWildsData.free()

	print("\n--- The Cassidy Hills event outcome launches its pool ---")
	var cassidyHillsPool = PoolScript.new()
	cassidyHillsPool.loadProductionPools()
	var cassidyHillsEvents = load(CASSIDY_HILLS_EVENTS).new()
	var claimData: Dictionary = cassidyHillsEvents.events["claim_jumpers"]
	var claimChoice: Dictionary = _choice_named(claimData, "fight_claim_jumpers")
	var leaveClaimChoice: Dictionary = _choice_named(claimData, "leave_claim_jumpers")
	_check(resolver.canResolve(claimChoice, catalog).success, "the Cassidy Hills encounter choice validates")
	var cassidyHillsLaunches := []
	var cassidyHillsContext := {
		"zoneId": CASSIDY_HILLS_ZONE,
		"zoneCatalog": catalog,
		"origin": { "sceneKey": "overworld" },
		"trailState": Locations.exportState(),
		"progression": {},
		"rng": _seededRng(5317),
		"encounterPools": cassidyHillsPool,
		"launchEncounter": func(request): cassidyHillsLaunches.append(request); return true,
	}
	var cassidyHillsResult: Dictionary = resolver.resolve("claim_jumpers", claimData, claimChoice, cassidyHillsContext)
	_check(cassidyHillsResult.success and cassidyHillsResult.launched, "the Cassidy Hills claim-jumper choice launches")
	_check(cassidyHillsLaunches.size() == 1 and cassidyHillsLaunches[0].isValid(), "the launched Cassidy Hills request is valid")
	_check(cassidyHillsLaunches[0].encounterPath in [CASSIDY_HILLS_PATROL, CASSIDY_HILLS_WAYLAY, CASSIDY_HILLS_STANDOFF], "the request resolves through the Cassidy Hills pool")
	_check(cassidyHillsLaunches[0].zoneId == CASSIDY_HILLS_ZONE and cassidyHillsLaunches[0].source == "overworld_event", "the Cassidy Hills request keeps Zone and source")
	_check(cassidyHillsLaunches[0].sourceId == "claim_jumpers", "the Cassidy Hills request keeps the event identity")
	var leaveClaim: Dictionary = resolver.resolve("claim_jumpers", claimData, leaveClaimChoice, cassidyHillsContext)
	_check(leaveClaim.success and !leaveClaim.launched and cassidyHillsLaunches.size() == 1, "the Cassidy Hills flavor choice closes without launching")
	cassidyHillsEvents.free()

	print("\n--- The Oakley Peak event outcome launches its pool ---")
	var oakleyPool = PoolScript.new()
	oakleyPool.loadProductionPools()
	var oakleyEvents = load(OAKLEY_EVENTS).new()
	var lookoutData: Dictionary = oakleyEvents.events["snowline_lookout"]
	var lookoutChoice: Dictionary = _choice_named(lookoutData, "fight_oakley_ridge")
	var leaveLookoutChoice: Dictionary = _choice_named(lookoutData, "leave_oakley_ridge")
	_check(resolver.canResolve(lookoutChoice, catalog).success, "the Oakley Peak encounter choice validates")
	var oakleyLaunches := []
	var oakleyContext := {
		"zoneId": OAKLEY_ZONE,
		"zoneCatalog": catalog,
		"origin": { "sceneKey": "overworld" },
		"trailState": Locations.exportState(),
		"progression": {},
		"rng": _seededRng(6421),
		"encounterPools": oakleyPool,
		"launchEncounter": func(request): oakleyLaunches.append(request); return true,
	}
	var oakleyResult: Dictionary = resolver.resolve("snowline_lookout", lookoutData, lookoutChoice, oakleyContext)
	_check(oakleyResult.success and oakleyResult.launched, "the Oakley Peak lookout choice launches")
	_check(oakleyLaunches.size() == 1 and oakleyLaunches[0].isValid(), "the launched Oakley Peak request is valid")
	_check(oakleyLaunches[0].encounterPath in [OAKLEY_PATROL, OAKLEY_WAYLAY, OAKLEY_STANDOFF], "the request resolves through the Oakley Peak pool")
	_check(oakleyLaunches[0].zoneId == OAKLEY_ZONE and oakleyLaunches[0].source == "overworld_event", "the Oakley Peak request keeps Zone and source")
	_check(oakleyLaunches[0].sourceId == "snowline_lookout", "the Oakley Peak request keeps the event identity")
	var leaveLookout: Dictionary = resolver.resolve("snowline_lookout", lookoutData, leaveLookoutChoice, oakleyContext)
	_check(leaveLookout.success and !leaveLookout.launched and oakleyLaunches.size() == 1, "the Oakley Peak flavor choice closes without launching")
	oakleyEvents.free()

	print("\n--- The Urie Prairie event outcome launches its pool ---")
	var uriePool = PoolScript.new()
	uriePool.loadProductionPools()
	var urieEvents = load(URIE_EVENTS).new()
	var tollData: Dictionary = urieEvents.events["prairie_toll_gang"]
	var tollChoice: Dictionary = _choice_named(tollData, "fight_urie_toll_gang")
	var leaveTollChoice: Dictionary = _choice_named(tollData, "leave_urie_toll_gang")
	_check(resolver.canResolve(tollChoice, catalog).success, "the Urie Prairie encounter choice validates")
	var urieLaunches := []
	var urieContext := {
		"zoneId": URIE_ZONE,
		"zoneCatalog": catalog,
		"origin": { "sceneKey": "overworld" },
		"trailState": Locations.exportState(),
		"progression": {},
		"rng": _seededRng(7531),
		"encounterPools": uriePool,
		"launchEncounter": func(request): urieLaunches.append(request); return true,
	}
	var urieResult: Dictionary = resolver.resolve("prairie_toll_gang", tollData, tollChoice, urieContext)
	_check(urieResult.success and urieResult.launched, "the Urie Prairie toll-gang choice launches")
	_check(urieLaunches.size() == 1 and urieLaunches[0].isValid(), "the launched Urie Prairie request is valid")
	_check(urieLaunches[0].encounterPath in [URIE_PATROL, URIE_WAYLAY, URIE_STANDOFF], "the request resolves through the Urie Prairie pool")
	_check(urieLaunches[0].zoneId == URIE_ZONE and urieLaunches[0].source == "overworld_event", "the Urie Prairie request keeps Zone and source")
	_check(urieLaunches[0].sourceId == "prairie_toll_gang", "the Urie Prairie request keeps the event identity")
	var leaveToll: Dictionary = resolver.resolve("prairie_toll_gang", tollData, leaveTollChoice, urieContext)
	_check(leaveToll.success and !leaveToll.launched and urieLaunches.size() == 1, "the Urie Prairie flavor choice closes without launching")
	urieEvents.free()

	print("\n--- The Tillhill Marsh event outcome launches its pool ---")
	var tillhillPool = PoolScript.new()
	tillhillPool.loadProductionPools()
	var tillhillEvents = load(TILLHILL_EVENTS).new()
	var roadblockData: Dictionary = tillhillEvents.events["marsh_roadblock"]
	var roadblockChoice: Dictionary = _choice_named(roadblockData, "fight_tillhill_roadblock")
	var leaveRoadblockChoice: Dictionary = _choice_named(roadblockData, "leave_tillhill_roadblock")
	_check(resolver.canResolve(roadblockChoice, catalog).success, "the Tillhill Marsh encounter choice validates")
	var tillhillLaunches := []
	var tillhillContext := {
		"zoneId": TILLHILL_ZONE,
		"zoneCatalog": catalog,
		"origin": { "sceneKey": "overworld" },
		"trailState": Locations.exportState(),
		"progression": {},
		"rng": _seededRng(8641),
		"encounterPools": tillhillPool,
		"launchEncounter": func(request): tillhillLaunches.append(request); return true,
	}
	var tillhillResult: Dictionary = resolver.resolve("marsh_roadblock", roadblockData, roadblockChoice, tillhillContext)
	_check(tillhillResult.success and tillhillResult.launched, "the Tillhill Marsh roadblock choice launches")
	_check(tillhillLaunches.size() == 1 and tillhillLaunches[0].isValid(), "the launched Tillhill Marsh request is valid")
	_check(tillhillLaunches[0].encounterPath in [TILLHILL_PATROL, TILLHILL_WAYLAY, TILLHILL_STANDOFF], "the request resolves through the Tillhill Marsh pool")
	_check(tillhillLaunches[0].zoneId == TILLHILL_ZONE and tillhillLaunches[0].source == "overworld_event", "the Tillhill Marsh request keeps Zone and source")
	_check(tillhillLaunches[0].sourceId == "marsh_roadblock", "the Tillhill Marsh request keeps the event identity")
	var leaveRoadblock: Dictionary = resolver.resolve("marsh_roadblock", roadblockData, leaveRoadblockChoice, tillhillContext)
	_check(leaveRoadblock.success and !leaveRoadblock.launched and tillhillLaunches.size() == 1, "the Tillhill Marsh flavor choice closes without launching")
	tillhillEvents.free()


## A seeded Kipley Wilds encounter runs the real launch/return route, and its
## fight loot rolls through the production generator with the Zone propagated
## into equipment selection.
func _testKipleyWildsRoute() -> void:
	print("\n--- Kipley Wilds launch, loot and return ---")
	var catalog = ZoneCatalogScript.new()
	sceneManager.change_scene("overworld")
	_check(await _awaitSceneKey("overworld"), "the Overworld loads for the Kipley Wilds launch")
	await get_tree().process_frame
	await get_tree().process_frame

	var request = RequestScript.make({
		"encounterPath": KIPLEY_WILDS_WAYLAY,
		"zoneId": KIPLEY_WILDS_ZONE,
		"source": "overworld_event",
		"sourceId": "ignore_trapper",
		"origin": { "sceneKey": "overworld" },
		"progression": { "band": "early" },
		"trailState": Locations.exportState(),
		"seed": 1357,
	}, catalog, Locations)
	_check(request.isValid(), "the seeded Kipley Wilds request validates")
	_check(sceneManager.launchShootout(request), "the router accepts the Kipley Wilds request")
	_check(await _awaitSceneKey("shootout"), "the Kipley Wilds Shootout scene loads")
	var shootout = sceneManager.get_current_scene()
	_check(shootout.encounterName == "Kipley Wilds Waylay", "the authored Kipley Wilds encounter initializes instead of the debug fallback")
	_check(shootout.encounterZoneId == KIPLEY_WILDS_ZONE and shootout.encounterSeed == 1357, "the Shootout keeps the Kipley Wilds Zone and seed")
	_checkSelectedFormation(shootout)
	var rifleGuard = shootout.getActor("Kipley Bobtail Guard0")
	_check(rifleGuard != null and rifleGuard.getAnimations() != null, "the rifle bandit spawns with animations")
	if rifleGuard != null and rifleGuard.getAnimations() != null:
		_check(rifleGuard.getAnimations().get_node("AnimationSprite").animation == &"Idle Rifle", "the rifle bandit starts on its weapon-specific idle")
	_check(shootout.combatRng.seed == 1357, "the request seed drives the combat RNG")

	# Real fight loot through the production generator.
	var itemCatalog = ItemCatalogScript.new()
	var weaponData = WeaponDataScript.new()
	var weaponIds := {}
	for family in weaponData.weaponFamilies:
		for baseValue in weaponData.weaponFamilies[family]:
			if baseValue is Dictionary:
				weaponIds[str(baseValue.get("id", ""))] = true
	var loot: Dictionary = shootout.generateLootForFight({}, Shootout.TEAM_PLAYER)
	_check(int(loot.get("money", -1)) >= 0, "the Kipley Wilds fight rolls valid money")
	for item in loot.get("items", []):
		var lootId := str(item.get("definitionId", ""))
		var lootType := str(item.get("itemType", ""))
		if lootType == "equipment":
			# Equipment ids live in EquipmentData, not the ItemCatalog; the
			# Zone-lock check below owns their validity.
			_check(str(item.get("zone", "")) in [KIPLEY_WILDS_ZONE, "anywhere"], "Kipley Wilds fight equipment '%s' drops in-Zone or anywhere" % str(item.get("baseName", "")))
		else:
			_check(itemCatalog.hasDefinition(lootId) or weaponIds.has(lootId), "Kipley Wilds fight loot '%s' resolves in the item catalogs" % lootId)

	# Seeded sweep: Zone propagation restricts equipment rolls to the authored
	# Kipley Wilds items and the generic bases.
	var generator = ItemGenerationScript.new()
	var banditsHolder = load("res://Data/Shootout/LootTables/Bandits.gd").new()
	var banditsTable: Dictionary = banditsHolder.data
	banditsHolder.free()
	var equipmentData = EquipmentDataScript.new()
	var kipleyWildsEquipmentIds := {}
	for entry in equipmentData.zones[KIPLEY_WILDS_ZONE]["items"]:
		kipleyWildsEquipmentIds[str(entry["id"])] = true
	for slot in equipmentData.slots:
		kipleyWildsEquipmentIds[str(equipmentData.genericBases[slot]["id"])] = true
	var sweepRng := _seededRng(24680)
	var sawEquipment := false
	for roll in 30:
		var rolled: Dictionary = generator.generateLoot(banditsTable, {}, sweepRng, KIPLEY_WILDS_ZONE)
		for item in rolled.get("items", []):
			var rolledId := str(item.get("definitionId", ""))
			var rolledType := str(item.get("itemType", ""))
			if rolledType == "equipment":
				sawEquipment = true
				_check(kipleyWildsEquipmentIds.has(rolledId), "seeded Kipley Wilds equipment '%s' stays Zone-locked" % str(item.get("baseName", "")))
			else:
				_check(itemCatalog.hasDefinition(rolledId) or weaponIds.has(rolledId), "seeded Kipley Wilds loot '%s' resolves in the item catalogs" % rolledId)
	_check(sawEquipment, "the seeded sweep rolls at least one equipment item")
	generator.free()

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
	_check(await _awaitSceneKey("overworld"), "the Kipley Wilds result returns to the launch origin")
	_check(!sceneManager.hasPendingShootout(), "the Kipley Wilds return context is consumed once")


## Cassidy Hills runs the same proven launch/return route on its canonical
## Zone boundaries.
func _testCassidyHillsRoute() -> void:
	print("\n--- Cassidy Hills launch, loot and return ---")
	var catalog = ZoneCatalogScript.new()
	sceneManager.change_scene("overworld")
	_check(await _awaitSceneKey("overworld"), "the Overworld loads for the Cassidy Hills launch")
	await get_tree().process_frame
	await get_tree().process_frame

	var request = RequestScript.make({
		"encounterPath": CASSIDY_HILLS_WAYLAY,
		"zoneId": CASSIDY_HILLS_ZONE,
		"source": "overworld_event",
		"sourceId": "fight_claim_jumpers",
		"origin": { "sceneKey": "overworld" },
		"progression": { "band": "early" },
		"trailState": Locations.exportState(),
		"seed": 9753,
	}, catalog, Locations)
	_check(request.isValid(), "the seeded Cassidy Hills request validates")
	_check(sceneManager.launchShootout(request), "the router accepts the Cassidy Hills request")
	_check(await _awaitSceneKey("shootout"), "the Cassidy Hills Shootout scene loads")
	var shootout = sceneManager.get_current_scene()
	_check(shootout.encounterName == "Cassidy Hills Waylay", "the authored Cassidy Hills encounter initializes instead of the debug fallback")
	_check(shootout.encounterZoneId == CASSIDY_HILLS_ZONE and shootout.encounterSeed == 9753, "the Shootout keeps the Cassidy Hills Zone and seed")
	_check(shootout.combatRng.seed == 9753, "the Cassidy Hills request seed drives the combat RNG")

	# Real fight loot through the production generator.
	var itemCatalog = ItemCatalogScript.new()
	var weaponData = WeaponDataScript.new()
	var weaponIds := {}
	for family in weaponData.weaponFamilies:
		for baseValue in weaponData.weaponFamilies[family]:
			if baseValue is Dictionary:
				weaponIds[str(baseValue.get("id", ""))] = true
	var loot: Dictionary = shootout.generateLootForFight({}, Shootout.TEAM_PLAYER)
	_check(int(loot.get("money", -1)) >= 0, "the Cassidy Hills fight rolls valid money")
	for item in loot.get("items", []):
		var lootId := str(item.get("definitionId", ""))
		var lootType := str(item.get("itemType", ""))
		if lootType == "equipment":
			_check(str(item.get("zone", "")) in [CASSIDY_HILLS_ZONE, "anywhere"], "Cassidy Hills fight equipment '%s' drops in-Zone or anywhere" % str(item.get("baseName", "")))
		else:
			_check(itemCatalog.hasDefinition(lootId) or weaponIds.has(lootId), "Cassidy Hills fight loot '%s' resolves in the item catalogs" % lootId)

	# Seeded sweep: Zone propagation restricts equipment rolls to the authored
	# Cassidy Hills items and the generic bases.
	var generator = ItemGenerationScript.new()
	var hillsLootHolder = load("res://Data/Shootout/LootTables/CassidyHillsBandits.gd").new()
	var cassidyHillsTable: Dictionary = hillsLootHolder.data
	hillsLootHolder.free()
	var equipmentData = EquipmentDataScript.new()
	var cassidyHillsEquipmentIds := {}
	for entry in equipmentData.zones[CASSIDY_HILLS_ZONE]["items"]:
		cassidyHillsEquipmentIds[str(entry["id"])] = true
	for slot in equipmentData.slots:
		cassidyHillsEquipmentIds[str(equipmentData.genericBases[slot]["id"])] = true
	var sweepRng := _seededRng(13579)
	var sawEquipment := false
	var sawGold := false
	for roll in 30:
		var rolled: Dictionary = generator.generateLoot(cassidyHillsTable, {}, sweepRng, CASSIDY_HILLS_ZONE)
		for item in rolled.get("items", []):
			var rolledId := str(item.get("definitionId", ""))
			var rolledType := str(item.get("itemType", ""))
			if rolledType == "equipment":
				sawEquipment = true
				_check(cassidyHillsEquipmentIds.has(rolledId), "seeded Cassidy Hills equipment '%s' stays Zone-locked" % str(item.get("baseName", "")))
			else:
				_check(itemCatalog.hasDefinition(rolledId) or weaponIds.has(rolledId), "seeded Cassidy Hills loot '%s' resolves in the item catalogs" % rolledId)
			if rolledId == "gold_nugget":
				sawGold = true
	_check(sawEquipment, "the seeded sweep rolls at least one equipment item")
	_check(sawGold, "the Cassidy Hills loot table rolls its mining resource")
	generator.free()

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
	_check(await _awaitSceneKey("overworld"), "the Cassidy Hills result returns to the launch origin")
	_check(!sceneManager.hasPendingShootout(), "the Cassidy Hills return context is consumed once")


## Oakley Peak runs the same proven launch/return route on its canonical Zone
## boundaries with the mountain package and its morganite resource drop.
func _testOakleyPeakRoute() -> void:
	print("\n--- Oakley Peak launch, loot and return ---")
	var catalog = ZoneCatalogScript.new()
	sceneManager.change_scene("overworld")
	_check(await _awaitSceneKey("overworld"), "the Overworld loads for the Oakley Peak launch")
	await get_tree().process_frame
	await get_tree().process_frame

	var request = RequestScript.make({
		"encounterPath": OAKLEY_WAYLAY,
		"zoneId": OAKLEY_ZONE,
		"source": "overworld_event",
		"sourceId": "fight_oakley_ridge",
		"origin": { "sceneKey": "overworld" },
		"progression": { "band": "early" },
		"trailState": Locations.exportState(),
		"seed": 8646,
	}, catalog, Locations)
	_check(request.isValid(), "the seeded Oakley Peak request validates")
	_check(sceneManager.launchShootout(request), "the router accepts the Oakley Peak request")
	_check(await _awaitSceneKey("shootout"), "the Oakley Peak Shootout scene loads")
	var shootout = sceneManager.get_current_scene()
	_check(shootout.encounterName == "Oakley Peak Waylay", "the authored Oakley Peak encounter initializes instead of the debug fallback")
	_check(shootout.encounterZoneId == OAKLEY_ZONE and shootout.encounterSeed == 8646, "the Shootout keeps the Oakley Peak Zone and seed")
	_check(shootout.combatRng.seed == 8646, "the Oakley Peak request seed drives the combat RNG")

	# Real fight loot through the production generator.
	var itemCatalog = ItemCatalogScript.new()
	var weaponData = WeaponDataScript.new()
	var weaponIds := {}
	for family in weaponData.weaponFamilies:
		for baseValue in weaponData.weaponFamilies[family]:
			if baseValue is Dictionary:
				weaponIds[str(baseValue.get("id", ""))] = true
	var loot: Dictionary = shootout.generateLootForFight({}, Shootout.TEAM_PLAYER)
	_check(int(loot.get("money", -1)) >= 0, "the Oakley Peak fight rolls valid money")
	for item in loot.get("items", []):
		var lootId := str(item.get("definitionId", ""))
		var lootType := str(item.get("itemType", ""))
		if lootType == "equipment":
			_check(str(item.get("zone", "")) in [OAKLEY_ZONE, "anywhere"], "Oakley Peak fight equipment '%s' drops in-Zone or anywhere" % str(item.get("baseName", "")))
		else:
			_check(itemCatalog.hasDefinition(lootId) or weaponIds.has(lootId), "Oakley Peak fight loot '%s' resolves in the item catalogs" % lootId)

	# Seeded sweep: Zone propagation restricts equipment rolls to the authored
	# Oakley Peak items and the generic bases.
	var generator = ItemGenerationScript.new()
	var oakleyLootHolder = load("res://Data/Shootout/LootTables/OakleyPeakBandits.gd").new()
	var oakleyTable: Dictionary = oakleyLootHolder.data
	oakleyLootHolder.free()
	var equipmentData = EquipmentDataScript.new()
	var oakleyEquipmentIds := {}
	for entry in equipmentData.zones[OAKLEY_ZONE]["items"]:
		oakleyEquipmentIds[str(entry["id"])] = true
	for slot in equipmentData.slots:
		oakleyEquipmentIds[str(equipmentData.genericBases[slot]["id"])] = true
	var sweepRng := _seededRng(24681)
	var sawEquipment := false
	var sawMorganite := false
	for roll in 30:
		var rolled: Dictionary = generator.generateLoot(oakleyTable, {}, sweepRng, OAKLEY_ZONE)
		for item in rolled.get("items", []):
			var rolledId := str(item.get("definitionId", ""))
			var rolledType := str(item.get("itemType", ""))
			if rolledType == "equipment":
				sawEquipment = true
				_check(oakleyEquipmentIds.has(rolledId), "seeded Oakley Peak equipment '%s' stays Zone-locked" % str(item.get("baseName", "")))
			else:
				_check(itemCatalog.hasDefinition(rolledId) or weaponIds.has(rolledId), "seeded Oakley Peak loot '%s' resolves in the item catalogs" % rolledId)
			if rolledId == "morganite":
				sawMorganite = true
	_check(sawEquipment, "the seeded Oakley Peak sweep rolls at least one equipment item")
	_check(sawMorganite, "the Oakley Peak loot table rolls its mountain resource")
	generator.free()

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
	_check(await _awaitSceneKey("overworld"), "the Oakley Peak result returns to the launch origin")
	_check(!sceneManager.hasPendingShootout(), "the Oakley Peak return context is consumed once")


## Urie Prairie runs the same proven launch/return route on its canonical Zone
## boundaries with the prairie package and its tiny gold nugget resource drop.
func _testUriePrairieRoute() -> void:
	print("\n--- Urie Prairie launch, loot and return ---")
	var catalog = ZoneCatalogScript.new()
	sceneManager.change_scene("overworld")
	_check(await _awaitSceneKey("overworld"), "the Overworld loads for the Urie Prairie launch")
	await get_tree().process_frame
	await get_tree().process_frame

	var request = RequestScript.make({
		"encounterPath": URIE_WAYLAY,
		"zoneId": URIE_ZONE,
		"source": "overworld_event",
		"sourceId": "fight_urie_toll_gang",
		"origin": { "sceneKey": "overworld" },
		"progression": { "band": "early" },
		"trailState": Locations.exportState(),
		"seed": 7532,
	}, catalog, Locations)
	_check(request.isValid(), "the seeded Urie Prairie request validates")
	_check(sceneManager.launchShootout(request), "the router accepts the Urie Prairie request")
	_check(await _awaitSceneKey("shootout"), "the Urie Prairie Shootout scene loads")
	var shootout = sceneManager.get_current_scene()
	_check(shootout.encounterName == "Urie Prairie Waylay", "the authored Urie Prairie encounter initializes instead of the debug fallback")
	_check(shootout.encounterZoneId == URIE_ZONE and shootout.encounterSeed == 7532, "the Shootout keeps the Urie Prairie Zone and seed")
	_check(shootout.combatRng.seed == 7532, "the Urie Prairie request seed drives the combat RNG")

	# Real fight loot through the production generator.
	var itemCatalog = ItemCatalogScript.new()
	var weaponData = WeaponDataScript.new()
	var weaponIds := {}
	for family in weaponData.weaponFamilies:
		for baseValue in weaponData.weaponFamilies[family]:
			if baseValue is Dictionary:
				weaponIds[str(baseValue.get("id", ""))] = true
	var loot: Dictionary = shootout.generateLootForFight({}, Shootout.TEAM_PLAYER)
	_check(int(loot.get("money", -1)) >= 0, "the Urie Prairie fight rolls valid money")
	for item in loot.get("items", []):
		var lootId := str(item.get("definitionId", ""))
		var lootType := str(item.get("itemType", ""))
		if lootType == "equipment":
			_check(str(item.get("zone", "")) in [URIE_ZONE, "anywhere"], "Urie Prairie fight equipment '%s' drops in-Zone or anywhere" % str(item.get("baseName", "")))
		else:
			_check(itemCatalog.hasDefinition(lootId) or weaponIds.has(lootId), "Urie Prairie fight loot '%s' resolves in the item catalogs" % lootId)

	# Seeded sweep: Zone propagation restricts equipment rolls to the authored
	# Urie Prairie items and the generic bases.
	var generator = ItemGenerationScript.new()
	var urieLootHolder = load("res://Data/Shootout/LootTables/UriePrairieBandits.gd").new()
	var urieTable: Dictionary = urieLootHolder.data
	urieLootHolder.free()
	var equipmentData = EquipmentDataScript.new()
	var urieEquipmentIds := {}
	for entry in equipmentData.zones[URIE_ZONE]["items"]:
		urieEquipmentIds[str(entry["id"])] = true
	for slot in equipmentData.slots:
		urieEquipmentIds[str(equipmentData.genericBases[slot]["id"])] = true
	var sweepRng := _seededRng(35791)
	var sawEquipment := false
	var sawTinyGold := false
	for roll in 30:
		var rolled: Dictionary = generator.generateLoot(urieTable, {}, sweepRng, URIE_ZONE)
		for item in rolled.get("items", []):
			var rolledId := str(item.get("definitionId", ""))
			var rolledType := str(item.get("itemType", ""))
			if rolledType == "equipment":
				sawEquipment = true
				_check(urieEquipmentIds.has(rolledId), "seeded Urie Prairie equipment '%s' stays Zone-locked" % str(item.get("baseName", "")))
			else:
				_check(itemCatalog.hasDefinition(rolledId) or weaponIds.has(rolledId), "seeded Urie Prairie loot '%s' resolves in the item catalogs" % rolledId)
			if rolledId == "tiny_gold_nugget":
				sawTinyGold = true
	_check(sawEquipment, "the seeded Urie Prairie sweep rolls at least one equipment item")
	_check(sawTinyGold, "the Urie Prairie loot table rolls its prairie resource")
	generator.free()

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
	_check(await _awaitSceneKey("overworld"), "the Urie Prairie result returns to the launch origin")
	_check(!sceneManager.hasPendingShootout(), "the Urie Prairie return context is consumed once")


## Tillhill Marsh runs the same proven launch/return route on its canonical Zone
## boundaries with the marsh package and its emerald resource drop.
func _testTillhillMarshRoute() -> void:
	print("\n--- Tillhill Marsh launch, loot and return ---")
	var catalog = ZoneCatalogScript.new()
	sceneManager.change_scene("overworld")
	_check(await _awaitSceneKey("overworld"), "the Overworld loads for the Tillhill Marsh launch")
	await get_tree().process_frame
	await get_tree().process_frame

	var request = RequestScript.make({
		"encounterPath": TILLHILL_WAYLAY,
		"zoneId": TILLHILL_ZONE,
		"source": "overworld_event",
		"sourceId": "fight_tillhill_roadblock",
		"origin": { "sceneKey": "overworld" },
		"progression": { "band": "early" },
		"trailState": Locations.exportState(),
		"seed": 8643,
	}, catalog, Locations)
	_check(request.isValid(), "the seeded Tillhill Marsh request validates")
	_check(sceneManager.launchShootout(request), "the router accepts the Tillhill Marsh request")
	_check(await _awaitSceneKey("shootout"), "the Tillhill Marsh Shootout scene loads")
	var shootout = sceneManager.get_current_scene()
	_check(shootout.encounterName == "Tillhill Marsh Waylay", "the authored Tillhill Marsh encounter initializes instead of the debug fallback")
	_check(shootout.encounterZoneId == TILLHILL_ZONE and shootout.encounterSeed == 8643, "the Shootout keeps the Tillhill Marsh Zone and seed")
	_check(shootout.combatRng.seed == 8643, "the Tillhill Marsh request seed drives the combat RNG")

	# Real fight loot through the production generator.
	var itemCatalog = ItemCatalogScript.new()
	var weaponData = WeaponDataScript.new()
	var weaponIds := {}
	for family in weaponData.weaponFamilies:
		for baseValue in weaponData.weaponFamilies[family]:
			if baseValue is Dictionary:
				weaponIds[str(baseValue.get("id", ""))] = true
	var loot: Dictionary = shootout.generateLootForFight({}, Shootout.TEAM_PLAYER)
	_check(int(loot.get("money", -1)) >= 0, "the Tillhill Marsh fight rolls valid money")
	for item in loot.get("items", []):
		var lootId := str(item.get("definitionId", ""))
		var lootType := str(item.get("itemType", ""))
		if lootType == "equipment":
			_check(str(item.get("zone", "")) in [TILLHILL_ZONE, "anywhere"], "Tillhill Marsh fight equipment '%s' drops in-Zone or anywhere" % str(item.get("baseName", "")))
		else:
			_check(itemCatalog.hasDefinition(lootId) or weaponIds.has(lootId), "Tillhill Marsh fight loot '%s' resolves in the item catalogs" % lootId)

	# Seeded sweep: Zone propagation restricts equipment rolls to the authored
	# Tillhill Marsh items and the generic bases.
	var generator = ItemGenerationScript.new()
	var tillhillLootHolder = load("res://Data/Shootout/LootTables/TillhillMarshBandits.gd").new()
	var tillhillTable: Dictionary = tillhillLootHolder.data
	tillhillLootHolder.free()
	var equipmentData = EquipmentDataScript.new()
	var tillhillEquipmentIds := {}
	for entry in equipmentData.zones[TILLHILL_ZONE]["items"]:
		tillhillEquipmentIds[str(entry["id"])] = true
	for slot in equipmentData.slots:
		tillhillEquipmentIds[str(equipmentData.genericBases[slot]["id"])] = true
	var sweepRng := _seededRng(46813)
	var sawEquipment := false
	var sawEmerald := false
	for roll in 30:
		var rolled: Dictionary = generator.generateLoot(tillhillTable, {}, sweepRng, TILLHILL_ZONE)
		for item in rolled.get("items", []):
			var rolledId := str(item.get("definitionId", ""))
			var rolledType := str(item.get("itemType", ""))
			if rolledType == "equipment":
				sawEquipment = true
				_check(tillhillEquipmentIds.has(rolledId), "seeded Tillhill Marsh equipment '%s' stays Zone-locked" % str(item.get("baseName", "")))
			else:
				_check(itemCatalog.hasDefinition(rolledId) or weaponIds.has(rolledId), "seeded Tillhill Marsh loot '%s' resolves in the item catalogs" % rolledId)
			if rolledId == "emerald":
				sawEmerald = true
	_check(sawEquipment, "the seeded Tillhill Marsh sweep rolls at least one equipment item")
	_check(sawEmerald, "the Tillhill Marsh loot table rolls its treasure resource")
	generator.free()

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
	_check(await _awaitSceneKey("overworld"), "the Tillhill Marsh result returns to the launch origin")
	_check(!sceneManager.hasPendingShootout(), "the Tillhill Marsh return context is consumed once")


## The boss fight runs through the real launch/return route, keeps its non-rout
## condition and rolls its own loot.
func _testBossRoute() -> void:
	print("\n--- Boss showdown launch, loot and return ---")
	var catalog = ZoneCatalogScript.new()
	sceneManager.change_scene("overworld")
	_check(await _awaitSceneKey("overworld"), "the Overworld loads for the boss launch")
	await get_tree().process_frame
	await get_tree().process_frame

	var request = RequestScript.make({
		"encounterPath": BOSS_ENCOUNTER,
		"zoneId": "wild_west",
		"source": "location_ambush",
		"sourceId": "wyatt_garrett_showdown",
		"origin": { "sceneKey": "overworld" },
		"progression": { "band": "early" },
		"trailState": Locations.exportState(),
		"seed": 4821,
	}, catalog, Locations)
	_check(request.isValid(), "the seeded boss request validates")
	_check(sceneManager.launchShootout(request), "the router accepts the boss request")
	_check(await _awaitSceneKey("shootout"), "the boss Shootout scene loads")
	var shootout = sceneManager.get_current_scene()
	_check(shootout.encounterName == "The Sheriff's Reckoning", "the authored boss encounter initializes instead of the debug fallback")
	_check(shootout.encounterZoneId == "wild_west" and shootout.encounterSeed == 4821, "the Shootout keeps the boss Zone and seed")
	_check(shootout.combatRng.seed == 4821, "the boss request seed drives the combat RNG")
	var bossCondition: Dictionary = shootout.turnManager.winCondition
	_check(str(bossCondition.get("type", "")) == "hp_below" and str(bossCondition.get("actorName", "")) == "Wyatt Garrett", "the live Shootout keeps the boss win condition, got %s" % [bossCondition])
	var bossActor = shootout.getActor("Wyatt Garrett0")
	_check(bossActor != null and str(bossActor.rodeo) != "", "the boss spawns with his unique Rodeo")
	_check(Shootout.rodeosData.has("Iron Nerve"), "the boss Rodeo loads into the production data set")
	_check(Shootout.aiData.has("WyattGarrett"), "the boss AI script loads into the production data set")

	var itemCatalog = ItemCatalogScript.new()
	var loot: Dictionary = shootout.generateLootForFight({}, Shootout.TEAM_PLAYER)
	_check(int(loot.get("money", -1)) >= 0, "the boss fight rolls valid loot state")
	var bossTableHolder = load("res://Data/Shootout/LootTables/WyattGarrett.gd").new()
	var bossTable: Dictionary = bossTableHolder.data
	bossTableHolder.free()
	_check(int(bossTable.get("money", {}).get("min", 0)) >= 40 and int(bossTable.get("rolls", 0)) == 2, "the boss loot table authors richer money and two rolls")
	var generator = ItemGenerationScript.new()
	var bossRng := _seededRng(2468)
	for roll in 10:
		var rolled: Dictionary = generator.generateLoot(bossTable, {}, bossRng, "wild_west")
		_check(int(rolled.get("money", 0)) >= 40 and int(rolled.get("money", 999)) <= 80, "a seeded boss roll stays inside the authored money range, got %s" % str(rolled.get("money")))
		for item in rolled.get("items", []):
			var rolledId := str(item.get("definitionId", ""))
			_check(itemCatalog.hasDefinition(rolledId) or str(item.get("itemType", "")) in ["weapon", "equipment"], "boss loot '%s' resolves through the production catalogs" % rolledId)
	generator.free()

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
	_check(await _awaitSceneKey("overworld"), "the boss result returns to the launch origin")
	_check(!sceneManager.hasPendingShootout(), "the boss return context is consumed once")


func _testSceneRouter() -> void:
	print("\n--- SceneManager encounter launch and return ---")
	var catalog = ZoneCatalogScript.new()
	var invalid = RequestScript.make({
		"encounterPath": "res://Data/Shootout/Encounters/DoesNotExist.gd",
		"zoneId": "wild_west",
		"source": "overworld_event",
	}, catalog, Locations)
	_check(!sceneManager.launchShootout(invalid), "an invalid request never transitions")
	_check(!sceneManager.hasPendingShootout(), "an invalid request leaves no pending context")

	sceneManager.change_scene("overworld")
	_check(await _awaitSceneKey("overworld"), "the Overworld loads for the launch test")
	await get_tree().process_frame
	await get_tree().process_frame
	var overworld = sceneManager.get_current_scene()
	var originPlayer = overworld.get_node_or_null("Actors/PlayerOverworldActor")
	_check(originPlayer != null, "the Overworld player exists")
	var originPosition: Vector2 = originPlayer.global_position if originPlayer != null else Vector2.ZERO

	var request = RequestScript.make({
		"encounterPath": WILD_WEST_RAIDERS,
		"zoneId": "wild_west",
		"source": "overworld_event",
		"sourceId": "fight_cache_raiders",
		"progression": { "band": "early" },
		"trailState": Locations.exportState(),
		"seed": 2468,
	}, catalog, Locations)
	_check(request.isValid(), "the production request validates")
	_check(sceneManager.launchShootout(request), "the router accepts the request")
	_check(sceneManager.hasPendingShootout(), "the router keeps a pending return context")
	var repeated = RequestScript.make({
		"encounterPath": WILD_WEST_RAIDERS, "zoneId": "wild_west", "source": "overworld_event",
	}, catalog, Locations)
	_check(!sceneManager.launchShootout(repeated), "a second launch during transition is rejected")

	_check(await _awaitSceneKey("shootout"), "the Shootout scene loads")
	var shootout = sceneManager.get_current_scene()
	_check(shootout.encounterName == "Wild West Raiders", "the selected encounter initializes instead of the debug fallback")
	_check(shootout.encounterRequest != null and shootout.encounterRequest.encounterPath == WILD_WEST_RAIDERS, "the Shootout consumes the request once")
	_check(shootout.encounterZoneId == "wild_west" and shootout.encounterSourceId == "fight_cache_raiders", "the Shootout keeps request context")
	_check(shootout.encounterSeed == 2468 and shootout.combatRng.seed == 2468, "the request seed drives the combat RNG")
	_check(Shootout.pendingRequest == null, "the global pending request is cleared after consumption")

	# Simulate the acknowledged end screen; the router owns the return.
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
	_check(await _awaitSceneKey("overworld"), "the result returns to the launch origin")
	_check(!sceneManager.hasPendingShootout(), "the return context is consumed once")
	_check(Shootout.pendingRequest == null, "no pending request survives the return")

	await get_tree().process_frame
	await get_tree().process_frame
	var returned = sceneManager.get_current_scene().get_node_or_null("Actors/PlayerOverworldActor")
	var coordinates = CoordinatesScript.makeHeadless()
	var originChunkTile: Dictionary = coordinates.cellToChunkTile(coordinates.worldToCell(originPosition))
	var expectedPosition: Vector2 = coordinates.chunkTileToWorld(originChunkTile["chunk"], originChunkTile["tile"])
	coordinates.dispose()
	_check(returned != null and returned.global_position.distance_to(expectedPosition) < 0.01, "the player returns to the exact originating tile center")

	# A duplicate late result cannot trigger a second return.
	sceneManager._on_shootout_ended("", {})
	await get_tree().process_frame
	_check(sceneManager.currentSceneKey == "overworld", "a duplicate result is ignored")

	# The failed-launch path clears the request and context.
	var globals = get_node_or_null("/root/Shootout")
	globals.setPendingRequest(request)
	sceneManager._shootoutContext = { "request": request, "origin": {}, "handled": false, "scene": null }
	await sceneManager._abortTransition("shootout")
	_check(globals.pendingRequest == null and !sceneManager.hasPendingShootout(), "a failed Shootout load clears request and context")

	# A valid origin key whose scene path cannot load must still consume the
	# acknowledged result exactly once instead of leaving a pending context.
	sceneManager._shootoutContext = {
		"request": request,
		"origin": { "sceneKey": "pregenerated_location", "location": "Missing Phase A Return" },
		"handled": false,
		"scene": null,
	}
	sceneManager._on_shootout_ended("", { "outcome": "victory" })
	_check(sceneManager.transitioning, "a failed origin return starts its transition")
	_check(await _awaitTransitionEnd(), "the failed origin return finishes without hanging")
	_check(sceneManager.currentSceneKey == "overworld", "a failed origin return keeps the current scene")
	_check(!sceneManager.hasPendingShootout(), "a failed origin return clears the one-shot context")
	_check(Shootout.pendingRequest == null, "a failed origin return leaves no pending request")
	sceneManager._on_shootout_ended("", { "outcome": "victory" })
	_check(!sceneManager.hasPendingShootout(), "a duplicate result cannot reopen a consumed return context")

	# The cleared context must not poison the next legitimate encounter.
	_check(sceneManager.launchShootout(request), "a later valid launch is accepted after a failed return")
	_check(await _awaitSceneKey("shootout"), "the later valid launch loads its Shootout")
	var retryShootout = sceneManager.get_current_scene()
	retryShootout.battleOver = true
	retryShootout.presentFightResults({
		"winningSide": Shootout.TEAM_PLAYER,
		"fled": false,
		"outcome": "victory",
		"party": {},
		"rodeoLoot": {},
		"loot": { "money": 0, "items": [] },
	})
	retryShootout._on_end_screen_continue_pressed()
	_check(await _awaitSceneKey("overworld"), "the later valid launch returns normally")


func _testEventPopupEncounterReturn() -> void:
	print("\n--- Event popup encounter hand-off and exact Overworld return ---")
	if Events.isActive():
		Events.cancelActive()
	Events.resetForNewGame()
	get_tree().paused = false
	Locations.resetForNewGame()
	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	Locations.currentQuest = ""
	OverworldEvents.resetEventState()
	OverworldEvents.rng = _seededRng(424242)
	sceneManager.change_scene("overworld")
	_check(await _awaitSceneKey("overworld"), "the Overworld loads for the popup encounter")
	await get_tree().process_frame
	await get_tree().process_frame
	var overworld = sceneManager.get_current_scene()
	var originPlayer = overworld.get_node_or_null("Actors/PlayerOverworldActor")
	_check(originPlayer != null, "the Overworld player exists before the popup event")
	var originPosition: Vector2 = originPlayer.global_position if originPlayer != null else Vector2.ZERO
	var definition: Dictionary = Events.catalog.getEvent("overworld", "wild_west", "wild_west_cache_raiders")
	_check(!definition.is_empty(), "the production Wild West event resolves from the catalog")
	if Events.isActive():
		Events.cancelActive()
	OverworldEvents.resetEventState()
	OverworldEvents.rng = _seededRng(424242)
	var started: Dictionary = Events.start({
		"surface": "overworld",
		"event_id": "wild_west_cache_raiders",
		"zone_id": "wild_west",
		"source_id": "overworld:wild_west_cache_raiders",
		"origin": { "sceneKey": "overworld" },
		"definition": definition,
		"runtime_context": {
			"zoneId": "wild_west",
			"origin": { "sceneKey": "overworld" },
			"rng": _seededRng(9157),
		},
	})
	_check(bool(started.get("success", false)), "the production Overworld event opens through Events: %s" % str(started))
	if !bool(started.get("success", false)):
		return
	var popup = sceneManager.eventPopup
	await _next_event_frames(3)
	var fightButton := _popup_choice_button(popup, "fight_cache_raiders")
	_check(fightButton != null and popup.isOpen and popup.visible, "the popup renders the production encounter choice")
	_click_event_control(fightButton)
	await _next_event_frames(2)
	_check(Events.isResultHeld() and popup.continueButton.visible, "the real mouse choice holds the encounter result")
	_check(!sceneManager.hasPendingShootout(), "the Shootout waits for explicit Continue")
	_click_event_control(popup.continueButton)
	await _next_event_frames(2)
	_check(sceneManager.hasPendingShootout(), "mouse Continue hands the encounter to SceneManager")
	_check(await _awaitSceneKey("shootout"), "the popup encounter opens the Shootout")
	var shootout = sceneManager.get_current_scene()
	_check(shootout != null and shootout.encounterSource == "overworld_event", "the Shootout keeps the overworld_event source")
	_check(str(shootout.encounterSourceId) == "overworld:wild_west_cache_raiders:fight_cache_raiders", "the Shootout keeps the production event source id")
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
	_check(await _awaitSceneKey("overworld"), "the popup encounter returns to the Overworld")
	await get_tree().process_frame
	await get_tree().process_frame
	var returned = sceneManager.get_current_scene().get_node_or_null("Actors/PlayerOverworldActor")
	var coordinates = CoordinatesScript.makeHeadless()
	var originChunkTile: Dictionary = coordinates.cellToChunkTile(coordinates.worldToCell(originPosition))
	var expectedPosition: Vector2 = coordinates.chunkTileToWorld(originChunkTile["chunk"], originChunkTile["tile"])
	coordinates.dispose()
	_check(returned != null and returned.global_position.distance_to(expectedPosition) < 0.01, "the popup encounter returns the player to the exact originating tile")
	_check(!Events.isActive(), "the popup encounter event session is closed after the return")
	_check(!popup.visible and !popup.isOpen, "the popup encounter presentation is closed after the return")
	_check(!get_tree().paused, "the popup encounter flow releases tree pause after the return")
	_check(!sceneManager.hasPendingShootout(), "the popup encounter consumes its return context once")


func _popup_choice_button(popup, choiceId: String) -> Button:
	for child in popup.choiceList.get_children():
		if child is Button and str(child.get_meta("choice_id", "")) == choiceId:
			return child
	return null


func _click_event_control(control: Control) -> void:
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


func _next_event_frames(count: int) -> void:
	for _index in count:
		await get_tree().process_frame


func _testFailedReturnQuestResultOnce() -> void:
	print("\n--- Failed origin return applies a quest result once ---")
	var catalog = load(PRODUCTION_QUEST_CATALOG)
	_check(catalog != null and Quests.loadCatalog(catalog), "the production quest catalog loads for the failure route")
	Quests.resetForNewGame()
	_check(Quests.startQuest(QUEST_ID), "the failure route starts the prologue quest")
	for objectiveId in ["find_gwyneth", "find_aiyana", "find_manuel"]:
		_check(Quests.completeObjective(QUEST_ID, objectiveId), "%s advances before the failure route" % objectiveId)

	var request = RequestScript.make({
		"encounterPath": LITTLEHILL_APPROACH,
		"zoneId": "kipley_wilds",
		"source": "quest",
		"sourceId": "%s:find_morrison" % QUEST_ID,
		"progression": { "questId": QUEST_ID, "objectiveId": "find_morrison", "band": "early" },
		"trailState": Locations.exportState(),
		"seed": 9753,
	}, ZoneCatalogScript.new(), Locations)
	_check(request.isValid(), "the quest failure request validates")
	sceneManager.change_scene("overworld")
	_check(await _awaitSceneKey("overworld"), "the Overworld loads for the quest failure route")

	var questSignals: Array[String] = []
	var recordQuest := func(questId: String) -> void:
		questSignals.append(questId)
	Quests.questStateChanged.connect(recordQuest)
	sceneManager._shootoutContext = {
		"request": request,
		"origin": { "sceneKey": "pregenerated_location", "location": "Missing Phase A Quest Return" },
		"handled": false,
		"scene": null,
	}
	sceneManager._on_shootout_ended("", { "outcome": "victory" })
	_check(await _awaitTransitionEnd(), "the quest result finishes its failed return")
	var applied := questSignals.size()
	_check(applied == 1, "the failed return applies the quest result once")
	_check(Quests.getCurrentObjectiveId(QUEST_ID) == "regroup_pistoleros_of_santa_rose", "the failed return still commits the acknowledged objective")
	sceneManager._on_shootout_ended("", { "outcome": "victory" })
	_check(questSignals.size() == applied, "a duplicate callback cannot apply the quest result twice")
	Quests.questStateChanged.disconnect(recordQuest)


func _testLocationAmbushRoute() -> void:
	print("\n--- Location ambush launch and same-position return ---")
	var catalog = ZoneCatalogScript.new()
	Locations.currentQuest = ""
	Locations.currentLocation = "Lazysprings"
	sceneManager.change_scene("pregenerated_location", { "location": "Lazysprings" })
	_check(await _awaitSceneKey("pregenerated_location"), "Lazysprings loads for the Location ambush")
	await get_tree().process_frame
	var location = sceneManager.get_current_scene()
	var player = location.get_node_or_null("Entities/Actors/PlayerActor")
	_check(player != null, "the Location actor exists before the ambush")
	if player == null:
		return
	var authoredLocation = SceneReferencesScript.locationRoot(location)
	_check(authoredLocation != null and (authoredLocation == location or location.is_ancestor_of(authoredLocation)), "SceneReferences resolves the authored Location root")
	_check(SceneReferencesScript.locationPlayer(location) == player, "SceneReferences resolves the Location player through SceneManager")
	var originPosition: Vector2 = Vector2(123.5, 456.25)
	player.global_position = originPosition
	await get_tree().physics_frame

	var request = RequestScript.make({
		"encounterPath": WILD_WEST_RAIDERS,
		"zoneId": "wild_west",
		"source": "location_ambush",
		"sourceId": "location_ambush_phase_a",
		"progression": { "band": "early" },
		"trailState": Locations.exportState(),
		"seed": 8642,
	}, catalog, Locations)
	_check(request.isValid(), "the Location ambush request validates")
	_check(sceneManager.launchShootout(request), "the router accepts the Location ambush")
	_check(await _awaitSceneKey("shootout"), "the Location ambush loads the Shootout")
	var shootout = sceneManager.get_current_scene()
	_check(shootout.encounterSource == "location_ambush", "the Shootout keeps the Location ambush source")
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
	_check(await _awaitSceneKey("pregenerated_location"), "the Location ambush returns to its origin Location")
	await get_tree().process_frame
	await get_tree().process_frame
	var returned = sceneManager.get_current_scene().get_node_or_null("Entities/Actors/PlayerActor")
	_check(returned != null and returned.global_position.distance_to(originPosition) < 0.01, "the Location ambush returns to the exact origin position")
	_check(!sceneManager.hasPendingShootout(), "the Location ambush return context is consumed once")


func _testQuestEncounterProgression() -> void:
	print("\n--- Quest encounter launch and objective progression ---")
	var catalog = load(PRODUCTION_QUEST_CATALOG)
	_check(catalog != null, "the production quest catalog loads")
	_check(Quests.loadCatalog(catalog), "the production quest catalog is valid")
	Quests.resetForNewGame()
	_check(Quests.startQuest(QUEST_ID), "the prologue quest starts")
	for objectiveId in ["find_gwyneth", "find_aiyana", "find_manuel"]:
		_check(Quests.completeObjective(QUEST_ID, objectiveId), "%s advances the quest" % objectiveId)
	_check(Quests.isObjectiveAvailable(QUEST_ID, "find_morrison"), "the Shootout objective is current")

	var progression := {
		"questId": QUEST_ID,
		"objectiveId": "find_morrison",
		"band": "early",
	}
	var requestOptions := {
		"encounterPath": LITTLEHILL_APPROACH,
		"zoneId": "kipley_wilds",
		"source": "quest",
		"sourceId": "%s:find_morrison" % QUEST_ID,
		"origin": { "sceneKey": "overworld" },
		"progression": progression,
		"trailState": Locations.exportState(),
		"seed": 357,
	}
	var trigger = load("res://Location/Entities/Quest/QuestEncounterTrigger.tscn").instantiate()
	add_child(trigger)
	trigger.playerNearby = true
	_check(trigger.canActivate(), "the production trigger is active for its available objective")

	var questRequest = RequestScript.make(requestOptions, ZoneCatalogScript.new(), Locations)
	_check(questRequest.isValid(), "the quest encounter request validates")

	sceneManager._applyQuestEncounterResult(questRequest, {
		"winningSide": Shootout.TEAM_ENEMY, "fled": false, "outcome": "defeat", "party": {},
	})
	_check(Quests.isObjectiveAvailable(QUEST_ID, "find_morrison"), "a defeat leaves the objective current")
	sceneManager._applyQuestEncounterResult(questRequest, {
		"winningSide": Shootout.TEAM_PLAYER, "fled": true, "outcome": "fled", "party": {},
	})
	_check(Quests.isObjectiveAvailable(QUEST_ID, "find_morrison"), "a flight leaves the objective current")

	sceneManager.change_scene("overworld")
	_check(await _awaitSceneKey("overworld"), "the Overworld loads for the quest launch")
	await get_tree().process_frame
	await get_tree().process_frame
	_check(sceneManager.launchShootout(questRequest), "SceneManager launches the quest encounter")
	_check(await _awaitSceneKey("shootout"), "the quest encounter scene loads")
	var shootout = sceneManager.get_current_scene()
	_check(shootout.encounterName == "Littlehill Approach", "the authored quest encounter initializes")
	_check(shootout.encounterSource == "quest", "the Shootout keeps its quest source")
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
	_check(await _awaitSceneKey("overworld"), "the quest result returns to the Overworld")
	_check(Quests.getCurrentObjectiveId(QUEST_ID) == "regroup_pistoleros_of_santa_rose", "the acknowledged victory completes the quest objective")
	_check(!Quests.isObjectiveAvailable(QUEST_ID, "find_morrison"), "the completed objective does not remain current")

	# A repeated command is idempotent even when it bypasses the one-shot router.
	Quests.completeObjective(QUEST_ID, "find_morrison")
	_check(Quests.getCurrentObjectiveId(QUEST_ID) == "regroup_pistoleros_of_santa_rose", "a repeated quest-encounter result cannot regress progression")
	_check(!trigger.canActivate(), "the completed quest trigger no longer activates")
	trigger.free()


func _prepareSelectedFormation() -> void:
	Party.resetForNewGame()
	Party.setInventoryManagementAllowed(true)
	for memberKey in ["Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"]:
		Party.recruitMember(memberKey)
	Party.toggleActorAtFormationPosition("Morrison Branson", 1)
	Party.toggleActorAtFormationPosition("Aiyana", 2)
	_check(Party.formation == ["Morrison Branson", "Aiyana", "Walker Langley", "Manuel Cárdenas"], "the test formation selects a custom four and benches Gwyneth, got %s" % [Party.formation])


func _checkSelectedFormation(shootout: Node) -> void:
	var actual := {}
	for indexedName in shootout.turnManager.shootoutActors.get(Shootout.TEAM_PLAYER, {}):
		var actor = shootout.getActor(str(indexedName))
		if actor != null:
			actual[str(actor.actorName)] = shootout.turnManager.getActorPosition(str(indexedName))
	var expected := {
		"Morrison Branson": 1,
		"Aiyana": 2,
		"Walker Langley": 3,
		"Manuel Cárdenas": 4,
	}
	_check(actual == expected, "the real Shootout spawns the selected four at their formation columns, got %s" % [actual])
	_check(!actual.has("Gwyneth Remington"), "the benched fifth member does not spawn in the Shootout")


func _seededRng(value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = value
	return rng


func _choice_named(eventData: Dictionary, choiceId: String) -> Dictionary:
	for stepValue in eventData.get("steps", {}).values():
		if !(stepValue is Dictionary):
			continue
		for choice in (stepValue as Dictionary).get("choices", []):
			if choice is Dictionary and str((choice as Dictionary).get("id", "")) == choiceId:
				return choice
	return {}


func _awaitSceneKey(sceneKey: String, maxFrames := 900) -> bool:
	for _index in maxFrames:
		if sceneManager.currentSceneKey == sceneKey && !sceneManager.transitioning:
			return true
		await get_tree().process_frame
	return false


func _awaitTransitionEnd(maxFrames := 900) -> bool:
	for _index in maxFrames:
		if !sceneManager.transitioning:
			return true
		await get_tree().process_frame
	return false


func _cleanup() -> void:
	OverworldEvents.encounterLauncher = Callable()
	OverworldEvents.overworldProvider = null
	OverworldEvents.resetEventState()
	Party.resetForNewGame()
	Locations.resetForNewGame()
	Quests.resetForNewGame()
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
	await get_tree().process_frame
	await get_tree().create_timer(0.1).timeout


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)