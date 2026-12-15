extends SceneTree

## Headless validation for the deterministic generated-Location session and its
## static owner (Docs/System Design/Iterative/Generated Location Polish.md §5).
## Run with: godot --headless --script res://Tests/TestGeneratedLocationSession.gd

const SessionScript = preload("res://Location/Location Generation/GeneratedLocationSession.gd")
const GeneratedLocationsScript = preload("res://Globals/GeneratedLocations.gd")

var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	testSeededGeneration()
	testLayoutAndDiscovery()
	testDepletion()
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


func testDepletion() -> void:
	print("")
	print("--- Harvested sources deplete once ---")
	var session = _session()
	_check(!session.markHarvested(""), "an empty source id is refused")
	_check(session.markHarvested("static:x|0,0|3,4"), "a new source is marked harvested")
	_check(!session.markHarvested("static:x|0,0|3,4"), "a repeated source reports no change")
	_check(session.isHarvested("static:x|0,0|3,4"), "the source reads back as harvested")
	_check(!session.isHarvested("other"), "other sources stay available")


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
	var state: Dictionary = session.exportState()
	var parsed = JSON.parse_string(JSON.stringify(state))
	_check(parsed is Dictionary, "the snapshot survives a JSON round trip")
	var restored = _session()
	var imported: Dictionary = restored.importState(parsed)
	_check(bool(imported.get("success", false)), "the JSON snapshot imports: %s" % str(imported))
	_check(restored.exportState() == state, "the imported session exports the same snapshot")
	_check(restored.hasChunk(Vector2i(1, 0)) and restored.currentChunk == Vector2i(1, 0), "layout and current chunk are restored")
	_check(restored.isDiscovered(Vector2i(0, 0)) and !restored.isDiscovered(Vector2i(0, 1)), "only recorded discoveries are restored")
	_check(restored.isHarvested("static:x|0,0|3,4"), "depletion is restored")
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
	wrongVersion.formatVersion = 2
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
	expedition.owned = ["Herb Trail 1-01"]
	generated.expeditionProvider = expedition

	var session = generated.ensureStaticSession("Clearwater Grove", "ClearwaterGrove", "Clearwater Grove", Vector2i(24, 48), Vector2i.ZERO)
	_check(session != null, "a static session is created for an unowned Location")
	_check(session.instanceId == "static:clearwater_grove", "the instance id derives from the canonical id, got '%s'" % session.instanceId)
	var seedValue: int = session.sessionSeed
	_check(generated.ensureStaticSession("Clearwater Grove", "ClearwaterGrove", "Clearwater Grove", Vector2i(24, 48), Vector2i.ZERO) == session, "the same Location reuses its session")
	_check(session.sessionSeed == seedValue, "the created seed is kept for the life of the session")
	_check(generated.ensureStaticSession("Herb Trail 1-01", "BankRobberyHerb1", "Clearwater Grove", Vector2i(24, 48), Vector2i.ZERO) == null, "an expedition-owned Location gets no static session")

	session.setLayout([Vector2i(0, 0), Vector2i(1, 0)])
	generated.setCurrentChunk("Clearwater Grove", Vector2i(1, 0))
	generated.discover("Clearwater Grove", Vector2i(0, 0))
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
