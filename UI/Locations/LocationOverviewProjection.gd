class_name LocationOverviewProjection
extends RefCounted

## Deterministic free-flow projection for discovered generated-Location chunks
## (Docs/System Design/Iterative/Generated Location Polish.md §11.3).
##
## Logical adjacency stays in GeneratedLocationSession; this class only turns
## discovered chunks into presentation positions and visible edges.

const MAX_OFFSET_FRACTION := 0.2
const CARDINAL_DIRECTIONS := [
	Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN,
]

## Increments only when the discovery signature changes, so a caller can prove a
## redraw reused the cached projection.
var rebuildCount := 0

## Vector2i -> true, restricted to the current layout and discovered set.
var _discovered: Dictionary = {}
## Sorted discovered chunks that have projection positions.
var _visibleChunks: Array[Vector2i] = []
## Vector2i -> Vector2 presentation position.
var _positions: Dictionary = {}
## Sorted [Vector2i, Vector2i] pairs with canonical endpoint order.
var _edges: Array = []
var _signature: Array = []


## @param instanceId stable session id; seeds this Location's visual offsets.
## @param layoutChunks authored logical chunks.
## @param discoveredChunks chunk keys whose positions must be projected.
## @param chunkSpacing logical grid spacing before visual offsets.
## @param offsetFraction per-axis fraction of spacing; capped at 20%.
func rebuild(
	instanceId: String,
	layoutChunks: Array,
	discoveredChunks: Dictionary,
	chunkSpacing: Vector2,
	offsetFraction: float = 0.2
) -> void:
	var logical := {}
	for value in layoutChunks:
		var chunk = _cellFrom(value)
		if chunk != null:
			logical[chunk] = true
	var discovered: Array[Vector2i] = []
	for chunkKey in discoveredChunks:
		if discoveredChunks[chunkKey] is bool and !bool(discoveredChunks[chunkKey]):
			continue
		var chunk = _cellFrom(chunkKey)
		if chunk == null or !logical.has(chunk) or discovered.has(chunk):
			continue
		discovered.append(chunk)
	discovered.sort_custom(_cellOrder)
	var fraction := clampf(offsetFraction, 0.0, MAX_OFFSET_FRACTION)
	var signature := [instanceId, chunkSpacing, fraction, discovered]
	if signature == _signature:
		return
	_signature = signature
	rebuildCount += 1
	_discovered = {}
	for chunk in discovered:
		_discovered[chunk] = true
	_visibleChunks = discovered.duplicate()
	_positions = {}
	var limit := Vector2(absf(chunkSpacing.x), absf(chunkSpacing.y)) * fraction
	for chunk in discovered:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(["location-overview", instanceId, chunk])
		var offset := Vector2(
			rng.randf_range(-limit.x, limit.x),
			rng.randf_range(-limit.y, limit.y)
		)
		offset.x = clampf(offset.x, -limit.x, limit.x)
		offset.y = clampf(offset.y, -limit.y, limit.y)
		_positions[chunk] = Vector2(chunk) * chunkSpacing + offset
	_rebuildEdges()


## Presentation position for one discovered chunk; ZERO when it is hidden.
func positionFor(chunk: Vector2i) -> Vector2:
	return _positions.get(chunk, Vector2.ZERO)


func hasPosition(chunk: Vector2i) -> bool:
	return _positions.has(chunk)


## Sorted copy of the projected discovered chunks.
func visibleChunks() -> Array[Vector2i]:
	return _visibleChunks.duplicate()


## Sorted [from, to] pairs. Both endpoints are discovered and logically adjacent.
func visibleEdges() -> Array:
	return _edges.duplicate(true)


## Bounds around every projected node, expanded by nodePadding on all sides.
func contentBounds(nodePadding: float) -> Rect2:
	if _positions.is_empty():
		return Rect2()
	var minimum := Vector2(INF, INF)
	var maximum := Vector2(-INF, -INF)
	for positionValue in _positions.values():
		var position: Vector2 = positionValue
		minimum = Vector2(minf(minimum.x, position.x), minf(minimum.y, position.y))
		maximum = Vector2(maxf(maximum.x, position.x), maxf(maximum.y, position.y))
	var padding := maxf(nodePadding, 0.0)
	return Rect2(minimum - Vector2.ONE * padding, maximum - minimum + Vector2.ONE * padding * 2.0)


## Independent visual seed for decorative map art; never used for node layout.
static func decorationSeed(instanceId: String) -> int:
	return hash(["location-overview-decoration", instanceId])


func _rebuildEdges() -> void:
	var seen := {}
	var edges := []
	for chunk in _visibleChunks:
		for directionValue in CARDINAL_DIRECTIONS:
			var direction: Vector2i = directionValue
			var neighbor: Vector2i = chunk + direction
			if !_discovered.has(neighbor):
				continue
			var first: Vector2i = chunk
			var second: Vector2i = neighbor
			if _cellOrder(second, first):
				first = neighbor
				second = chunk
			var key := "%s|%s" % [_cellKey(first), _cellKey(second)]
			if seen.has(key):
				continue
			seen[key] = true
			edges.append([first, second])
	edges.sort_custom(func(a, b):
		if a[0] != b[0]:
			return _cellOrder(a[0], b[0])
		return _cellOrder(a[1], b[1])
	)
	_edges = edges


static func _cellOrder(a: Vector2i, b: Vector2i) -> bool:
	if a.x != b.x:
		return a.x < b.x
	return a.y < b.y


static func _cellKey(chunk: Vector2i) -> String:
	return "%d,%d" % [chunk.x, chunk.y]


static func _cellFrom(value):
	if value is Vector2i:
		return value
	if value is Vector2 and is_equal_approx(value.x, roundf(value.x)) and is_equal_approx(value.y, roundf(value.y)):
		return Vector2i(roundi(value.x), roundi(value.y))
	if value is String:
		var parts := str(value).split(",", false)
		if parts.size() == 2 and parts[0].strip_edges().is_valid_int() and parts[1].strip_edges().is_valid_int():
			return Vector2i(int(parts[0]), int(parts[1]))
	return null
