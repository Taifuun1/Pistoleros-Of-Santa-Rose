extends SceneTree

## Headless validation for the deterministic generated-Location session and its
## static owner (Docs/System Design/Iterative/Generated Location Polish.md §5).
## Run with: godot --headless --script res://Tests/TestGeneratedLocationSession.gd

const SessionScript = preload("res://Location/Location Generation/GeneratedLocationSession.gd")
const GeneratedLocationsScript = preload("res://Globals/GeneratedLocations.gd")
const DEFINITION_SIZES := {
	"res://Data/Location Generation/ClearwaterGrove.gd": Vector2i(32, 64),
	"res://Data/Location Generation/DonnafolkCave.gd": Vector2i(32, 64),
	"res://Data/Location Generation/WestFieldMines.gd": Vector2i(32, 64),
	"res://Data/Location Generation/ClearwaterGroveExpedition.gd": Vector2i(32, 64),
}

var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	testSeededGeneration()
	testLayoutAndDiscovery()
	testDiscoverySignal()
	testDepletion()
	testDefinitionDimensions()
	testChunkRecordVersioning()
	testChunkEvents()
	testSnapshotRoundTrip()
	testSnapshotRejections()
	testStaticOwnership()

	print("")
	if failures == 0:
		print("ALL CHECKS PASSED")
	else:
		print("%d CHECK(S) FAILED" % failures)
	quit(failures)


func testSeededGeneration() -> void:
	print("--- Session seeds are deterministic per purpose and chunk ---")
	var session = _session()
	session.sessionSeed = 991122
	var first := _draw(session, "post", Vector2i(1, 2), 8)
	var replay := _draw(session, "post", Vector2i(1, 2), 8)
	_check(first == replay, "the same purpose and chunk replay the same draws")
	_check(session.rngFor("post", Vector2i(1, 2)).seed == session.seedFor("post", Vector2i(1, 2)), "rngFor uses the exposed deterministic seed")
	_check(first != _draw(session, "post", Vector2i(1, 3), 8), "a different chunk draws a different sequence")
	_check(first != _draw(session, "vegetation", Vector2i(1, 2), 8), "a different purpose draws a different sequence")
	var otherSession = _session()
	otherSession.sessionSeed = 991123
	_check(first != _draw(otherSession, "post", Vector2i(1, 2), 8), "a different session seed changes the sequence")


func testLayoutAndDiscovery() -> void:
	print("")
	print("--- Layout order, entry chunk and discovery ---")
	var session = _session()
	session.setLayout([Vector2i(0, 1), Vector2i(0, 0), Vector2i(-1, 0), Vector2i(0, 1)])
	_check(session.layoutChunks == [Vector2i(-1, 0), Vector2i(0, 0), Vector2i(0, 1)], "the layout is deduplicated and sorted, got %s" % str(session.layoutChunks))
	_check(session.currentChunk == Vector2i.ZERO, "the entry chunk becomes the current chunk")
	var neighbors: Dictionary = session.openNeighbors(Vector2i(0, 0))
	_check(neighbors.left == Vector2i(-1, 0) and neighbors.bottom == Vector2i(0, 1), "logical neighbors come from the layout")
	_check(neighbors.right == null and neighbors.top == null, "missing neighbors stay null")
	_check(!session.isDiscovered(Vector2i(0, 0)), "generation alone does not discover a chunk")
	_check(!session.discover(Vector2i(5, 5)), "a chunk outside the layout cannot be discovered")
	_check(session.discover(Vector2i(0, 0)), "a displayed chunk is discovered once")
	_check(!session.discover(Vector2i(0, 0)), "a repeated discovery reports no change")


func testDiscoverySignal() -> void:
	print("")
	print("--- Discovery signals only new persisted chunks ---")
	var session = _session()
	session.setLayout([Vector2i(0, 0), Vector2i(1, 0)])
	var events := []
	session.chunkDiscovered.connect(func(chunk): events.append(chunk))
	_check(!session.discover(Vector2i(5, 5)) and events.is_empty(), "an out-of-layout discovery emits nothing")
	_check(session.discover(Vector2i(0, 0)), "the first in-layout discovery is inserted")
	_check(events == [Vector2i(0, 0)], "a new discovery emits its chunk once")
	_check(!session.discover(Vector2i(0, 0)) and events == [Vector2i(0, 0)], "a repeated discovery emits nothing")
	_check(session.discover(Vector2i(1, 0)) and events == [Vector2i(0, 0), Vector2i(1, 0)], "a second new discovery emits in display order")

	var generated = _session()
	generated.setLayout([Vector2i(0, 0), Vector2i(1, 0)])
	var generatedEvents := []
	generated.chunkDiscovered.connect(func(chunk): generatedEvents.append(chunk))
	generated.setChunkRecord(Vector2i(1, 0), { "tiles": { Vector2i.ZERO: 1 } })
	_check(generatedEvents.is_empty() and !generated.isDiscovered(Vector2i(1, 0)), "generation alone never emits discovery")

	var snapshotSession = _session()
	snapshotSession.setLayout([Vector2i(0, 0), Vector2i(1, 0)])
	snapshotSession.discover(Vector2i(0, 0))
	var state: Dictionary = snapshotSession.exportState()
	var restored = _session()
	var restoredEvents := []
	restored.chunkDiscovered.connect(func(chunk): restoredEvents.append(chunk))
	_check(bool(restored.importState(JSON.parse_string(JSON.stringify(state))).get("success", false)), "a discovered snapshot imports")
	_check(restored.isDiscovered(Vector2i(0, 0)), "the restored session keeps persisted discovery")
	_check(restoredEvents.is_empty(), "restoring discovery emits no new-discovery signal")


func testDepletion() -> void:
	print("")
	print("--- Harvested sources deplete once ---")
	var session = _session()
	_check(!session.markHarvested(""), "an empty source id is refused")
	_check(session.markHarvested("static:x|0,0|3,4"), "a new source is marked harvested")
	_check(!session.markHarvested("static:x|0,0|3,4"), "a repeated source reports no change")
	_check(session.isHarvested("static:x|0,0|3,4"), "the source reads back as harvested")
	_check(!session.isHarvested("other"), "other sources stay available")


func testDefinitionDimensions() -> void:
	print("")
	print("--- Authored definition dimensions ---")
	for path in DEFINITION_SIZES:
		var definition = load(path).new()
		var size: Vector2i = definition.generationVariables.chunkSize
		_check(size == DEFINITION_SIZES[path], "%s authors %s" % [path.get_file(), str(DEFINITION_SIZES[path])])
		definition.free()
	var largeSession = SessionScript.create("Large Test", "ClearwaterGrove", "Clearwater Grove", DEFINITION_SIZES["res://Data/Location Generation/ClearwaterGrove.gd"])
	var herbSession = SessionScript.create("Herb Test", "ClearwaterGroveExpedition", "Clearwater Grove", DEFINITION_SIZES["res://Data/Location Generation/ClearwaterGroveExpedition.gd"])
	_check(largeSession.chunkSize == Vector2i(32, 64), "a new original-Location session is 32x64")
	_check(herbSession.chunkSize == Vector2i(32, 64), "a new herb session uses 32x64")
	_check(_vegetationDefault("res://Data/Location Generation/ClearwaterGrove.gd", "treeKind") == "tree", "grassland uses tree vegetation")
	_check(_vegetationDefault("res://Data/Location Generation/DonnafolkCave.gd", "treeKind") == "mushroom", "the cave retains mushroom vegetation")
	_check(_vegetationDefault("res://Data/Location Generation/WestFieldMines.gd", "bushKind") == "rock", "the mines retain rock vegetation")
	_check(_vegetationPresentation("res://Data/Location Generation/ClearwaterGrove.gd", "tree", "spriteOffset") == Vector2(0, -36), "presentation owns the tree sprite offset")
	_check(_vegetationPresentation("res://Data/Location Generation/DonnafolkCave.gd", "mushroom", "collider") == "tree", "presentation owns mushroom collision choice")
	_check(_vegetationPresentation("res://Data/Location Generation/WestFieldMines.gd", "rock", "reveal") == true, "presentation owns rock reveal eligibility")
	_check(_vegetationPresentation("res://Data/Location Generation/ClearwaterGrove.gd", "large_bush", "spriteOffset") == Vector2(0, -16), "presentation owns the large-bush base offset")


func _vegetationPresentation(path: String, kind: String, key: String):
	var definition = load(path).new()
	var value = definition.generationVariables.get("vegetationPresentation", {}).get(kind, {}).get(key, null)
	definition.free()
	return value


func _vegetationDefault(path: String, key: String) -> String:
	var definition = load(path).new()
	var value := str(definition.generationVariables.get("vegetationDefaults", {}).get(key, ""))
	definition.free()
	return value


func testChunkRecordVersioning() -> void:
	print("")
	print("--- Runtime chunk records are versioned ---")
	var session = _session()
	var record := { "tiles": { Vector2i.ZERO: 1 } }
	session.setChunkRecord(Vector2i.ZERO, record)
	_check(int(record.get("generationVersion", -1)) == SessionScript.GENERATION_VERSION, "stored records receive the current version")
	_check(session.hasChunkRecord(Vector2i.ZERO), "a current record is available")
	session.chunks[Vector2i.ZERO] = { "generationVersion": SessionScript.GENERATION_VERSION - 1, "tiles": {} }
	_check(session.getChunkRecord(Vector2i.ZERO).is_empty(), "a stale record is refused")
	_check(!session.hasChunkRecord(Vector2i.ZERO), "a refused stale record is evicted")
	_check(!session.chunks.has(Vector2i.ZERO), "the stale cache entry is removed")


func testChunkEvents() -> void:
	print("")
	print("--- Persisted chunk arrival plans ---")
	var session = _session()
	session.setLayout([Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)])
	session.currentChunk = Vector2i(0, 0)
	session.discover(Vector2i(0, 0))
	_check(session.getChunkEventState(Vector2i(0, 0)).is_empty(), "a fresh chunk has no arrival record")
	var pending := { "arrival_action": "event", "event_id": "quiet_spring", "allows_shootout": true, "resolved": false }
	_check(bool(session.setChunkEventState(Vector2i(0, 0), pending).get("success", false)), "the first plan is appended")
	var overwriteAttempt: Dictionary = session.setChunkEventState(Vector2i(0, 0), { "arrival_action": "event", "event_id": "other", "allows_shootout": false, "resolved": false })
	_check(!bool(overwriteAttempt.get("success", true)) and str(overwriteAttempt.get("reason", "")) == "already_planned", "an existing plan cannot be overwritten")
	_check(str(session.getChunkEventState(Vector2i(0, 0)).event_id) == "quiet_spring", "the original plan survives a refused overwrite")
	var outsideAttempt: Dictionary = session.setChunkEventState(Vector2i(9, 9), pending)
	_check(!bool(outsideAttempt.get("success", true)) and str(outsideAttempt.get("reason", "")) == "invalid_chunk", "a plan outside the layout is refused as invalid_chunk")
	_check(!session.markChunkEventResolved(Vector2i(0, 0), "other"), "resolution requires the matching event id")
	_check(!session.markChunkArrivalResolved(Vector2i(0, 0), "shootout"), "an event plan cannot resolve as a Shootout")
	_check(session.markChunkEventResolved(Vector2i(0, 0), "quiet_spring"), "the pending event plan resolves once")
	_check(!session.markChunkEventResolved(Vector2i(0, 0), "quiet_spring"), "a repeated resolution is refused")
	_check(bool(session.getChunkEventState(Vector2i(0, 0)).resolved), "the event record reads back resolved")
	var empty_plan := { "arrival_action": "none", "event_id": "", "allows_shootout": false, "resolved": true }
	_check(bool(session.setChunkEventState(Vector2i(1, 0), empty_plan).get("success", false)), "a deliberate no-action plan is recorded resolved")
	_check(bool(session.getChunkEventState(Vector2i(1, 0)).resolved) and str(session.getChunkEventState(Vector2i(1, 0)).arrival_action) == "none", "the no-action record stays resolved")
	_check(!bool(session.setChunkEventState(Vector2i(0, 0), pending).get("success", true)), "a resolved plan remains append-only")
	var direct_plan := { "arrival_action": "shootout", "event_id": "", "allows_shootout": true, "resolved": false }
	_check(bool(session.setChunkEventState(Vector2i(0, 1), direct_plan).get("success", false)), "a direct Shootout plan is appended pending")
	_check(!session.markChunkEventResolved(Vector2i(0, 1), ""), "a direct Shootout cannot resolve through the Event wrapper")
	_check(!session.markChunkArrivalResolved(Vector2i(0, 1), "shootout", "unexpected"), "Shootout resolution rejects an event id")
	_check(session.markChunkArrivalResolved(Vector2i(0, 1), "shootout"), "the pending Shootout plan resolves once")
	_check(!session.markChunkArrivalResolved(Vector2i(0, 1), "shootout"), "a repeated Shootout resolution is refused")

	var validation_session = _session()
	validation_session.setLayout([Vector2i(0, 0), Vector2i(1, 0)])
	var malformed_plans := [
		{ "event_id": "legacy_shape", "allows_shootout": false, "resolved": false },
		{ "arrival_action": "unknown", "event_id": "", "allows_shootout": false, "resolved": true },
		{ "arrival_action": "none", "event_id": "", "allows_shootout": false, "resolved": false },
		{ "arrival_action": "none", "event_id": "", "allows_shootout": true, "resolved": true },
		{ "arrival_action": "none", "event_id": "quiet_spring", "allows_shootout": false, "resolved": true },
		{ "arrival_action": "event", "event_id": "", "allows_shootout": false, "resolved": false },
		{ "arrival_action": "shootout", "event_id": "quiet_spring", "allows_shootout": true, "resolved": false },
		{ "arrival_action": "shootout", "event_id": "", "allows_shootout": false, "resolved": false },
		{ "arrival_action": "event", "event_id": "quiet_spring", "allows_shootout": false, "resolved": false, "extra": true },
		{ "arrival_action": "event", "event_id": 7, "allows_shootout": false, "resolved": false },
	]
	for malformed_plan in malformed_plans:
		var invalidPlan: Dictionary = validation_session.setChunkEventState(Vector2i(1, 0), malformed_plan)
		_check(!bool(invalidPlan.get("success", true)) and str(invalidPlan.get("reason", "")) == "invalid_state", "malformed arrival plan is refused as invalid_state: %s" % str(malformed_plan))

	var exported: Dictionary = session.exportState()
	_check(int(exported.formatVersion) == SessionScript.FORMAT_VERSION and SessionScript.FORMAT_VERSION == 3, "the session snapshot advances to format 3")
	_check(exported.chunkEventStates.has("0,0") and exported.chunkEventStates.has("1,0") and exported.chunkEventStates.has("0,1"), "chunk arrival records export keyed by cell")
	_check(exported.chunkEventStates["0,0"] == { "arrival_action": "event", "event_id": "quiet_spring", "allows_shootout": true, "resolved": true }, "an exported event record carries the four persisted fields")
	_check(exported.chunkEventStates["0,1"] == { "arrival_action": "shootout", "event_id": "", "allows_shootout": true, "resolved": true }, "an exported direct Shootout record carries the four persisted fields")
	var restored = _session()
	_check(bool(restored.importState(JSON.parse_string(JSON.stringify(exported))).get("success", false)), "a format-3 arrival snapshot imports")
	_check(bool(restored.getChunkEventState(Vector2i(0, 0)).resolved) and str(restored.getChunkEventState(Vector2i(0, 0)).event_id) == "quiet_spring", "event resolution survives a JSON round trip")
	_check(bool(restored.getChunkEventState(Vector2i(1, 0)).resolved), "the no-action plan survives a JSON round trip")
	_check(str(restored.getChunkEventState(Vector2i(0, 1)).arrival_action) == "shootout" and bool(restored.getChunkEventState(Vector2i(0, 1)).resolved), "the direct Shootout plan survives a JSON round trip")

	var legacy2: Dictionary = JSON.parse_string(JSON.stringify(exported))
	legacy2.formatVersion = 2
	legacy2.chunkEventStates = {
		"0,0": { "event_id": "quiet_spring", "allows_shootout": true, "resolved": false },
		"1,0": { "event_id": "", "allows_shootout": false, "resolved": true },
	}
	var migrated2 = _session()
	_check(bool(migrated2.importState(legacy2).get("success", false)), "a version-2 snapshot migrates")
	_check(str(migrated2.getChunkEventState(Vector2i(0, 0)).arrival_action) == "event" and str(migrated2.getChunkEventState(Vector2i(0, 0)).event_id) == "quiet_spring" and !bool(migrated2.getChunkEventState(Vector2i(0, 0)).resolved), "format-2 pending Events normalize to pending event actions")
	_check(str(migrated2.getChunkEventState(Vector2i(1, 0)).arrival_action) == "none" and bool(migrated2.getChunkEventState(Vector2i(1, 0)).resolved), "format-2 resolved no-event records normalize to resolved none actions")
	_check(int(migrated2.exportState().formatVersion) == 3, "a migrated format-2 session exports as format 3")

	var legacy: Dictionary = JSON.parse_string(JSON.stringify(exported))
	legacy.formatVersion = 1
	legacy.erase("chunkEventStates")
	var migrated = _session()
	_check(bool(migrated.importState(legacy).get("success", false)), "a version-1 snapshot migrates")
	_check(migrated.chunkEventStates.is_empty() and int(migrated.exportState().formatVersion) == 3, "legacy import starts with an empty format-3 arrival map")

	var malformed := [
		{ "chunkEventStates": [] },
		{ "chunkEventStates": { "9,9": { "arrival_action": "shootout", "event_id": "", "allows_shootout": true, "resolved": false } } },
		{ "chunkEventStates": { "0,0": { "arrival_action": "shootout", "event_id": "unexpected", "allows_shootout": true, "resolved": false } } },
		{ "chunkEventStates": { "0,0": { "arrival_action": "shootout", "event_id": "", "allows_shootout": false, "resolved": false } } },
		{ "chunkEventStates": { "0,0": { "arrival_action": "none", "event_id": "", "allows_shootout": false, "resolved": false } } },
		{ "chunkEventStates": { "0,0": { "arrival_action": "event", "event_id": "", "allows_shootout": false, "resolved": false } } },
		{ "chunkEventStates": { "0,0": { "arrival_action": "event", "event_id": "quiet_spring", "allows_shootout": "no", "resolved": false } } },
		{ "chunkEventStates": { "0,0": { "arrival_action": "event", "event_id": "quiet_spring", "allows_shootout": false, "resolved": false, "extra": true } } },
		{ "chunkEventStates": { "0,0": { "event_id": "quiet_spring", "allows_shootout": false, "resolved": false } } },
	]
	for change in malformed:
		var broken: Dictionary = JSON.parse_string(JSON.stringify(exported))
		for keyValue in change:
			broken[keyValue] = change[keyValue]
		var importAttempt: Dictionary = restored.importState(broken)
		_check(!bool(importAttempt.get("success", true)) and str(importAttempt.get("reason", "")) == "invalid_state", "malformed format-3 arrival state is refused as invalid_state: %s" % [str(change)])
	var legacyWithAction: Dictionary = legacy2.duplicate(true)
	legacyWithAction.chunkEventStates["0,0"]["arrival_action"] = "event"
	_check(!bool(restored.importState(legacyWithAction).get("success", true)), "a version-2 snapshot cannot smuggle a format-3 action field")
	var legacyBadNone: Dictionary = legacy2.duplicate(true)
	legacyBadNone.chunkEventStates["1,0"] = { "event_id": "", "allows_shootout": true, "resolved": true }
	_check(!bool(restored.importState(legacyBadNone).get("success", true)), "malformed legacy no-event state is refused")
	var legacyWithEvents: Dictionary = legacy.duplicate(true)
	legacyWithEvents.chunkEventStates = {}
	_check(!bool(restored.importState(legacyWithEvents).get("success", true)), "a version-1 snapshot cannot smuggle arrival state")
	_check(restored.exportState() == exported, "refused arrival snapshots leave the live session untouched")


func testSnapshotRoundTrip() -> void:
	print("")
	print("--- Snapshot round trip ---")
	var session = _session()
	session.sessionSeed = 424242
	session.setLayout([Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)])
	session.currentChunk = Vector2i(1, 0)
	session.discover(Vector2i(0, 0))
	session.discover(Vector2i(1, 0))
	session.markHarvested("static:x|0,0|3,4")
	var vegetationDraws := _draw(session, "vegetation", Vector2i(1, 0), 6)
	var postSeed: int = session.seedFor("post", Vector2i(1, 0))
	var state: Dictionary = session.exportState()
	var parsed = JSON.parse_string(JSON.stringify(state))
	_check(parsed is Dictionary, "the snapshot survives a JSON round trip")
	var restored = _session()
	var imported: Dictionary = restored.importState(parsed)
	_check(bool(imported.get("success", false)), "the JSON snapshot imports: %s" % str(imported))
	_check(restored.exportState() == state, "the imported session exports the same snapshot")
	_check(restored.hasChunk(Vector2i(1, 0)) and restored.currentChunk == Vector2i(1, 0), "layout and current chunk are restored")
	_check(restored.chunkSize == Vector2i(24, 48), "a legacy 24x48 snapshot keeps its recorded size")
	_check(restored.isDiscovered(Vector2i(0, 0)) and !restored.isDiscovered(Vector2i(0, 1)), "only recorded discoveries are restored")
	_check(restored.isHarvested("static:x|0,0|3,4"), "depletion is restored")
	_check(restored.seedFor("post", Vector2i(1, 0)) == postSeed, "the restored session keeps each chunk's generation seed")
	_check(_draw(restored, "vegetation", Vector2i(1, 0), 6) == vegetationDraws, "the restored session reproduces the vegetation draw sequence")
	_check(restored.chunks.is_empty(), "chunk records are not part of the snapshot")


func testSnapshotRejections() -> void:
	print("")
	print("--- Malformed snapshots are refused without mutation ---")
	var session = _session()
	session.setLayout([Vector2i(0, 0), Vector2i(1, 0)])
	session.currentChunk = Vector2i(0, 0)
	session.discover(Vector2i(0, 0))
	var good: Dictionary = session.exportState()
	var before: Dictionary = session.exportState()

	var wrongVersion := good.duplicate(true)
	wrongVersion.formatVersion = SessionScript.FORMAT_VERSION + 1
	_check(!bool(session.importState(wrongVersion).get("success", true)), "an unsupported snapshot version is refused")

	var missingLayout := good.duplicate(true)
	missingLayout.layoutChunks = []
	_check(!bool(session.importState(missingLayout).get("success", true)), "an empty layout is refused")

	var foreignChunk := good.duplicate(true)
	foreignChunk.currentChunk = "5,5"
	_check(!bool(session.importState(foreignChunk).get("success", true)), "a current chunk outside the layout is refused")

	var strayDiscovery := good.duplicate(true)
	strayDiscovery.discoveredChunks = ["9,9"]
	_check(!bool(session.importState(strayDiscovery).get("success", true)), "discovery outside the layout is refused")

	var duplicateHarvest := good.duplicate(true)
	duplicateHarvest.harvestedInteractableIds = ["a", "a"]
	_check(!bool(session.importState(duplicateHarvest).get("success", true)), "duplicate depletion ids are refused")

	var extraKey := good.duplicate(true)
	extraKey.tiles = {}
	_check(!bool(session.importState(extraKey).get("success", true)), "serialized tile grids are refused")

	_check(session.exportState() == before, "a refused snapshot leaves the session untouched")




func testStaticOwnership() -> void:
	print("")
	print("--- Static session ownership ---")
	var generated = GeneratedLocationsScript.new()
	var expedition := _FakeExpedition.new()
	expedition.owned = ["ClearwaterGroveExpedition1"]
	generated.expeditionProvider = expedition

	var session = generated.ensureStaticSession("Clearwater Grove", "ClearwaterGrove", "Clearwater Grove", Vector2i(24, 48), Vector2i.ZERO)
	_check(session != null, "a static session is created for an unowned Location")
	_check(session.instanceId == "static:clearwater_grove", "the instance id derives from the canonical id, got '%s'" % session.instanceId)
	var seedValue: int = session.sessionSeed
	_check(generated.ensureStaticSession("Clearwater Grove", "ClearwaterGrove", "Clearwater Grove", Vector2i(24, 48), Vector2i.ZERO) == session, "the same Location reuses its session")
	_check(session.sessionSeed == seedValue, "the created seed is kept for the life of the session")
	_check(generated.ensureStaticSession("ClearwaterGroveExpedition1", "ClearwaterGroveExpedition", "Clearwater Grove", Vector2i(24, 48), Vector2i.ZERO) == null, "an expedition-owned Location gets no static session")

	session.setLayout([Vector2i(0, 0), Vector2i(1, 0)])
	generated.setCurrentChunk("Clearwater Grove", Vector2i(1, 0))
	generated.discover("Clearwater Grove", Vector2i(0, 0))
	_check(bool(session.setChunkEventState(Vector2i(0, 0), { "arrival_action": "event", "event_id": "quiet_spring", "allows_shootout": true, "resolved": true }).get("success", false)), "a static session owns its chunk event plan")
	_check(generated.markHarvested("Clearwater Grove", "static:clearwater_grove|0,0|3,4"), "depletion routes to the static session")
	_check(generated.isHarvested("Clearwater Grove", "static:clearwater_grove|0,0|3,4"), "the static owner reads depletion back")
	var metadata: Dictionary = generated.getResumeMetadata("Clearwater Grove")
	_check(metadata.sessionId == session.instanceId and metadata.currentChunk == Vector2i(1, 0), "resume metadata carries the session id and chunk")

	var snapshot: Dictionary = generated.exportState()
	_check(snapshot.sessions.has("Clearwater Grove"), "the static snapshot carries the session")
	var reference = GeneratedLocationsScript.new()
	reference.expeditionProvider = expedition
	_check(bool(reference.importState(JSON.parse_string(JSON.stringify(snapshot))).get("success", false)), "the snapshot imports")
	var restored = reference.getStaticSession("Clearwater Grove")
	_check(restored != null and restored.sessionSeed == seedValue and restored.currentChunk == Vector2i(1, 0), "the restored session keeps its seed and position")
	_check(str(restored.getChunkEventState(Vector2i(0, 0)).event_id) == "quiet_spring" and bool(restored.getChunkEventState(Vector2i(0, 0)).resolved), "the static snapshot restores chunk event plans")

	var foreign: Dictionary = JSON.parse_string(JSON.stringify(snapshot))
	foreign.sessions["Clearwater Grove"].instanceId = "static:somewhere_else"
	_check(!bool(reference.importState(foreign).get("success", true)), "a session with a foreign instance id is refused")
	_check(reference.getStaticSession("Clearwater Grove").instanceId == "static:clearwater_grove", "a refused import leaves the live sessions untouched")

	reference.resetForNewGame()
	_check(reference.exportState().sessions.is_empty(), "New Game clears every static session")

	expedition.free()
	generated.free()
	reference.free()


func _session():
	return SessionScript.create("Test Grove", "TestGrove", "Test Grove", Vector2i(24, 48))


func _draw(session, purpose: String, chunk: Vector2i, count: int) -> Array:
	var rng: RandomNumberGenerator = session.rngFor(purpose, chunk)
	var values := []
	for index in count:
		values.append(rng.randi())
	return values


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)


class _FakeExpedition:
	extends Node

	var owned: Array = []

	func hasLocation(locationId: String) -> bool:
		return owned.has(locationId)
