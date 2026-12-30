extends Node

## Scene-run Phase 2 trigger validation: exact actual-tile Prog cadence, chunk
## first-discovery Fettle (entry/hydration/revisit excluded), Event settlement
## dedupe via Event-owned nonce, and Shootout completion durations.
## Run as TestSupplyTriggers.tscn.

const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const PartyScript = preload("res://Globals/Party.gd")
const LocationsScript = preload("res://Globals/Locations.gd")
const SuppliesScript = preload("res://Globals/Supplies.gd")
const SupplyRulesScript = preload("res://Globals/SupplyRules.gd")
const GeneratedLocationSessionScript = preload("res://Location/Location Generation/GeneratedLocationSession.gd")
const LocationMapBaseScript = preload("res://Location/Location Generation/LocationMapBase.gd")
const EventSessionScript = preload("res://Events/EventSession.gd")
const ResolverScript = preload("res://Events/EventOutcomeResolver.gd")


class FakeEvents:
	extends Node
	signal closed(result: Dictionary)
	var active := false

	func isActive() -> bool:
		return active

	func emit_closed(result: Dictionary) -> void:
		closed.emit(result)


var failures := 0
var context := {}


class TestMap:
	extends "res://Location/Location Generation/LocationMapBase.gd"

	func _beginGeneration() -> void:
		pass


func _ready() -> void:
	context = _make_context()
	_test_tile_distance_conversion()
	_test_prog_cadence()
	_test_overworld_boundary()
	_test_chunk_discovery()
	_test_event_settlement()
	_test_event_session_nonce()
	_test_shootout_completion()
	_cleanup()
	print("")
	if failures == 0:
		print("ALL CHECKS PASSED")
	else:
		print("%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)


func _test_tile_distance_conversion() -> void:
	print("--- Isometric actual tile conversion ---")
	var horizontal: float = SupplyRulesScript.tileDistance(Vector2(24, 0))
	var vertical: float = SupplyRulesScript.tileDistance(Vector2(0, 12))
	var diagonal: float = SupplyRulesScript.tileDistance(Vector2(24, 12))
	var negative: float = SupplyRulesScript.tileDistance(Vector2(-24, -12))
	_check(is_equal_approx(horizontal, 1.0), "Vector2(24, 0) converts to 1 actual tile, got %.4f" % horizontal)
	_check(is_equal_approx(vertical, 1.0), "Vector2(0, 12) converts to 1 actual tile, got %.4f" % vertical)
	_check(is_equal_approx(diagonal, sqrt(2.0)), "Vector2(24, 12) normalizes to sqrt(2) tiles, got %.4f" % diagonal)
	_check(is_equal_approx(negative, sqrt(2.0)), "negative movement is sign-independent")
	_check(SupplyRulesScript.tileDistance(Vector2.ZERO) == 0.0, "zero displacement is invalid")
	_check(SupplyRulesScript.tileDistance(Vector2(257, 0)) == 0.0, "displacement over 256 units is rejected as teleport/return-jump")
	_check(int(SupplyRulesScript.TILES_PER_SUPPLY_TRIGGER) == 20, "SupplyRules exposes TILES_PER_SUPPLY_TRIGGER = 20")


func _test_prog_cadence() -> void:
	print("\n--- Prog: one 50% roll per 20 actual tiles with remainder ---")
	_reset_on_trail()
	var supplies: Node = context.supplies
	var locations: Node = context.locations
	var party: Node = context.party
	_add_supply("apple", 10)
	var zero: Dictionary = supplies.onActualDistance(Vector2.ZERO)
	_check(!bool(zero.get("ok", true)) and str(zero.get("code", "")) == "invalid_distance", "zero displacement is rejected")
	var huge: Dictionary = supplies.onActualDistance(Vector2(257, 0))
	_check(!bool(huge.get("ok", true)) and str(huge.get("code", "")) == "invalid_distance", "over-256 displacement is rejected")
	_check(is_equal_approx(float(supplies.progTravelRemainder), 0.0) and supplies.settledTriggerIds.is_empty(), "invalid distance changes no cadence state")

	var travel_emits := [0]
	var on_travel_supply = func(_snapshot) -> void: travel_emits[0] += 1
	supplies.supplyChanged.connect(on_travel_supply)
	for _step in 19:
		var step: Dictionary = supplies.onActualDistance(Vector2(24, 0))
		_check(bool(step.get("ok", false)) and int(step.get("triggered", -1)) == 0, "a tile before the 20th does not trigger")
	supplies.supplyChanged.disconnect(on_travel_supply)
	_check(travel_emits[0] == 0, "remainder-only travel emits no supplyChanged refresh")
	_check(is_equal_approx(float(supplies.progTravelRemainder), 19.0) and supplies.settledTriggerIds.is_empty(), "19 actual tiles remain banked with no trigger")
	var twentieth: Dictionary = supplies.onActualDistance(Vector2(24, 0))
	_check(bool(twentieth.get("ok", false)) and int(twentieth.get("triggered", 0)) == 1, "the 20th actual tile triggers exactly once")
	_check(is_equal_approx(float(supplies.progTravelRemainder), 0.0), "the trigger subtracts exactly 20 tiles")
	_check(supplies.settledTriggerIds.has("prog:%d:0" % int(supplies.trailDepartureId)), "the first Prog bucket settles under the Trail departure, got %s" % [supplies.settledTriggerIds])
	var replay: Dictionary = supplies.consumeForTrigger("prog", "prog:%d:0" % int(supplies.trailDepartureId))
	_check(bool(replay.get("ok", false)) and str(replay.get("code", "")) == "already_settled" and !bool(replay.get("triggered", true)), "a settled Prog trigger cannot reroll or consume twice")
	for _step in 20:
		supplies.onActualDistance(Vector2(24, 0))
	_check(supplies.settledTriggerIds.has("prog:%d:1" % int(supplies.trailDepartureId)), "the next 20 tiles settle the next bucket once")
	var cached_departure := int(supplies.trailDepartureId)
	_check(bool(supplies.consumeForTrigger("prog", "prog:%d:7" % cached_departure).get("ok", false)), "a direct higher Prog trigger id settles")
	for _step in 20:
		supplies.onActualDistance(Vector2(24, 0))
	_check(supplies.settledTriggerIds.has("prog:%d:8" % cached_departure), "cached Prog bucket allocation continues after an existing high trigger")

	locations.enterTown("Lazysprings")
	var before_off_trail: Dictionary = supplies.exportState()
	var off_trail: Dictionary = supplies.onActualDistance(Vector2(24, 0))
	_check(!bool(off_trail.get("ok", true)) and str(off_trail.get("code", "")) == "off_trail" and supplies.exportState() == before_off_trail, "Off-Trail travel is rejected with no state change")

	locations.startTrail()
	supplies.trailDepartureId = int(locations.trailDepartureId)
	get_tree().paused = true
	var paused_result: Dictionary = supplies.onActualDistance(Vector2(24, 0))
	get_tree().paused = false
	_check(!bool(paused_result.get("ok", true)) and str(paused_result.get("code", "")) == "paused_or_modal", "paused movement is rejected")
	var events: Node = context.events
	events.active = true
	var modal: Dictionary = supplies.onActualDistance(Vector2(24, 0))
	events.active = false
	_check(!bool(modal.get("ok", true)) and str(modal.get("code", "")) == "paused_or_modal", "modal Event movement is rejected")
	_check(party.inventory.size() > 0, "inventory fixture remains intact")


func _test_overworld_boundary() -> void:
	print("\n--- OverworldEvents forwards x/y components without treating raw units as tiles ---")
	_reset_on_trail()
	var supplies: Node = context.supplies
	var locations: Node = context.locations
	var overworld_events = OverworldEvents
	overworld_events.suppliesProvider = supplies
	overworld_events.resetEventState()
	for _step in 20:
		overworld_events.add_distance(Vector2(24, 0))
	_check(is_equal_approx(float(supplies.progTravelRemainder), 0.0) and supplies.settledTriggerIds.has("prog:%d:0" % int(supplies.trailDepartureId)), "20 forwarded x/y deltas trigger Prog once at 20 actual tiles")
	_check(is_equal_approx(float(overworld_events.distance_since_last_event), 480.0), "existing event cadence still accumulates raw displacement units")
	var before_raw: Dictionary = supplies.exportState()
	overworld_events.add_distance(600.0)
	_check(supplies.exportState() == before_raw, "legacy raw float distance never feeds the Supply tile cadence")
	overworld_events.suppliesProvider = null
	overworld_events.resetEventState()
	locations.enterTown("Lazysprings")


func _test_chunk_discovery() -> void:
	print("\n--- Fettle: generated chunk first discovery only ---")
	_reset_on_trail()
	var supplies: Node = context.supplies
	var first: Dictionary = supplies.onChunkFirstDiscovered("session-a", "1,0")
	_check(bool(first.get("ok", false)) and supplies.settledTriggerIds.has("chunk:session-a:1,0"), "first discovery settles by session id and chunk id")
	var repeat: Dictionary = supplies.onChunkFirstDiscovered("session-a", "1,0")
	_check(str(repeat.get("code", "")) == "already_settled" and !bool(repeat.get("triggered", true)), "revisiting the same session chunk cannot roll again")
	var other_chunk: Dictionary = supplies.onChunkFirstDiscovered("session-a", "2,0")
	_check(bool(other_chunk.get("ok", false)) and supplies.settledTriggerIds.has("chunk:session-a:2,0"), "a different chunk in the same session settles independently")
	var other_session: Dictionary = supplies.onChunkFirstDiscovered("session-b", "1,0")
	_check(bool(other_session.get("ok", false)) and supplies.settledTriggerIds.has("chunk:session-b:1,0"), "the same chunk cell in another session settles independently")
	_check(str(supplies.onChunkFirstDiscovered("", "1,0").get("code", "")) == "invalid_ids", "empty session id is rejected")

	# LocationMapBase wiring: initial display/entry, revisit and hydrated import
	# never notify; a real crossing to a newly discovered chunk notifies once.
	var session = GeneratedLocationSessionScript.create("Test Grove", "TestGrove", "Test Grove", Vector2i(24, 48))
	session.sessionSeed = 4242
	session.setLayout([Vector2i(0, 0), Vector2i(1, 0)])
	var map = TestMap.new()
	map.session = session
	map.currentChunk = Vector2i(0, 0)
	add_child(map)
	map._commitCurrentChunk(true)
	_check(not supplies.settledTriggerIds.has("chunk:%s:0,0" % str(session.instanceId)), "initial/entry chunk display never triggers Fettle")
	map.currentChunk = Vector2i(1, 0)
	map._commitCurrentChunk(false)
	_check(supplies.settledTriggerIds.has("chunk:%s:1,0" % str(session.instanceId)), "a newly discovered arrival chunk triggers Fettle once, got %s" % [supplies.settledTriggerIds])
	map._commitCurrentChunk(false)
	_check(supplies.settledTriggerIds.filter(func(id): return str(id) == "chunk:%s:1,0" % str(session.instanceId)).size() == 1, "redisplaying/revisiting the chunk does not trigger again")
	var exported: Dictionary = session.exportState()
	var hydrated = GeneratedLocationSessionScript.new()
	var imported: Dictionary = hydrated.importState(JSON.parse_string(JSON.stringify(exported)))
	_check(bool(imported.get("success", false)), "session snapshot hydrates for the load path")
	map.session = hydrated
	map.currentChunk = Vector2i(1, 0)
	var before_hydrated: int = supplies.settledTriggerIds.size()
	map._commitCurrentChunk(true)
	map._commitCurrentChunk(false)
	_check(supplies.settledTriggerIds.size() == before_hydrated, "hydrated scene load never replays chunk discovery or triggers")
	map.queue_free()


func _test_event_settlement() -> void:
	print("\n--- Kilter: Event settlement dedupe and resolution gate ---")
	_reset_on_trail()
	var supplies: Node = context.supplies
	var accepted_id := "window_1"
	var result: Dictionary = supplies.onEventSettled(accepted_id, { "success": true, "resolution": "committed" })
	_check(bool(result.get("ok", false)) and supplies.settledTriggerIds.has("event:window_1"), "committed Event window settles once")
	_check(supplies.settledTriggerIds.has("event:window_1"), "settled key uses event:<settlementId>, got %s" % [supplies.settledTriggerIds])
	var repeat: Dictionary = supplies.onEventSettled(accepted_id, { "success": true, "resolution": "committed" })
	_check(str(repeat.get("code", "")) == "already_settled", "the same Event settlement id cannot roll twice")
	var abandoned: Dictionary = supplies.onEventSettled("window_2", { "success": true, "resolution": "reward_abandoned" })
	_check(bool(abandoned.get("ok", false)) and supplies.settledTriggerIds.has("event:window_2"), "reward_abandoned Event window counts once")
	var launched: Dictionary = supplies.onEventSettled("window_3", { "success": true, "resolution": "encounter_launched" })
	_check(bool(launched.get("ok", false)) and supplies.settledTriggerIds.has("event:window_3"), "accepted encounter_launched Event window counts once")
	var settled_before: int = supplies.settledTriggerIds.size()
	for ignored in [
		{ "success": true, "resolution": "none" },
		{ "success": true, "resolution": "cancelled" },
		{ "success": true, "resolution": "result_refused" },
		{ "success": false, "resolution": "committed" },
	]:
		var outcome: Dictionary = supplies.onEventSettled("ignored_%d" % settled_before, ignored)
		_check(bool(outcome.get("ok", false)) and str(outcome.get("code", "")) == "ignored_resolution", "non-settling Event outcome is ignored: %s" % str(ignored))
	_check(supplies.settledTriggerIds.size() == settled_before, "cancelled/refused/none/failed Event outcomes never settle a Kilter trigger")

	# Signals through Events.closed -> onEventSettled.
	var events: Node = context.events
	var before_signal: int = supplies.settledTriggerIds.size()
	events.emit_closed({
		"success": true, "resolution": "committed",
		"settlement_nonce": 7, "settlement_id": "event_window_7",
	})
	_check(supplies.settledTriggerIds.size() == before_signal + 1 and supplies.settledTriggerIds.has("event:event_window_7"), "Events.closed forwards the Event-owned settlement id to Supplies")
	events.emit_closed({
		"success": true, "resolution": "none",
		"settlement_nonce": 8, "settlement_id": "event_window_8",
	})
	_check(supplies.settledTriggerIds.size() == before_signal + 1, "Events.closed with a cancelled/none resolution is ignored")


func _test_event_session_nonce() -> void:
	print("\n--- EventSession owns the settled window nonce ---")
	var resolver = ResolverScript.new()
	var commits := []
	var session = EventSessionScript.new()
	session.choiceValidator = func(choice): return resolver.prepare(choice)
	session.commitHandler = func(_eventId, _title, _definition, _choice, _prepared):
		commits.append(true)
		return { "success": true, "kind": "none", "launched": false }
	var definition := {
		"id": "supply_nonce_test", "title": "Nonce", "weight": 1, "start_step": "start",
		"steps": { "start": { "text": "Hi", "image_type": "item", "music": "", "choices": [
			{ "id": "ok", "label": "OK", "result_text": "Done", "outcome": { "kind": "none" } },
		] } },
	}
	var request := {
		"surface": "overworld", "event_id": "supply_nonce_test", "zone_id": "wild_west",
		"source_id": "test:nonce", "origin": { "sceneKey": "overworld" }, "definition": definition,
		"runtime_context": {},
	}
	_check(bool(session.start(request).get("success", false)), "first EventSession window starts")
	var view1: Dictionary = session.getView()
	var id1 := str(view1.get("settlement_id", ""))
	_check(int(view1.get("settlement_nonce", 0)) == 1 and id1.begins_with("event_window_") and id1.ends_with("_1"), "first window includes settlement nonce/id in its view, got %s" % id1)
	session.cancel()
	var closed := []
	session.closed.connect(func(outcome): closed.append(outcome))
	_check(bool(session.start(request).get("success", false)), "second EventSession window starts")
	var view2: Dictionary = session.getView()
	var id2 := str(view2.get("settlement_id", ""))
	_check(int(view2.get("settlement_nonce", 0)) == 2 and id2.ends_with("_2") and id2 != id1, "each new start increments the Event-owned nonce and id")
	session.choose("ok")
	session.acknowledge()
	_check(!closed.is_empty() and str(closed[0].get("settlement_id", "")) == id2 and int(closed[0].get("settlement_nonce", 0)) == 2, "closed outcome carries the same settlement nonce/id")
	session.reset()
	_check(int(session.getView().get("settlement_nonce", 0)) == 0, "New Game reset clears the Event nonce")
	_check(bool(session.start(request).get("success", false)), "a fresh EventSession window starts after reset")
	var after_reset_id := str(session.getView().get("settlement_id", ""))
	_check(int(session.getView().get("settlement_nonce", 0)) == 1 and after_reset_id != id1 and after_reset_id.ends_with("_1"), "new session epochs never reuse persisted event_window ids, got %s vs %s" % [after_reset_id, id1])
	session.cancel()


func _test_shootout_completion() -> void:
	print("\n--- Shootout completion fan-out durations ---")
	_reset_on_trail()
	var supplies: Node = context.supplies
	var locations: Node = context.locations
	var departure := int(locations.trailDepartureId)
	var state: Dictionary = {
		"formatVersion": 1,
		"trailDepartureId": departure,
		"wagonDamageLevel": 0,
		"activeMeal": {
			"sourceId": "meal:1", "definitionId": "camp", "partyLevel": 1,
			"effects": { "mxHp": 4 }, "targetMemberKeys": ["Walker Langley"],
			"remainingTiles": 100.0, "remainingShootouts": 2,
		},
		"activeLeisure": [{
			"sourceId": "leisure:1", "instanceId": "item_1", "definitionId": "whiskey",
			"targetScope": "member", "member": "Walker Langley", "effects": { "sand": 2 },
			"cylinder": {}, "cylinderResult": {}, "remainingShootouts": 1,
		}],
		"progTravelRemainder": 0.0, "settledTriggerIds": [], "rollCounter": 0,
	}
	_check(bool(supplies.importState(state).get("success", false)), "duration fixture imports")
	var first: Dictionary = supplies.onShootoutCompleted("shootout:1", "victory")
	_check(bool(first.get("ok", false)) and bool(first.get("changed", false)), "victory is counted for duration consumers")
	_check(int(supplies.activeMeal.get("remainingShootouts", 0)) == 1 and supplies.activeLeisure.is_empty(), "one completed Shootout decrements Meal and expires Leisure")
	var duplicate: Dictionary = supplies.onShootoutCompleted("shootout:1", "victory")
	_check(str(duplicate.get("code", "")) == "already_handled" and int(supplies.activeMeal.get("remainingShootouts", 0)) == 1, "the same Shootout result id cannot decrement durations twice")
	var second: Dictionary = supplies.onShootoutCompleted("shootout:2", "defeat")
	_check(bool(second.get("expiredMeal", false)) and supplies.activeMeal.is_empty(), "the second Meal Shootout here expires its Shootout counter; defeat counts too")
	# Other accepted outcomes count and invalid outcomes do not.
	var state2: Dictionary = state.duplicate(true)
	state2["activeMeal"]["remainingShootouts"] = 2
	supplies.importState(state2)
	var fled: Dictionary = supplies.onShootoutCompleted("shootout:3", "fled")
	_check(bool(fled.get("changed", false)) and int(supplies.activeMeal.get("remainingShootouts", 0)) == 1 and supplies.activeLeisure.is_empty(), "fled counts once")
	var vamoose: Dictionary = supplies.onShootoutCompleted("shootout:4", "vamoose")
	_check(bool(vamoose.get("changed", false)) and supplies.activeMeal.is_empty(), "Vamoose counts once")
	var ignored: Dictionary = supplies.onShootoutCompleted("shootout:5", "cancelled")
	_check(str(ignored.get("code", "")) == "ignored_outcome" and not bool(ignored.get("changed", true)), "unsupported Shootout outcome never decrements durations")
	_check(str(supplies.onShootoutCompleted("", "victory").get("code", "")) == "invalid_result", "empty Shootout result id is rejected")


func _add_supply(definitionId: String, quantity: int) -> void:
	var catalog = ItemCatalogScript.new()
	context.party.addItems([catalog.makeStackable(definitionId, quantity)])


func _reset_on_trail() -> void:
	var locations: Node = context.locations
	var supplies: Node = context.supplies
	var party: Node = context.party
	locations.resetForNewGame()
	supplies.resetForNewGame()
	party.inventory = []
	party._nextInstanceNumber = 1
	party.money = 200
	for memberValue in party.party.values():
		if memberValue is Dictionary:
			memberValue["beltReservations"] = []
	locations.enterTown("Lazysprings")
	locations.startTrail()
	supplies.trailDepartureId = int(locations.trailDepartureId)


func _make_context() -> Dictionary:
	Locations.resetForNewGame()
	Party.inventory = []
	Party._nextInstanceNumber = 1
	Party.money = 200
	Party.configureInventory(ItemCatalogScript.new())
	var fake_events = FakeEvents.new()
	fake_events.name = "SupplyFakeEvents"
	add_child(fake_events)
	Supplies.bindProviders(Party, Locations, fake_events, Vendors)
	return { "party": Party, "locations": Locations, "supplies": Supplies, "events": fake_events }


func _cleanup() -> void:
	if context.events != null and is_instance_valid(context.events):
		context.events.queue_free()
	Supplies.bindProviders(Party, Locations, Events, Vendors)
	Locations.resetForNewGame()
	Supplies.resetForNewGame()
