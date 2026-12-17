extends SceneTree

## Pure validation for the shared staggered gameplay adjacency and reachability
## contract (Docs/System Design/Iterative/Generated Location Polish.md, B3.5c-2).

const Reachability = preload("res://Location/Location Generation/Chunk Generation/ChunkReachability.gd")
const SIZE := Vector2i(8, 10)

var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	testNeighborsFollowRowParity()
	testComponentAndPath()
	testSafeArrival()
	testChunkValidation()
	testAllBorderPairs()
	testDecoratedValidation()
	print("")
	if failures == 0:
		print("ALL CHECKS PASSED")
	else:
		print("%d CHECK(S) FAILED" % failures)
	quit(failures)


func testNeighborsFollowRowParity() -> void:
	print("--- Staggered neighbours follow row parity ---")
	var even: Array[Vector2i] = Reachability.gameplayNeighbors(Vector2i(4, 4))
	var odd: Array[Vector2i] = Reachability.gameplayNeighbors(Vector2i(4, 5))
	_check(_contains(even, Vector2i(3, 3)) and _contains(even, Vector2i(3, 5)), "even rows connect down-left")
	_check(_contains(odd, Vector2i(5, 4)) and _contains(odd, Vector2i(5, 6)), "odd rows connect down-right")
	_check(!_contains(even, Vector2i(5, 4)) and !_contains(odd, Vector2i(3, 4)), "row directions stay distinct")


func testComponentAndPath() -> void:
	print("\n--- Ground components and deterministic paths ---")
	var tiles := _allGround()
	var component := Reachability.reachableGround(tiles, [Vector2i(2, 2)])
	_check(component.size() == SIZE.x * SIZE.y, "one open grid is one gameplay component")
	var path := Reachability.groundPath(tiles, Vector2i(2, 2), Vector2i(5, 7))
	_check(!path.is_empty() and path[0] == Vector2i(2, 2) and path[-1] == Vector2i(5, 7), "a path joins two reachable cells")
	_check(path == Reachability.groundPath(tiles, Vector2i(2, 2), Vector2i(5, 7)), "the same path reconstructs deterministically")
	tiles[Vector2i(4, 6)] = 2
	_check(!Reachability.groundPath(tiles, Vector2i(2, 2), Vector2i(5, 7)).is_empty(), "one blocked tile does not break an open grid")
	for neighbor in Reachability.gameplayNeighbors(Vector2i(5, 7)):
		tiles[neighbor] = 2
	_check(Reachability.groundPath(tiles, Vector2i(2, 2), Vector2i(5, 7)).is_empty(), "isolated ground produces no path")
	_check(!Reachability.reachableGround(tiles, [Vector2i(2, 2)]).has(Vector2i(5, 7)), "isolated ground is not in the component")


func testSafeArrival() -> void:
	print("\n--- Safe arrivals require interior clearance ---")
	var tiles := _allGround()
	_check(!Reachability.isSafeArrival(Vector2i(1, 3), tiles, SIZE), "border-band cells are not safe arrivals")
	tiles[Vector2i(4, 4)] = 2
	tiles[Vector2i(4, 5)] = 2
	_check(!Reachability.isSafeArrival(Vector2i(4, 4), tiles, SIZE), "one-tile pockets are rejected")
	var component := Reachability.reachableGround(tiles, [Vector2i(2, 2)])
	var nearest := Reachability.nearestSafeArrival(component, Vector2i(2, 3), tiles, SIZE)
	_check(nearest.x >= 2 and tiles.get(nearest, -1) == 1 and Reachability.isSafeArrival(nearest, tiles, SIZE), "nearest safe arrival returns a reachable interior tile")


func testChunkValidation() -> void:
	print("\n--- Chunk validation reports disconnected borders and sources ---")
	var tiles := _allGround()
	var record := {
		"tiles": tiles,
		"openBorders": {
			"top": { "tiles": [Vector2i(3, 0), Vector2i(3, 1)], "halfwayTile": Vector2i(3, 0) },
			"bottom": { "tiles": [Vector2i(3, 8), Vector2i(3, 9)], "halfwayTile": Vector2i(3, 9) },
		},
		"arrivalTiles": { "top": Vector2i(3, 2), "bottom": Vector2i(3, 7) },
		"interactables": {
			"source": { "tile": Vector2i(5, 5) },
		},
	}
	_check(Reachability.chunkErrors(Vector2i.ZERO, record, SIZE).is_empty(), "a connected chunk validates")
	tiles[Vector2i(4, 6)] = 2
	tiles[Vector2i(3, 7)] = 2
	_check(!Reachability.chunkErrors(Vector2i.ZERO, record, SIZE).is_empty(), "a broken component is reported")


func testAllBorderPairs() -> void:
	print("\n--- Every border pair validates with a spawn and source ---")
	var borders := {
		"left": { "halfway": Vector2i(0, 4), "arrival": Vector2i(2, 4) },
		"right": { "halfway": Vector2i(7, 4), "arrival": Vector2i(5, 4) },
		"top": { "halfway": Vector2i(4, 0), "arrival": Vector2i(4, 2) },
		"bottom": { "halfway": Vector2i(4, 9), "arrival": Vector2i(4, 7) },
	}
	var pairs := [["left", "right"], ["left", "top"], ["left", "bottom"], ["right", "top"], ["right", "bottom"], ["top", "bottom"]]
	for pairValue in pairs:
		var pair: Array = pairValue
		var openBorders := {}
		var arrivalTiles := {}
		for border in pair:
			var entry: Dictionary = borders[border]
			openBorders[border] = {
				"tiles": [entry.halfway],
				"halfwayTile": entry.halfway,
			}
			arrivalTiles[border] = entry.arrival
		var record := {
			"tiles": _allGround(),
			"openBorders": openBorders,
			"arrivalTiles": arrivalTiles,
			"entrySpawn": Vector2i(3, 5),
			"requiredPathTiles": [],
			"routeCenterlineTiles": [],
			"routeClearanceTiles": [],
			"vegetation": [{ "tile": Vector2i(3, 5), "blocking": false }],
			"interactables": { "source": { "tile": Vector2i(5, 5) } },
		}
		var errors: Array[String] = Reachability.chunkErrors(Vector2i.ZERO, record, SIZE, Vector2i.ZERO)
		_check(errors.is_empty(), "%s-%s border pair validates with a spawn and source: %s" % [
			str(pair[0]), str(pair[1]), str(errors),
		])


func testDecoratedValidation() -> void:
	print("\n--- Decorated records validate clearance and reserved cells ---")
	var tiles := _allGround()
	var record := {
		"tiles": tiles,
		"openBorders": {
			"top": { "tiles": [Vector2i(3, 0), Vector2i(3, 1)], "halfwayTile": Vector2i(3, 0) },
			"bottom": { "tiles": [Vector2i(3, 8), Vector2i(3, 9)], "halfwayTile": Vector2i(3, 9) },
		},
		"arrivalTiles": { "top": Vector2i(3, 2), "bottom": Vector2i(3, 7) },
		"entrySpawn": Vector2i(3, 3),
		"requiredPathTiles": [Vector2i(2, 4), Vector2i(3, 4)],
		"routeCenterlineTiles": [Vector2i(2, 4)],
		"routeClearanceTiles": [Vector2i(3, 4)],
		"vegetation": [],
		"interactables": {},
	}
	_check(Reachability.chunkErrors(Vector2i.ZERO, record, SIZE, Vector2i.ZERO).is_empty(), "a decorated chunk validates")

	var missingClearance := record.duplicate(true)
	missingClearance.requiredPathTiles = [Vector2i(2, 4)]
	missingClearance.routeClearanceTiles = []
	_check(_hasError(Reachability.chunkErrors(Vector2i.ZERO, missingClearance, SIZE), "lateral companion"), "missing route clearance is reported")

	var blockedRoute := record.duplicate(true)
	blockedRoute.vegetation = [{ "tile": Vector2i(2, 4), "blocking": true }]
	_check(_hasError(Reachability.chunkErrors(Vector2i.ZERO, blockedRoute, SIZE), "blocking vegetation occupies route"), "blocking vegetation on a route is reported")

	var reservedSource := record.duplicate(true)
	reservedSource.interactables = {
		"source": { "tile": Vector2i(3, 4) },
	}
	_check(_hasError(Reachability.chunkErrors(Vector2i.ZERO, reservedSource, SIZE), "source source is on a route tile"), "an interactable on a route is reported")

	var duplicateSources := record.duplicate(true)
	duplicateSources.interactables = {
		"a": { "tile": Vector2i(5, 5) },
		"b": { "tile": Vector2i(5, 5) },
	}
	_check(_hasError(Reachability.chunkErrors(Vector2i.ZERO, duplicateSources, SIZE), "interactables overlap"), "overlapping interactables are reported")

	var badSpawn := record.duplicate(true)
	badSpawn.entrySpawn = Vector2i(0, 0)
	_check(_hasError(Reachability.chunkErrors(Vector2i.ZERO, badSpawn, SIZE, Vector2i.ZERO), "entry spawn"), "an unsafe entry spawn is reported")


func _hasError(errors: Array[String], fragment: String) -> bool:
	for message in errors:
		if message.contains(fragment):
			return true
	return false


func _allGround() -> Dictionary:
	var tiles := {}
	for x in SIZE.x:
		for y in SIZE.y:
			tiles[Vector2i(x, y)] = 1
	return tiles


func _contains(values: Array[Vector2i], target: Vector2i) -> bool:
	for value in values:
		if value == target:
			return true
	return false


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
