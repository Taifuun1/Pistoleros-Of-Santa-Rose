extends SceneTree

## Pure geometry validation at both supported Phase E chunk sizes
## (Docs/System Design/Iterative/Generated Location Polish.md §6.2).

const Geometry = preload("res://Location/Location Generation/Chunk Generation/ChunkGeometry.gd")
const LocationTilesetResource = preload("res://Tilesets/LocationTileset.tres")
const SMALL := Vector2i(24, 48)
const LARGE := Vector2i(32, 64)

var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_testBounds()
	_testPlayableWorldBounds()
	_testBorders()
	_testHalfwayTiles()
	_testDirections()
	_testNearestWalkable()
	print("")
	if failures == 0:
		print("ALL CHECKS PASSED")
	else:
		print("%d CHECK(S) FAILED" % failures)
	quit(failures)


func _testBounds() -> void:
	print("--- Grid and padding bounds follow the explicit size ---")
	for sizeValue in [SMALL, LARGE]:
		var size: Vector2i = sizeValue
		_check(Geometry.isInside(Vector2i.ZERO, size), "%s includes the origin" % str(size))
		_check(Geometry.isInside(size - Vector2i.ONE, size), "%s includes its last cell" % str(size))
		_check(!Geometry.isInside(Vector2i(-1, 0), size), "%s rejects negative x" % str(size))
		_check(!Geometry.isInside(Vector2i(size.x, 0), size), "%s rejects x past the grid" % str(size))
		_check(Geometry.playableCorners(size).size() == 4, "%s has four playable corners" % str(size))
		var bounds: Dictionary = Geometry.paddingBounds(size)
		_check(bounds.minimum == Vector2i(-2, -4), "%s uses the authored padding minimum" % str(size))
		_check(bounds.maximum == size - Vector2i.ONE + Vector2i(2, 4), "%s derives the padding maximum" % str(size))
	_check(!Geometry.isInside(Vector2i.ZERO, Vector2i.ZERO), "an unset size rejects every cell")


func _testPlayableWorldBounds() -> void:
	print("\n--- Shared playable world bounds ---")
	var map := TileMap.new()
	map.tile_set = LocationTilesetResource
	root.add_child(map)
	var small: Rect2 = Geometry.playableWorldBounds(map, SMALL)
	_check(small == Rect2(0.0, 0.0, 588.0, 294.0), "24x48 world bounds are (0, 0, 588, 294), got %s" % str(small))
	var large: Rect2 = Geometry.playableWorldBounds(map, LARGE)
	_check(large == Rect2(0.0, 0.0, 780.0, 390.0), "32x64 world bounds are (0, 0, 780, 390), got %s" % str(large))
	map.position = Vector2(40.0, -30.0)
	_check(Geometry.playableWorldBounds(map, SMALL) == Rect2(40.0, -30.0, 588.0, 294.0), "world bounds follow the TileMap global transform")
	map.queue_free()
	_check(Geometry.playableWorldBounds(null, LARGE) == Rect2(), "missing TileMap returns an empty rect")
	var missingTileSet := TileMap.new()
	var unsetTileSet := TileMap.new()
	_check(Geometry.playableWorldBounds(missingTileSet, LARGE) == Rect2(), "missing tile set returns an empty rect")
	_check(Geometry.playableWorldBounds(unsetTileSet, Vector2i.ZERO) == Rect2(), "invalid chunk size returns an empty rect")
	missingTileSet.free()
	unsetTileSet.free()


func _testBorders() -> void:
	print("\n--- Border bands and midpoints derive from the size ---")
	_check(Geometry.borderCells("left", LARGE).size() == LARGE.y, "the left band has one cell per row")
	_check(Geometry.borderCells("right", LARGE).size() == LARGE.y, "the right band has one cell per row")
	_check(Geometry.borderCells("top", LARGE).size() == LARGE.x * 2, "the top band has two rows")
	_check(Geometry.borderCells("bottom", LARGE).size() == LARGE.x * 2, "the bottom band has two rows")
	_check(Geometry.borderMidpoint("left", SMALL) == Vector2i(0, 24), "the 24x48 left midpoint is derived")
	_check(Geometry.borderMidpoint("right", SMALL) == Vector2i(23, 24), "the 24x48 right midpoint is derived")
	_check(Geometry.borderMidpoint("top", SMALL) == Vector2i(12, 1), "the 24x48 top midpoint is derived")
	_check(Geometry.borderMidpoint("bottom", SMALL) == Vector2i(12, 46), "the 24x48 bottom midpoint is derived")
	_check(Geometry.borderMidpoint("right", LARGE) == Vector2i(31, 32), "the 32x64 right midpoint is derived")
	_check(Geometry.borderMidpoint("bottom", LARGE) == Vector2i(16, 62), "the 32x64 bottom midpoint is derived")


func _testHalfwayTiles() -> void:
	print("\n--- Halfway parity is preserved at both sizes ---")
	_check(Geometry.halfwayTile("top", 22, SMALL) == Vector2i(11, 0), "24x48 top even halfway")
	_check(Geometry.halfwayTile("top", 23, SMALL) == Vector2i(11, 1), "24x48 top odd halfway")
	_check(Geometry.halfwayTile("bottom", 22, SMALL) == Vector2i(11, 46), "24x48 bottom even halfway")
	_check(Geometry.halfwayTile("bottom", 23, SMALL) == Vector2i(11, 47), "24x48 bottom odd halfway")
	_check(Geometry.halfwayTile("top", 32, LARGE) == Vector2i(16, 0), "32x64 top even halfway")
	_check(Geometry.halfwayTile("top", 33, LARGE) == Vector2i(16, 1), "32x64 top odd halfway")
	_check(Geometry.halfwayTile("bottom", 32, LARGE) == Vector2i(16, 62), "32x64 bottom even halfway")
	_check(Geometry.halfwayTile("bottom", 33, LARGE) == Vector2i(16, 63), "32x64 bottom odd halfway")
	_check(Geometry.halfwayTile("left", 40, SMALL) == Vector2i(0, 40), "left halfway uses the edge column")
	_check(Geometry.halfwayTile("right", 40, LARGE) == Vector2i(31, 40), "right halfway uses the derived edge")


func _testDirections() -> void:
	print("\n--- Direction helpers remain size-independent ---")
	_check(Geometry.inwardDirection("left") == Vector2i.RIGHT, "left moves inward to the right")
	_check(Geometry.inwardDirection("right") == Vector2i.LEFT, "right moves inward to the left")
	_check(Geometry.inwardDirection("top") == Vector2i.DOWN, "top moves inward down")
	_check(Geometry.inwardDirection("bottom") == Vector2i.UP, "bottom moves inward up")
	_check(Geometry.oppositeBorder("left") == "right", "left is opposite right")
	_check(Geometry.oppositeBorder("bottom") == "top", "bottom is opposite top")


func _testNearestWalkable() -> void:
	print("\n--- Nearest walkable search is deterministic ---")
	var tiles := {
		Vector2i(4, 5): Geometry.GROUND_TILE,
		Vector2i(5, 4): Geometry.GROUND_TILE,
	}
	_check(Geometry.nearestWalkable(Vector2i(5, 5), tiles, LARGE) == Vector2i(5, 4), "row order resolves equal-distance ties")
	tiles[Vector2i(1, 1)] = Geometry.GROUND_TILE
	_check(Geometry.nearestWalkable(Vector2i(0, 0), tiles, LARGE) == Vector2i(1, 1), "the closest walkable cell wins")
	_check(Geometry.nearestWalkable(Vector2i(0, 0), {}, LARGE) == Vector2i(-1, -1), "no walkable cell returns the sentinel")


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
