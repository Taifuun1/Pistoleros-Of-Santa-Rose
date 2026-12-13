extends Node

## Headless integration test for the real WFC pipeline.
##
## Reads a real location's TileMap inputs through WFCInputCreation (main thread),
## builds a WFCModel via WFCModelBuilder, then runs WFCSolver on many chunks and
## asserts:
## - the solved grid still matches the characterized 24x48 chunk size,
## - every cell in the grid has a value,
## - values are within a sane tileset id range,
## - the precomputed propagator is symmetric across opposite directions,
## - deterministic output for a fixed seed,
## - the per-chunk output digests match Tests/WFCChunkBaseline.json,
## - no exceptions.
## Prints PASS/FAIL lines plus a per-chunk timing baseline and quits.

const LOCATION := "Clearwater Grove"
const CHUNK_COUNT := 30
const BASELINE_PATH := "res://Tests/WFCChunkBaseline.json"
const CHARACTERIZED_CHUNK_SIZE := Vector2i(24, 48)
const MIN_TILE := 0
const MAX_TILE := 3

const GenerationCharacterization = preload("res://Location/Location Generation/Test/GenerationCharacterization.gd")


func _ready() -> void:
	var allPassed := true
	allPassed = await _testRealLocation() and allPassed
	print("WFC INTEGRATION TEST: ", "ALL PASSED" if allPassed else "FAILURES PRESENT")
	get_tree().quit(0 if allPassed else 1)


func _testRealLocation() -> bool:
	var inputCreation = load("res://Location/Location Generation/Wave Function Collapse/WFCInputCreation.tscn").instantiate()
	add_child(inputCreation)
	await inputCreation.addInputs(LOCATION)
	var patterns: Array = inputCreation.assignInputsForInputSet()
	inputCreation.removeInputs()
	inputCreation.queue_free()

	if patterns.is_empty():
		print("real: FAIL no patterns extracted for %s" % LOCATION)
		return false

	var model := WFCModelBuilder.build(patterns)
	print("real: %d unique patterns for %s, gridSize %s" % [model.patternCount, LOCATION, str(WaveFunctionCollapse.gridSize)])

	var ok := true
	ok = _checkCharacterizedChunkSize() and ok
	ok = _checkPropagatorSymmetry(model) and ok

	var gridSize: Vector2i = WaveFunctionCollapse.gridSize
	var expectedCells := gridSize.x * gridSize.y
	var minTile := 1 << 30
	var maxTile := -(1 << 30)
	var totalUs := 0
	var digests := {}

	for i in CHUNK_COUNT:
		var chunkPos := Vector2i(i % 6, i / 6)
		var chunkSeed := WFCSolver.makeSeed(LOCATION, chunkPos, WaveFunctionCollapse.baseSeed)
		var solver := WFCSolver.new(model, gridSize, chunkSeed)
		var start := Time.get_ticks_usec()
		var tiles := solver.run()
		totalUs += Time.get_ticks_usec() - start

		if tiles.size() != expectedCells:
			print("real: FAIL chunk %s produced %d cells (expected %d)" % [str(chunkPos), tiles.size(), expectedCells])
			return false
		for x in gridSize.x:
			for y in gridSize.y:
				var key := Vector2i(x, y)
				if not tiles.has(key):
					print("real: FAIL missing cell %s in chunk %s" % [str(key), str(chunkPos)])
					return false
				var v: int = tiles[key]
				if v < MIN_TILE or v > MAX_TILE:
					print("real: FAIL out-of-range tile %d at %s in chunk %s" % [v, str(key), str(chunkPos)])
					return false
				minTile = mini(minTile, v)
				maxTile = maxi(maxTile, v)
		digests[str(chunkPos)] = GenerationCharacterization.digestTiles(tiles, Vector2i.ZERO, gridSize - Vector2i.ONE)

	var averageSolveMs := (totalUs / float(CHUNK_COUNT)) / 1000.0
	print("real: PASS (%d chunks, tile ids %d..%d, avg %.3f ms/chunk)" % [
		CHUNK_COUNT, minTile, maxTile, averageSolveMs
	])

	# Determinism: same seed -> identical grid.
	var seedA := WFCSolver.makeSeed(LOCATION, Vector2i(3, 3), WaveFunctionCollapse.baseSeed)
	var runA := WFCSolver.new(model, gridSize, seedA).run()
	var runB := WFCSolver.new(model, gridSize, seedA).run()
	for key in runA:
		if runA[key] != runB[key]:
			print("real: FAIL non-deterministic output at %s" % str(key))
			return false
	print("determinism (real model): PASS")

	ok = _compareBaseline(model, gridSize, digests, averageSolveMs) and ok
	return ok


## The duplicated runtime dimension sources are pinned to the characterized
## chunk size until generation variables become the single dimension source.
func _checkCharacterizedChunkSize() -> bool:
	var ok := true
	if WaveFunctionCollapse.gridSize != CHARACTERIZED_CHUNK_SIZE:
		print("real: FAIL WaveFunctionCollapse.gridSize is %s, characterized as %s" % [
			str(WaveFunctionCollapse.gridSize), str(CHARACTERIZED_CHUNK_SIZE)
		])
		ok = false
	if HelperVariables.locationChunkSize != CHARACTERIZED_CHUNK_SIZE:
		print("real: FAIL HelperVariables.locationChunkSize is %s, characterized as %s" % [
			str(HelperVariables.locationChunkSize), str(CHARACTERIZED_CHUNK_SIZE)
		])
		ok = false
	if ok:
		print("chunk size: PASS (%s)" % str(CHARACTERIZED_CHUNK_SIZE))
	return ok


func _checkPropagatorSymmetry(model: WFCModel) -> bool:
	for d in WFCModel.DIRECTIONS.size():
		var opposite: int = WFCModel.OPPOSITE[d]
		for a in model.patternCount:
			for b in model.propagator[d][a]:
				# b is compatible after a in direction d, so a must be
				# compatible after b in the opposite direction.
				if not (a in model.propagator[opposite][b]):
					print("symmetry: FAIL b=%d in prop[%d][%d] but a=%d missing from prop[%d][%d]" % [b, d, a, a, opposite, b])
					return false
	print("symmetry: PASS (propagator symmetric across opposite directions)")
	return true


## @param digests per-chunk tile digests keyed by the canonical chunk position.
func _compareBaseline(model: WFCModel, gridSize: Vector2i, digests: Dictionary, averageSolveMs: float) -> bool:
	var characterization := {
		"location": LOCATION,
		"chunkSize": "%dx%d" % [gridSize.x, gridSize.y],
		"baseSeed": WaveFunctionCollapse.baseSeed,
		"patternCount": model.patternCount,
		"chunkDigests": digests,
	}
	var signature := GenerationCharacterization.digest(characterization)
	var stored := GenerationCharacterization.readBaseline(BASELINE_PATH)
	if stored.is_empty():
		var baseline := {
			"formatVersion": GenerationCharacterization.FORMAT_VERSION,
			"signature": signature,
			"characterization": characterization,
			"timings": { "averageSolveMs": snappedf(averageSolveMs, 0.1) },
		}
		if !GenerationCharacterization.writeBaseline(BASELINE_PATH, baseline):
			return false
		print("baseline: RECORDED WFC output baseline for %s at %s" % [LOCATION, BASELINE_PATH])
		return true

	var ok := true
	if int(stored.get("formatVersion", -1)) != GenerationCharacterization.FORMAT_VERSION:
		print("baseline: FAIL unsupported fixture format %s" % str(stored.get("formatVersion")))
		ok = false
	var storedCharacterization = stored.get("characterization", {})
	if !(storedCharacterization is Dictionary) or storedCharacterization.is_empty():
		print("baseline: FAIL the fixture has no characterization payload")
		return false
	if str(storedCharacterization.get("location", "")) != LOCATION:
		print("baseline: FAIL the fixture was recorded for %s" % str(storedCharacterization.get("location")))
		ok = false
	var storedChunkSize := str(storedCharacterization.get("chunkSize", ""))
	if storedChunkSize != str(characterization.chunkSize):
		print("baseline: FAIL the fixture was recorded at %s, now %s; delete %s to record the new size" % [
			storedChunkSize, str(characterization.chunkSize), BASELINE_PATH
		])
		ok = false
	if int(storedCharacterization.get("patternCount", 0)) != model.patternCount:
		print("baseline: FAIL pattern count is now %d, fixture recorded %s" % [
			model.patternCount, str(storedCharacterization.get("patternCount"))
		])
		ok = false
	var storedDigests = storedCharacterization.get("chunkDigests", {})
	if !(storedDigests is Dictionary):
		print("baseline: FAIL the fixture has no chunk digests")
		return false
	var changed := 0
	for chunkKey in digests:
		if str(storedDigests.get(chunkKey, "")) == digests[chunkKey]:
			continue
		if changed < 5:
			print("baseline: FAIL chunk %s digests differ (fixture %s, now %s)" % [
				chunkKey, str(storedDigests.get(chunkKey, "missing")), digests[chunkKey]
			])
		changed += 1
	if changed > 0:
		print("baseline: %d chunk digest(s) changed; delete %s to record the new output" % [changed, BASELINE_PATH])
		ok = false
	if ok:
		print("baseline: PASS (%d chunk digests match, recorded avg %.1f ms/chunk)" % [
			digests.size(), float(stored.get("timings", {}).get("averageSolveMs", 0.0))
		])
	return ok


