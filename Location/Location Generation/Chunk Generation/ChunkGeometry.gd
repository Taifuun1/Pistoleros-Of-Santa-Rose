class_name ChunkGeometry
extends RefCounted

## Shared generated-chunk geometry helpers
## (Docs/System Design/Iterative/Generated Location Polish.md §6.2, §10.2, §7.3).
##
## Callers pass the authored chunk size explicitly. WFC pattern propagation uses
## its own four rectangular directions; gameplay adjacency remains in
## ChunkReachability. The world-bounds query only reads a TileMap's transform and
## tile set; it never mutates scene or domain state.

const BORDERS: Array[String] = ["left", "right", "top", "bottom"]
const TILE_PADDING := Vector2i(2, 4)
const GROUND_TILE := 1


static func isInside(cell: Vector2i, chunkSize: Vector2i) -> bool:
	if chunkSize.x <= 0 or chunkSize.y <= 0:
		return false
	return cell.x >= 0 and cell.y >= 0 and cell.x < chunkSize.x and cell.y < chunkSize.y


static func playableCorners(chunkSize: Vector2i) -> Array[Vector2i]:
	var corners: Array[Vector2i] = []
	if chunkSize.x <= 0 or chunkSize.y <= 0:
		return corners
	corners.append(Vector2i(0, 0))
	corners.append(Vector2i(chunkSize.x - 1, 0))
	corners.append(Vector2i(0, chunkSize.y - 1))
	corners.append(Vector2i(chunkSize.x - 1, chunkSize.y - 1))
	return corners


## Global bounds of every playable tile diamond. Invalid input returns Rect2().
static func playableWorldBounds(tileMap: TileMap, chunkSize: Vector2i) -> Rect2:
	if tileMap == null or tileMap.tile_set == null or chunkSize.x <= 0 or chunkSize.y <= 0:
		return Rect2()
	var tileSize := Vector2(tileMap.tile_set.tile_size)
	var halfTile := tileSize * 0.5
	var offsets := [
		Vector2(-halfTile.x, 0),
		Vector2(0, -halfTile.y),
		Vector2(halfTile.x, 0),
		Vector2(0, halfTile.y),
	]
	var cells := {}
	for border in BORDERS:
		for cell in borderCells(border, chunkSize):
			cells[cell] = true
	var minimum := Vector2(INF, INF)
	var maximum := Vector2(-INF, -INF)
	for cellValue in cells:
		var cell: Vector2i = cellValue
		var center := Vector2(tileMap.map_to_local(cell))
		for offsetValue in offsets:
			var point: Vector2 = tileMap.to_global(center + offsetValue)
			minimum = Vector2(minf(minimum.x, point.x), minf(minimum.y, point.y))
			maximum = Vector2(maxf(maximum.x, point.x), maxf(maximum.y, point.y))
	return Rect2(minimum, maximum - minimum)


## Boundary cells for one side. Top and bottom include their two authored rows;
## left and right include the full edge column.
static func borderCells(border: String, chunkSize: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if chunkSize.x <= 0 or chunkSize.y <= 0:
		return cells
	match border:
		"left":
			for y in chunkSize.y:
				cells.append(Vector2i(0, y))
		"right":
			for y in chunkSize.y:
				cells.append(Vector2i(chunkSize.x - 1, y))
		"top":
			for y in 2:
				for x in chunkSize.x:
					cells.append(Vector2i(x, y))
		"bottom":
			for y in range(chunkSize.y - 2, chunkSize.y):
				for x in chunkSize.x:
					cells.append(Vector2i(x, y))
	return cells


static func borderMidpoint(border: String, chunkSize: Vector2i) -> Vector2i:
	match border:
		"left":
			return Vector2i(0, chunkSize.y / 2)
		"right":
			return Vector2i(chunkSize.x - 1, chunkSize.y / 2)
		"top":
			return Vector2i(chunkSize.x / 2, 1)
		"bottom":
			return Vector2i(chunkSize.x / 2, chunkSize.y - 2)
	return Vector2i.ZERO


## Converts a border's authored linear halfway coordinate into its tile.
## @param halfway left/right row or the packed top/bottom column coordinate.
static func halfwayTile(border: String, halfway: int, chunkSize: Vector2i) -> Vector2i:
	if border == "left" or border == "right":
		return Vector2i(0 if border == "left" else chunkSize.x - 1, halfway)
	if border == "top" or border == "bottom":
		var x := halfway / 2
		var nearRow := 0 if border == "top" else chunkSize.y - 2
		return Vector2i(x, nearRow if halfway % 2 == 0 else nearRow + 1)
	return Vector2i.ZERO


static func inwardDirection(border: String) -> Vector2i:
	match border:
		"left":
			return Vector2i(1, 0)
		"right":
			return Vector2i(-1, 0)
		"top":
			return Vector2i(0, 1)
		"bottom":
			return Vector2i(0, -1)
	return Vector2i.ZERO


static func oppositeBorder(border: String) -> String:
	match border:
		"left":
			return "right"
		"right":
			return "left"
		"top":
			return "bottom"
		"bottom":
			return "top"
	return ""


static func paddingBounds(chunkSize: Vector2i, padding: Vector2i = TILE_PADDING) -> Dictionary:
	return {
		"minimum": -padding,
		"maximum": chunkSize - Vector2i.ONE + padding,
	}


static func isWalkable(cell: Vector2i, tiles: Dictionary) -> bool:
	return int(tiles.get(cell, -1)) == GROUND_TILE


## Deterministic nearest walkable cell. Ties resolve by row, then column.
## @return the requested cell itself when walkable, otherwise (-1, -1).
static func nearestWalkable(target: Vector2i, tiles: Dictionary, chunkSize: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var bestDistance := 1 << 30
	for y in chunkSize.y:
		for x in chunkSize.x:
			var cell := Vector2i(x, y)
			if !isWalkable(cell, tiles):
				continue
			var distance := absi(cell.x - target.x) + absi(cell.y - target.y)
			if distance < bestDistance:
				bestDistance = distance
				best = cell
	return best
