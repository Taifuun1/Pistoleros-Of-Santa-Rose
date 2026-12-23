extends Node

## Seeded B3.5c-2 regression for generated herb reachability
## (Docs/System Design/Iterative/Generated Location Polish.md).
##
## Generates Clearwater Grove's production layout from independent seeds, then
## validates every required border, recorded safe arrival and interactable source
## in the generated entry neighborhood. The same seed must reconstruct the same
## source ids. Run as TestHerbReachability.tscn.

const HerbScene = preload("res://Location/Location Generation/Clearwater Grove Expedition/ClearwaterGroveExpedition.tscn")
const Reachability = preload("res://Location/Location Generation/Chunk Generation/ChunkReachability.gd")
const LayoutGenerationScript = preload("res://Location/Location Generation/LocationMapLayoutGeneration.gd")
const HerbDataScript = preload("res://Data/Herbs/HerbData.gd")
const CHUNK_SIZE := Vector2i(32, 64)
const HERB_IDS := ["bee_balm", "st_johns_wort", "yarrow"]
const CASES := [
	{ "definition": "ClearwaterGroveExpedition", "seed": 3481914202 },
	{ "definition": "ClearwaterGroveExpedition", "seed": 707 },
	{ "definition": "ClearwaterGroveExpedition", "seed": 918273 },
	{ "definition": "ClearwaterGroveExpedition", "seed": 424242 },
	{ "definition": "ClearwaterGroveExpedition", "seed": 55 },
	{ "definition": "ClearwaterGroveExpedition", "seed": 9001 },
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
	var first: Dictionary = await _generate("ClearwaterGroveExpedition", 3481914202, "Herb Reachability Repeat")
	_check(bool(first.valid), "the recorded departure seed keeps every border, arrival and herb reachable: %s" % str(first.errors))
	var replay: Dictionary = await _generate("ClearwaterGroveExpedition", 3481914202, "Herb Reachability Repeat")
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
	Locations.currentLocation = locationId

	var map = HerbScene.instantiate()
	add_child(map)
	await get_tree().process_frame
	map.initScene({ "location": locationId })
	var deadline := Time.get_ticks_msec() + 45000
	while Time.get_ticks_msec() < deadline and (!map.isResumeReady() or map.generatedChunks.size() <= 1 or !map.isGenerationIdle()):
		await get_tree().process_frame
	if !map.isResumeReady() or map.generatedChunks.size() <= 1 or !map.isGenerationIdle():
		map.queue_free()
		await map.tree_exited
		GeneratedLocations.releaseStaticSession(locationId)
		return { "valid": false, "errors": ["generation timeout"], "sources": [], "maxAttempt": 0 }

	var generated: Array = map.generatedChunks.keys()
	var errors: Array[String] = Reachability.layoutErrors(map.generatedChunks, generated, CHUNK_SIZE)
	if map.session == null or map.session.layoutChunks.size() <= 3:
		errors.append("herb Location did not generate Clearwater Grove's production layout")
	elif !_matchesClearwaterLayout(map.session):
		errors.append("herb Location layout differs from Clearwater Grove's production layout")
	var herbTotals := {}
	var sourceHerbIds := {}
	for chunk in generated:
		var perChunk := {}
		var placements: Dictionary = map.generatedChunks[chunk].get("interactables", {})
		for sourceValue in placements:
			var placement: Dictionary = placements[sourceValue]
			var herbId := str(placement.get("herbId", ""))
			if herbId.is_empty():
				continue
			perChunk[herbId] = int(perChunk.get(herbId, 0)) + 1
			herbTotals[herbId] = int(herbTotals.get(herbId, 0)) + 1
			sourceHerbIds[str(sourceValue)] = herbId
		for herbId in HERB_IDS:
			var count := int(perChunk.get(herbId, 0))
			var bounds: Array = HerbDataScript.getChunkSpawnCount(herbId)
			if bounds.size() != 2 or count < int(bounds[0]) or count > int(bounds[1]):
				errors.append("%s herb %s count %d is outside its rarity range %s" % [str(chunk), herbId, count, str(bounds)])
	for herbId in HERB_IDS:
		if int(herbTotals.get(herbId, 0)) <= 0:
			errors.append("missing herb across generated chunks: " + herbId)
	var overview = map.get_node_or_null("LocationOverviewMap")
	if overview == null or map.getOverviewMap() != overview:
		errors.append("overview is not bound to the herb Location")
	elif overview.session != map.session:
		errors.append("overview does not use the herb session")
	var kinds := {}
	for chunk in generated:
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
		if herbId is String and !herbId.is_empty():
			var nodeSourceId := str(node.get("sourceId"))
			if sourceHerbIds.has(nodeSourceId) and str(herbId) != str(sourceHerbIds[nodeSourceId]):
				errors.append("rendered herb %s does not match its recorded placement %s" % [str(herbId), str(sourceHerbIds[nodeSourceId])])
			if node.is_in_group("revealable"):
				errors.append("herb interactable is hidden by the player reveal group")
			if _uses_player_reveal_material(node):
				errors.append("herb interactable uses the player reveal material")
	var sources := []
	for chunk in generated:
		var placements: Dictionary = map.generatedChunks[chunk].get("interactables", {})
		for sourceValue in placements:
			sources.append(str(sourceValue))
	sources.sort()
	map.queue_free()
	await map.tree_exited
	GeneratedLocations.releaseStaticSession(locationId)
	return { "valid": errors.is_empty(), "errors": errors, "sources": sources, "maxAttempt": maxAttempt }


func _matchesClearwaterLayout(session) -> bool:
	var expected: Array = LayoutGenerationScript.generateLayoutForDefinition(
		"ClearwaterGrove", session.rngFor("layout", Vector2i.ZERO))
	if expected.size() != session.layoutChunks.size():
		return false
	var expectedSet := {}
	for chunk in expected:
		expectedSet[Vector2i(chunk)] = true
	for chunk in session.layoutChunks:
		if !expectedSet.has(Vector2i(chunk)):
			return false
	return true


func _uses_player_reveal_material(node: Node) -> bool:
	if node is CanvasItem:
		var material = (node as CanvasItem).material as ShaderMaterial
		if material != null and material.shader != null:
			if material.shader.resource_path == "res://Shaders/PlayerReveal.gdshader":
				return true
	for child in node.get_children():
		if _uses_player_reveal_material(child):
			return true
	return false



func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
