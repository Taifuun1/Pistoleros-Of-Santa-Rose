extends Node

## Seeded B3.5c-2 regression for generated herb reachability
## (Docs/System Design/Iterative/Generated Location Polish.md).
##
## Generates the three small herb layouts from independent seeds, validates every
## required border, recorded safe arrival and interactable source, and proves the
## same seed reconstructs the same source ids. Run as TestHerbReachability.tscn.

const HerbScene = preload("res://Location/Location Generation/BankRobberyHerb/BankRobberyHerb.tscn")
const Reachability = preload("res://Location/Location Generation/Chunk Generation/ChunkReachability.gd")
const CHUNK_SIZE := Vector2i(32, 64)
const LAYOUT := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)]
const CASES := [
	{ "definition": "BankRobberyHerb1", "seed": 3481914202 },
	{ "definition": "BankRobberyHerb1", "seed": 707 },
	{ "definition": "BankRobberyHerb2", "seed": 918273 },
	{ "definition": "BankRobberyHerb2", "seed": 424242 },
	{ "definition": "BankRobberyHerb3", "seed": 55 },
	{ "definition": "BankRobberyHerb3", "seed": 9001 },
]

var failures := 0


func _ready() -> void:
	Locations.resetForNewGame()
	GeneratedLocations.releaseAllStaticSessions()
	await _run()
	GeneratedLocations.releaseAllStaticSessions()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _run() -> void:
	var first: Dictionary = await _generate("BankRobberyHerb1", 3481914202, "Herb Reachability Repeat")
	_check(bool(first.valid), "the recorded departure seed keeps every border, arrival and herb reachable: %s" % str(first.errors))
	var replay: Dictionary = await _generate("BankRobberyHerb1", 3481914202, "Herb Reachability Repeat")
	_check(bool(replay.valid), "the replayed seed keeps every border, arrival and herb reachable: %s" % str(replay.errors))
	_check(first.sources == replay.sources, "the same session seed reconstructs the same reachable source ids")
	_check(int(first.get("maxAttempt", 0)) == int(replay.get("maxAttempt", 0)), "the same seed reproduces the same post-processing retry depth")

	for caseValue in CASES:
		var entry: Dictionary = caseValue
		var result: Dictionary = await _generate(
			str(entry.definition), int(entry.seed), "Herb Reachability %d" % int(entry.seed))
		_check(bool(result.valid), "%s seed %d is fully reachable: %s" % [
			str(entry.definition), int(entry.seed), str(result.errors),
		])


func _generate(definitionId: String, seedValue: int, locationId: String) -> Dictionary:
	GeneratedLocations.releaseStaticSession(locationId)
	var session = GeneratedLocations.ensureStaticSession(
		locationId, definitionId, "Clearwater Grove", CHUNK_SIZE, Vector2i.ZERO)
	if session == null:
		return { "valid": false, "errors": ["no session"], "sources": [], "maxAttempt": 0 }
	session.sessionSeed = seedValue
	session.setLayout(LAYOUT)
	GeneratedLocations.setLayout(locationId, LAYOUT)
	Locations.currentLocation = locationId

	var map = HerbScene.instantiate()
	add_child(map)
	await get_tree().process_frame
	map.initScene({ "location": locationId })
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline and (!map.isResumeReady() or map.generatedChunks.size() < LAYOUT.size()):
		await get_tree().process_frame
	if !map.isResumeReady() or map.generatedChunks.size() < LAYOUT.size():
		map.queue_free()
		await map.tree_exited
		GeneratedLocations.releaseStaticSession(locationId)
		return { "valid": false, "errors": ["generation timeout"], "sources": [], "maxAttempt": 0 }

	var errors: Array[String] = Reachability.layoutErrors(map.generatedChunks, LAYOUT, CHUNK_SIZE)
	var overview = map.get_node_or_null("LocationOverviewMap")
	if overview == null or map.getOverviewMap() != overview:
		errors.append("overview is not bound to the herb Location")
	elif overview.session != map.session:
		errors.append("overview does not use the herb session")
	var kinds := {}
	for chunk in LAYOUT:
		for entry in map.generatedChunks[chunk].get("vegetation", []):
			var kind := str(entry.get("kind", ""))
			kinds[kind] = int(kinds.get(kind, 0)) + 1
	for flavourKind in ["bush", "large_bush", "flower"]:
		if int(kinds.get(flavourKind, 0)) <= 0:
			errors.append("missing flavour vegetation: " + flavourKind)
	var maxAttempt := 0
	for sampleValue in map.buildStats:
		maxAttempt = maxi(maxAttempt, int((sampleValue as Dictionary).get("attempt", 0)))
	for node in map.get_node("Entities/Interactables").get_children():
		var herbId = node.get("herbId")
		if herbId is String and !herbId.is_empty() and !node.is_in_group("revealable"):
			errors.append("herb interactable is not revealable")
	var sources := []
	for chunk in LAYOUT:
		var placements: Dictionary = map.generatedChunks[chunk].get("interactables", {})
		for sourceValue in placements:
			sources.append(str(sourceValue))
	sources.sort()
	map.queue_free()
	await map.tree_exited
	GeneratedLocations.releaseStaticSession(locationId)
	return { "valid": errors.is_empty(), "errors": errors, "sources": sources, "maxAttempt": maxAttempt }


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
