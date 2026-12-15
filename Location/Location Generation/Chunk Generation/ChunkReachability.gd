class_name ChunkReachability
extends RefCounted

## Pure gameplay-grid reachability helpers
## (Docs/System Design/Iterative/Generated Location B3.5 Remediation.md, B3.5c-2).
##
## WFC propagates patterns in four rectangular directions. Gameplay movement on
## the staggered isometric grid uses a different adjacency, shared here with
## AStar so route construction and validation cannot drift.

const ARRIVAL_INSET := 2


## Staggered gameplay neighbours, matching AStar's bidirectional row edges.
## @param cell gameplay grid cell.
## @return Array[Vector2i] up, down and the two down-diagonal neighbours.
static func gameplayNeighbors(cell: Vector2i) -> Array[Vector2i]:
	var side := -1 if cell.y % 2 == 0 else 1
	return [
		Vector2i(cell.x, cell.y - 1),
		Vector2i(cell.x, cell.y + 1),
		Vector2i(cell.x + side, cell.y - 1),
		Vector2i(cell.x + side, cell.y + 1),
	]


## Flood-fills semantic ground (tile id 1) from every valid starting cell.
## @param tiles Vector2i -> semantic tile id.
## @param starts Array of candidate Vector2i cells.
## @return Dictionary Vector2i -> true, iterated in deterministic discovery order.
static func reachableGround(tiles: Dictionary, starts: Array) -> Dictionary:
	var reachable := {}
	var orderedStarts := []
	for value in starts:
		if !(value is Vector2i):
			continue
		var start: Vector2i = value
		if int(tiles.get(start, -1)) != 1 or orderedStarts.has(start):
			continue
		orderedStarts.append(start)
	orderedStarts.sort_custom(_cellOrder)
	var pending: Array[Vector2i] = []
	pending.append_array(orderedStarts)
	var index := 0
	for start in orderedStarts:
		reachable[start] = true
	while index < pending.size():
		var cell: Vector2i = pending[index]
		index += 1
		for neighbor in gameplayNeighbors(cell):
			if reachable.has(neighbor) or int(tiles.get(neighbor, -1)) != 1:
				continue
			reachable[neighbor] = true
			pending.append(neighbor)
	return reachable


## A walkable interior cell with at least two walkable cardinal neighbours.
static func isSafeArrival(cell: Vector2i, tiles: Dictionary, chunkSize: Vector2i) -> bool:
	if cell.x < ARRIVAL_INSET or cell.y < ARRIVAL_INSET:
		return false
	if cell.x > chunkSize.x - 1 - ARRIVAL_INSET or cell.y > chunkSize.y - 1 - ARRIVAL_INSET:
		return false
	if int(tiles.get(cell, -1)) != 1:
		return false
	var openNeighbors := 0
	for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var neighbor: Vector2i = cell + direction
		if neighbor.x < ARRIVAL_INSET or neighbor.y < ARRIVAL_INSET:
			continue
		if neighbor.x > chunkSize.x - 1 - ARRIVAL_INSET or neighbor.y > chunkSize.y - 1 - ARRIVAL_INSET:
			continue
		if int(tiles.get(neighbor, -1)) == 1:
			openNeighbors += 1
	return openNeighbors >= 2


## Deterministic safe arrival closest to a requested border target.
## @return Vector2i, or (-1,-1) when the reachable component has no safe interior.
static func nearestSafeArrival(reachable: Dictionary, target: Vector2i, tiles: Dictionary, chunkSize: Vector2i) -> Vector2i:
	var candidates := []
	for value in reachable:
		var cell: Vector2i = value
		if isSafeArrival(cell, tiles, chunkSize):
			candidates.append(cell)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var aDistance := absi(a.x - target.x) + absi(a.y - target.y)
		var bDistance := absi(b.x - target.x) + absi(b.y - target.y)
		if aDistance != bDistance:
			return aDistance < bDistance
		return _cellOrder(a, b)
	)
	return candidates[0] if !candidates.is_empty() else Vector2i(-1, -1)


## Deterministic ground-only path. Used by reachability tests and real-movement
## traversal; production routing remains AStar's weighted graph.
static func groundPath(tiles: Dictionary, start: Vector2i, goal: Vector2i) -> Array[Vector2i]:
	if int(tiles.get(start, -1)) != 1 or int(tiles.get(goal, -1)) != 1:
		return []
	var parents := { start: start }
	var pending: Array[Vector2i] = []
	pending.append(start)
	var index := 0
	while index < pending.size():
		var cell: Vector2i = pending[index]
		index += 1
		if cell == goal:
			break
		var neighbors := gameplayNeighbors(cell)
		neighbors.sort_custom(_cellOrder)
		for neighbor in neighbors:
			if parents.has(neighbor) or int(tiles.get(neighbor, -1)) != 1:
				continue
			parents[neighbor] = cell
			pending.append(neighbor)
	if !parents.has(goal):
		return []
	var path: Array[Vector2i] = []
	var cursor := goal
	path.push_front(cursor)
	while cursor != start:
		cursor = parents[cursor]
		path.push_front(cursor)
	return path


## Validates one generated chunk's required borders, recorded arrivals and
## interactable sources. @return Array[String] of errors.
static func chunkErrors(chunk: Vector2i, record: Dictionary, chunkSize: Vector2i) -> Array[String]:
	var errors: Array[String] = []
	var tiles: Dictionary = record.get("tiles", {})
	var openBorders: Dictionary = record.get("openBorders", {})
	var anchors := []
	for border in openBorders:
		var openBorder = openBorders[border]
		if openBorder == null:
			continue
		for tileValue in openBorder.get("tiles", []):
			var tile := Vector2i(tileValue)
			if !anchors.has(tile):
				anchors.append(tile)
		var halfway := Vector2i(openBorder.get("halfwayTile", Vector2i(-1, -1)))
		if !anchors.has(halfway):
			anchors.append(halfway)
	if anchors.is_empty():
		errors.append("%s has no required border anchors" % str(chunk))
		return errors
	anchors.sort_custom(_cellOrder)
	var component := reachableGround(tiles, [anchors[0]])
	for anchor in anchors:
		if !component.has(anchor):
			errors.append("%s required border cell %s is unreachable" % [str(chunk), str(anchor)])
	var arrivals: Dictionary = record.get("arrivalTiles", {})
	for border in openBorders:
		if openBorders[border] == null:
			continue
		var arrival = arrivals.get(border, null)
		if !(arrival is Vector2i):
			errors.append("%s border %s has no recorded safe arrival" % [str(chunk), border])
			continue
		if !component.has(arrival):
			errors.append("%s border %s arrival %s is unreachable" % [str(chunk), border, str(arrival)])
		if !isSafeArrival(arrival, tiles, chunkSize):
			errors.append("%s border %s arrival %s lacks clearance" % [str(chunk), border, str(arrival)])
	for sourceValue in record.get("interactables", {}):
		var sourceEntry: Dictionary = record.interactables[sourceValue]
		var tile: Vector2i = sourceEntry.get("tile", Vector2i(-1, -1))
		var reachable := component.has(tile)
		if !reachable:
			for neighbor in gameplayNeighbors(tile):
				if component.has(neighbor):
					reachable = true
					break
		if !reachable:
			errors.append("%s source %s at %s is unreachable" % [str(chunk), str(sourceValue), str(tile)])
	return errors


## Validates every logical chunk that has already been generated.
static func layoutErrors(chunks: Dictionary, layout: Array, chunkSize: Vector2i) -> Array[String]:
	var errors: Array[String] = []
	for chunkValue in layout:
		var chunk := Vector2i(chunkValue)
		if !chunks.has(chunk):
			errors.append("%s has no generated record" % str(chunk))
			continue
		errors.append_array(chunkErrors(chunk, chunks[chunk], chunkSize))
	return errors


static func _cellOrder(a: Vector2i, b: Vector2i) -> bool:
	if a.y != b.y:
		return a.y < b.y
	return a.x < b.x
