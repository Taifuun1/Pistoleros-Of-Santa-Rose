extends SceneTree

## Pure post-processor validation
## (Docs/System Design/Iterative/Generated Location Polish.md §6.4).

const Processor = preload("res://Location/Location Generation/Chunk Generation/ChunkPostProcessor.gd")
const Characterization = preload("res://Location/Location Generation/Test/GenerationCharacterization.gd")
const SessionScript = preload("res://Location/Location Generation/GeneratedLocationSession.gd")
const CLEARWATER_DEFINITION := "res://Data/Location Generation/ClearwaterGrove.gd"
const SMALL := Vector2i(24, 48)
const LARGE := Vector2i(32, 64)
const LAYOUT := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)]

var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_testProductionCommands()
	_testRouteWeights()
	_testRouteClearance()
	_testVegetationKinds()
	_testVegetationGroundFilter()
	_testHerbCapacityGrowth()
	_testDeterminismAndOrder()
	_testGlobalRngIsolation()
	_testConcurrentCalls()
	print("")
	if failures == 0:
		print("ALL CHECKS PASSED")
	else:
		print("%d CHECK(S) FAILED" % failures)
	quit(failures)


func _testProductionCommands() -> void:
	print("--- Production commands execute as pure data ---")
	var small := _processChunk(Vector2i.ZERO, SMALL, 424242, "small")
	if _check(bool(small.get("success", false)), "24x48 post-processing succeeds: %s" % str(small.get("errors", []))):
		var record: Dictionary = small.record
		_check(_hasAllPlayableCells(record.tiles, SMALL), "24x48 record contains every playable cell")
		_check(record.get("openBorders", {}).has("top"), "24x48 record has authored border states")
		_check(!record.get("arrivalTiles", {}).is_empty(), "24x48 record has validated arrivals")
		_check(record.get("generationType", "") == "forest", "the selected generation type is recorded")
		_check(int(record.get("generationVersion", -1)) == SessionScript.GENERATION_VERSION, "the generation contract version is recorded")
		_check(!record.get("interactables", {}).is_empty(), "reachable interactables are recorded")
		_check(record.has("requiredPathTiles"), "carved route tiles are recorded")
		_check(record.get("entrySpawn", null) is Vector2i, "the entry spawn is recorded")
		for tileValue in record.get("requiredPathTiles", []):
			_check(int(record.tiles.get(Vector2i(tileValue), -1)) == 1, "every recorded route tile is ground")
		var corridor := {}
		for tileValue in record.get("requiredPathTiles", []):
			corridor[Vector2i(tileValue)] = true
		for centerValue in record.get("routeCenterlineTiles", []):
			var center := Vector2i(centerValue)
			_check(corridor.has(center + Vector2i.LEFT) or corridor.has(center + Vector2i.RIGHT), "route centerline %s has a lateral companion" % str(center))

	var sparse := _processChunk(Vector2i.ZERO, SMALL, 424243, "sparse", "sparse forest")
	_check(bool(sparse.get("success", false)), "cleanUpTile generation processes: %s" % str(sparse.get("errors", [])))

	var large := _processChunk(Vector2i.ZERO, LARGE, 424242, "large")
	if _check(bool(large.get("success", false)), "32x64 post-processing succeeds: %s" % str(large.get("errors", []))):
		var record: Dictionary = large.record
		_check(_hasAllPlayableCells(record.tiles, LARGE), "32x64 record contains every playable cell")
		for border in ["left", "right", "top", "bottom"]:
			var openBorder = record.openBorders.get(border, null)
			if openBorder == null:
				continue
			for tileValue in openBorder.tiles:
				_check(_insideGrid(Vector2i(tileValue), LARGE), "32x64 %s border cell stays in bounds" % border)
			_check(_insideGrid(Vector2i(openBorder.halfwayTile), LARGE), "32x64 %s halfway stays in bounds" % border)


func _testRouteWeights() -> void:
	print("\n--- Route costs prefer ground and exclude walls ---")
	var processor = Processor.new()
	processor.chunkSize = Vector2i(4, 4)
	processor.chunk = {
		"tiles": {
			Vector2i(0, 0): 1,
			Vector2i(1, 0): 2,
			Vector2i(2, 0): 0,
			Vector2i(3, 0): 3,
		},
		"openBorders": {},
		"interactables": {},
	}
	_check(is_equal_approx(processor._routeCost(1), 1.0), "ground costs 1")
	_check(is_equal_approx(processor._routeCost(2), 4.0), "trees cost 4")
	_check(is_equal_approx(processor._routeCost(0), 8.0), "water costs 8")
	_check(is_equal_approx(processor._routeCost(3), 0.0), "walls are not carvable")
	var graph: AStar2D = processor._makeWeightedGraph()
	_check(graph.has_point(processor._id(Vector2i(0, 0))), "ground joins the weighted graph")
	_check(graph.has_point(processor._id(Vector2i(1, 0))), "trees join the weighted graph")
	_check(graph.has_point(processor._id(Vector2i(2, 0))), "water joins the weighted graph")
	_check(!graph.has_point(processor._id(Vector2i(3, 0))), "walls stay out of the weighted graph")
	_check(is_equal_approx(graph.get_point_weight_scale(processor._id(Vector2i(1, 0))), 4.0), "tree weight is applied")
	_check(is_equal_approx(graph.get_point_weight_scale(processor._id(Vector2i(2, 0))), 8.0), "water weight is applied")


func _testRouteClearance() -> void:
	print("\n--- Route clearance prefers existing ground and rejects walls ---")
	var processor = Processor.new()
	processor.chunkSize = Vector2i(8, 8)
	var tiles := {}
	for x in 8:
		for y in 8:
			tiles[Vector2i(x, y)] = 1
	tiles[Vector2i(1, 2)] = 2
	tiles[Vector2i(3, 3)] = 2
	tiles[Vector2i(4, 4)] = 3
	tiles[Vector2i(5, 4)] = 3
	tiles[Vector2i(3, 4)] = 3
	processor.chunk = { "tiles": tiles }
	var path := PackedVector2Array([Vector2(2, 2), Vector2(2, 3)])
	var corridor := { Vector2i(2, 2): true, Vector2i(2, 3): true }
	var clearance := {}
	processor._clearRouteSide(path, 0, corridor, clearance)
	_check(corridor.has(Vector2i(3, 2)), "the even-row route keeps its already-ground right side")
	_check(!corridor.has(Vector2i(1, 2)), "the tree side is not needlessly cleared")
	processor._clearRouteSide(path, 1, corridor, clearance)
	_check(corridor.has(Vector2i(1, 3)), "the odd-row route chooses the cheaper left side")
	_check(!corridor.has(Vector2i(3, 3)), "the tree side stays untouched")
	var wallPath := PackedVector2Array([Vector2(4, 4)])
	processor._clearRouteSide(wallPath, 0, corridor, clearance)
	_check(!corridor.has(Vector2i(3, 4)) and !corridor.has(Vector2i(5, 4)), "walls are never used as clearance")
	_check(processor._routeSides(path, 0, Vector2i(2, 2)) == [Vector2i.LEFT, Vector2i.RIGHT], "even parity controls a straight tangent tie")
	var turned := PackedVector2Array([Vector2(2, 2), Vector2(3, 2)])
	_check(processor._routeSides(turned, 0, Vector2i(2, 2))[0] == Vector2i.RIGHT, "a rightward tangent prioritizes its right side")


func _testVegetationKinds() -> void:
	print("\n--- Vegetation categories produce deterministic record kinds ---")
	var treeProcessor = _vegetationProcessor(2)
	treeProcessor.recordVegetation(_vegetationRules({
		"treeChance": 100, "treeKind": "tree", "treeSprites": ["Birch1"],
	}))
	_check(treeProcessor.chunk.vegetation.size() == 16, "tree category records every tree cell")
	_check(_allKind(treeProcessor.chunk.vegetation, "tree", true, "Birch1"), "trees remain blocking with their configured sprite")

	var bushProcessor = _vegetationProcessor(2)
	bushProcessor.recordVegetation(_vegetationRules({
		"bushChance": 100, "largeBushChance": 0, "bushKind": "bush", "bushSprites": ["Bush1"],
	}))
	_check(bushProcessor.chunk.vegetation.size() == 16, "bush category records decorative bushes")
	_check(_allKind(bushProcessor.chunk.vegetation, "bush", false, "Bush1"), "small bushes are non-blocking with their configured sprite")
	_check(_allTilesEqual(bushProcessor.chunk.tiles, 1), "small bushes become ground")

	var largeProcessor = _vegetationProcessor(2)
	largeProcessor.recordVegetation(_vegetationRules({
		"bushChance": 100, "largeBushChance": 100, "largeBushKind": "large_bush", "largeBushSprites": ["BushLarge1"],
	}))
	_check(_allKind(largeProcessor.chunk.vegetation, "large_bush", true, "BushLarge1"), "large bushes remain blocking with their configured sprite")

	var clearingProcessor = _vegetationProcessor(2)
	clearingProcessor.recordVegetation(_vegetationRules({
		"clearingChance": 100, "flowerChance": 0,
	}))
	_check(clearingProcessor.chunk.vegetation.is_empty(), "clearings emit no vegetation record")
	_check(_allTilesEqual(clearingProcessor.chunk.tiles, 1), "clearings become ground")

	var flowerProcessor = _vegetationProcessor(1)
	flowerProcessor.recordVegetation(_vegetationRules({
		"flowerChance": 100, "flowerKind": "flower", "flowerSprites": ["FlowerSmallBlue"],
	}))
	_check(flowerProcessor.chunk.vegetation.size() == 16, "flowers sample eligible ground")
	_check(_allKind(flowerProcessor.chunk.vegetation, "flower", false, "FlowerSmallBlue"), "flowers are non-blocking decorations with their configured sprite")


func _vegetationProcessor(tileId: int):
	var processor = Processor.new()
	processor.chunkSize = Vector2i(4, 4)
	var tiles := {}
	for x in 4:
		for y in 4:
			tiles[Vector2i(x, y)] = tileId
	processor.chunk = {
		"tiles": tiles,
		"generationType": "forest",
		"openBorders": {},
		"interactables": {},
	}
	processor.arrivalTiles = {}
	processor.generationVariables = {}
	processor.chunkGenerationTypes = {}
	processor.instanceId = "vegetation-test"
	processor.rng = RandomNumberGenerator.new()
	processor.rng.seed = 7711
	return processor


func _vegetationRules(overrides: Dictionary) -> Dictionary:
	var rules := {
		"treeKind": "tree", "bushKind": "bush", "largeBushKind": "large_bush", "flowerKind": "flower",
		"treeChance": 0, "bushChance": 0, "clearingChance": 0, "largeBushChance": 0, "flowerChance": 0,
		"treeSprites": [], "bushSprites": [], "largeBushSprites": [], "flowerSprites": [],
	}
	for key in overrides:
		rules[key] = overrides[key]
	return rules


func _testVegetationGroundFilter() -> void:
	print("\n--- Ground-based decorations survive the cleared-vegetation filter ---")
	var processor = _vegetationProcessor(1)
	processor.chunk.tiles = {
		Vector2i(0, 0): 1,
		Vector2i(1, 0): 1,
		Vector2i(2, 0): 2,
		Vector2i(3, 0): 1,
	}
	processor.chunk.vegetation = [
		{ "tile": Vector2i(0, 0), "kind": "bush", "blocking": false },
		{ "tile": Vector2i(1, 0), "kind": "flower", "blocking": false },
		{ "tile": Vector2i(2, 0), "kind": "tree", "blocking": true },
		{ "tile": Vector2i(3, 0), "kind": "large_bush", "blocking": true },
	]
	processor._filterClearedVegetation()
	var remaining: Array = processor.chunk.vegetation
	_check(remaining.size() == 3, "ground decorations survive and a stale blocking record is removed")
	var kinds := []
	for entry in remaining:
		kinds.append(str(entry.kind))
	_check(kinds.has("bush") and kinds.has("flower") and kinds.has("tree"), "the filter keeps every intentional flavour kind")


func _testHerbCapacityGrowth() -> void:
	print("\n--- Reachable herb capacity grows deterministically ---")
	var first = _capacityProcessor()
	var second = _capacityProcessor()
	var requests := [{ "count": [2, 20] }]
	first._ensureReachableInteractableCapacity(requests)
	second._ensureReachableInteractableCapacity(requests)
	_check(first.reachabilityValid, "capacity growth succeeds: %s" % str(first.errors))
	_check(first._eligibleCapacityCount() >= 20, "capacity growth reaches the requested reachable candidates (%d)" % first._eligibleCapacityCount())
	var cleared := 0
	for value in first.chunk.tiles.values():
		if int(value) == 1:
			cleared += 1
	_check(cleared >= 20, "capacity growth clears enough blocking trees (%d ground cells)" % cleared)
	_check(first.chunk.tiles == second.chunk.tiles, "the same growth input clears the same deterministic frontier")


func _capacityProcessor():
	var processor = Processor.new()
	processor.chunkSize = Vector2i(8, 8)
	var tiles := {}
	for x in 8:
		for y in 8:
			tiles[Vector2i(x, y)] = 2
	tiles[Vector2i(3, 3)] = 1
	processor.chunk = { "tiles": tiles, "openBorders": {}, "interactables": {} }
	processor.arrivalTiles = {}
	processor.reachableGround = { Vector2i(3, 3): true }
	processor._reachabilityAnchor = Vector2i(3, 3)
	return processor


func _allKind(records: Array, kind: String, blocking: bool, sprite: String = "") -> bool:
	for value in records:
		var entry: Dictionary = value
		if str(entry.get("kind", "")) != kind or bool(entry.get("blocking", false)) != blocking:
			return false
		if !sprite.is_empty() and str(entry.get("sprite", "")) != sprite:
			return false
	return true


func _allTilesEqual(tiles: Dictionary, tileId: int) -> bool:
	for value in tiles.values():
		if int(value) != tileId:
			return false
	return true


func _testDeterminismAndOrder() -> void:
	print("\n--- Replay and order independence ---")
	var replay := _processChunk(Vector2i.ZERO, SMALL, 880011, "replay")
	var replayAgain := _processChunk(Vector2i.ZERO, SMALL, 880011, "replay")
	_check(Characterization.canonical(replay) == Characterization.canonical(replayAgain), "the same solved tiles, spec and RNG replay exactly")

	var first := _processChunk(Vector2i(1, 0), SMALL, 880011, "neighbor")
	var entryAfterNeighbor := _processChunk(Vector2i.ZERO, SMALL, 880011, "entry")
	_check(bool(first.get("success", false)) and bool(entryAfterNeighbor.get("success", false)), "neighboring chunks process")
	var entryBeforeNeighbor := _processChunk(Vector2i.ZERO, SMALL, 880011, "entry")
	_check(
		Characterization.canonical(entryAfterNeighbor.record) == Characterization.canonical(entryBeforeNeighbor.record),
		"processing order does not change a chunk record"
	)


func _testGlobalRngIsolation() -> void:
	print("\n--- Global randomness is not involved ---")
	seed(1)
	var first := _processChunk(Vector2i(0, 1), SMALL, 771122, "global")
	seed(999999)
	var second := _processChunk(Vector2i(0, 1), SMALL, 771122, "global")
	_check(bool(first.get("success", false)) and bool(second.get("success", false)), "both global-RNG runs process")
	_check(Characterization.canonical(first) == Characterization.canonical(second), "changing the global RNG does not change the result")

func _testConcurrentCalls() -> void:
	print("\n--- Independent processor instances are thread-safe ---")
	var expectedEntry := _processChunk(Vector2i.ZERO, LARGE, 310044, "test")
	var expectedNeighbor := _processChunk(Vector2i(1, 0), LARGE, 310044, "test")
	var jobs := []
	for position in [Vector2i.ZERO, Vector2i(1, 0)]:
		var job := Job.new()
		job.processor = Processor.new()
		job.solvedTiles = _groundTiles(LARGE)
		job.buildSpec = _buildSpec(position, LARGE, 310044)
		job.generationType = "forest"
		job.rng = _rng(position, 310044)
		jobs.append(job)
	var taskIds := []
	for job in jobs:
		taskIds.append(WorkerThreadPool.add_task(job.run, false, "post-process test %s" % str(job.buildSpec.chunkPosition)))
	for taskId in taskIds:
		WorkerThreadPool.wait_for_task_completion(taskId)
	_check(bool(jobs[0].result.get("success", false)) and bool(jobs[1].result.get("success", false)), "both concurrent processors succeed")
	_check(Characterization.canonical(jobs[0].result) == Characterization.canonical(expectedEntry), "the concurrent entry record matches its serial result")
	_check(Characterization.canonical(jobs[1].result) == Characterization.canonical(expectedNeighbor), "the concurrent neighbor record matches its serial result")


func _processChunk(
	position: Vector2i,
	size: Vector2i,
	seedValue: int,
	instanceSuffix: String,
	generationType: String = "forest"
) -> Dictionary:
	return Processor.new().process(
		_groundTiles(size),
		_buildSpec(position, size, seedValue, instanceSuffix),
		generationType,
		_rng(position, seedValue),
		0
	)


func _buildSpec(position: Vector2i, size: Vector2i, seedValue: int, instanceSuffix: String = "test") -> Dictionary:
	var definition = load(CLEARWATER_DEFINITION).new()
	var spec := {
		"chunkPosition": position,
		"chunkSize": size,
		"layoutChunks": LAYOUT.duplicate(),
		"entryChunk": Vector2i.ZERO,
		"entryBorder": "top",
		"generationVariables": definition.generationVariables.duplicate(true),
		"chunkGenerationTypes": definition.chunkGenerationTypes.duplicate(true),
		"inputSetId": "Clearwater Grove",
		"instanceId": "test:%d:%s" % [seedValue, instanceSuffix],
		"chunkSeed": hash([position, seedValue, instanceSuffix]),
		"generationVersion": SessionScript.GENERATION_VERSION,
		"noiseOrigin": Vector2i.ZERO,
	}
	definition.free()
	return spec


func _rng(position: Vector2i, seedValue: int) -> RandomNumberGenerator:
	var taskRng := RandomNumberGenerator.new()
	taskRng.seed = hash(["post", position, seedValue])
	return taskRng


func _groundTiles(size: Vector2i) -> Dictionary:
	var tiles := {}
	for x in size.x:
		for y in size.y:
			tiles[Vector2i(x, y)] = 1
	return tiles


func _hasAllPlayableCells(tiles: Dictionary, size: Vector2i) -> bool:
	for x in size.x:
		for y in size.y:
			if !tiles.has(Vector2i(x, y)):
				return false
	return true


func _insideGrid(cell: Vector2i, size: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < size.x and cell.y < size.y


func _check(condition: bool, message: String) -> bool:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
	return condition


class Job extends RefCounted:
	var processor
	var solvedTiles: Dictionary
	var buildSpec: Dictionary
	var generationType := ""
	var rng: RandomNumberGenerator
	var result: Dictionary = {}

	func run() -> void:
		result = processor.process(solvedTiles, buildSpec, generationType, rng, 0)

