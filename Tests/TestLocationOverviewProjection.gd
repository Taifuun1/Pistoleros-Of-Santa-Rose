extends SceneTree

## Pure validation for the generated-Location overview projection
## (Docs/System Design/Iterative/Generated Location Polish.md §11.3).

const OverviewProjection = preload("res://UI/Locations/LocationOverviewProjection.gd")
const Characterization = preload("res://Location/Location Generation/Test/GenerationCharacterization.gd")
const BaselineFixture = preload("res://Tests/Support/BaselineFixture.gd")
const BASELINE_PATH := "res://Tests/LocationOverviewProjectionBaseline.json"
const INSTANCE := "static:clearwater_grove"
const OTHER_INSTANCE := "static:donnafolk_cave"
const SPACING := Vector2(64, 32)
const NODE_PADDING := 8.0
const LAYOUT := [
	Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0),
	Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1),
	Vector2i(1, 2),
]

var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_testDeterminism()
	_testInstanceSeparation()
	_testDiscoveryVisibility()
	_testVisibleEdges()
	_testContentBounds()
	_testRebuildCache()
	_testDecorationSeed()
	_testCrossProcessBaseline()
	print("")
	if failures == 0:
		print("ALL CHECKS PASSED")
	else:
		print("%d CHECK(S) FAILED" % failures)
	quit(failures)


func _testDeterminism() -> void:
	print("--- Seeded offsets are deterministic and bounded ---")
	var projection = OverviewProjection.new()
	projection.rebuild(INSTANCE, LAYOUT, _fullDiscovery(), SPACING)
	var first := _snapshot(projection, INSTANCE)
	projection.rebuild(INSTANCE, LAYOUT, _fullDiscovery(), SPACING)
	_check(Characterization.canonical(_snapshot(projection, INSTANCE)) == Characterization.canonical(first), "the same inputs reproduce the same projection")
	_check(projection.rebuildCount == 1, "an unchanged discovery set reuses the cached projection")
	var replay = OverviewProjection.new()
	replay.rebuild(INSTANCE, LAYOUT, _fullDiscovery(), SPACING)
	_check(Characterization.canonical(_snapshot(replay, INSTANCE)) == Characterization.canonical(first), "a separate projection instance reproduces the same layout")
	var limit := SPACING * OverviewProjection.MAX_OFFSET_FRACTION
	for chunk in projection.visibleChunks():
		var base := Vector2(chunk) * SPACING
		var position: Vector2 = projection.positionFor(chunk)
		_check(
			absf(position.x - base.x) <= limit.x + 0.0001 and absf(position.y - base.y) <= limit.y + 0.0001,
			"%s stays within the 20%% offset" % _cellKey(chunk)
		)


func _testInstanceSeparation() -> void:
	print("\n--- Different sessions produce different seeded layouts ---")
	var first = OverviewProjection.new()
	var second = OverviewProjection.new()
	first.rebuild(INSTANCE, LAYOUT, _fullDiscovery(), SPACING)
	second.rebuild(OTHER_INSTANCE, LAYOUT, _fullDiscovery(), SPACING)
	var differs := false
	for chunk in LAYOUT:
		if !first.positionFor(chunk).is_equal_approx(second.positionFor(chunk)):
			differs = true
			break
	_check(differs, "different session ids produce different seeded offsets")
	_check(OverviewProjection.decorationSeed(INSTANCE) != OverviewProjection.decorationSeed(OTHER_INSTANCE), "decoration seeds are session-specific")


func _testDiscoveryVisibility() -> void:
	print("\n--- Undiscovered chunks have no position or edge ---")
	var empty = OverviewProjection.new()
	empty.rebuild(INSTANCE, LAYOUT, {}, SPACING)
	_check(empty.visibleChunks().is_empty(), "an undiscovered layout projects no nodes")
	_check(!empty.hasPosition(Vector2i.ZERO) and empty.positionFor(Vector2i.ZERO) == Vector2.ZERO, "an undiscovered chunk has no position")
	_check(empty.visibleEdges().is_empty(), "an undiscovered layout projects no edges")
	_check(empty.contentBounds(NODE_PADDING) == Rect2(), "an undiscovered layout has empty content bounds")

	var entryOnly = OverviewProjection.new()
	var discovery := { Vector2i(0, 0): true, Vector2i(1, 0): false, Vector2i(9, 9): true }
	entryOnly.rebuild(INSTANCE, LAYOUT, discovery, SPACING)
	_check(entryOnly.visibleChunks() == [Vector2i(0, 0)], "only the discovered layout chunk is projected")
	_check(entryOnly.hasPosition(Vector2i(0, 0)), "the discovered entry chunk has a position")
	_check(!entryOnly.hasPosition(Vector2i(1, 0)), "a false discovery value stays hidden")
	_check(!entryOnly.hasPosition(Vector2i(9, 9)), "discovery outside the layout stays hidden")
	_check(entryOnly.visibleEdges().is_empty(), "an isolated chunk exposes no edge")
	_check(discovery == { Vector2i(0, 0): true, Vector2i(1, 0): false, Vector2i(9, 9): true }, "projection does not mutate discovery input")


func _testVisibleEdges() -> void:
	print("\n--- Visible edges are canonical and topologically correct ---")
	var projection = OverviewProjection.new()
	projection.rebuild(INSTANCE, LAYOUT, _fullDiscovery(), SPACING)
	var edges: Array = projection.visibleEdges()
	_check(_edgeKeys(edges) == _expectedEdgeKeys(LAYOUT), "every discovered logical neighbor pair is visible exactly once")
	var seen := {}
	for edgeValue in edges:
		var edge: Array = edgeValue
		var first: Vector2i = edge[0]
		var second: Vector2i = edge[1]
		var delta := second - first
		_check(abs(delta.x) + abs(delta.y) == 1, "edge %s-%s connects logical neighbors" % [_cellKey(first), _cellKey(second)])
		_check(_cellOrder(first, second), "edge endpoints use canonical order")
		var key := "%s>%s" % [_cellKey(first), _cellKey(second)]
		_check(!seen.has(key), "edge %s is not duplicated" % key)
		seen[key] = true
	for chunk in projection.visibleChunks():
		_check(projection.hasPosition(chunk), "every visible edge endpoint %s has a projected position" % _cellKey(chunk))

	var hiddenMiddle = OverviewProjection.new()
	var discovery := _fullDiscovery()
	discovery.erase(Vector2i(1, 1))
	hiddenMiddle.rebuild(INSTANCE, LAYOUT, discovery, SPACING)
	for edgeValue in hiddenMiddle.visibleEdges():
		var edge: Array = edgeValue
		_check(edge[0] != Vector2i(1, 1) and edge[1] != Vector2i(1, 1), "an edge to an undiscovered chunk is hidden")


func _testContentBounds() -> void:
	print("\n--- Content bounds fit entry-only and full discovery ---")
	var entryOnly = OverviewProjection.new()
	entryOnly.rebuild(INSTANCE, LAYOUT, { Vector2i(0, 0): true }, SPACING)
	var entryPosition: Vector2 = entryOnly.positionFor(Vector2i(0, 0))
	var entryBounds: Rect2 = entryOnly.contentBounds(NODE_PADDING)
	_check(entryBounds.position.is_equal_approx(entryPosition - Vector2.ONE * NODE_PADDING), "entry-only bounds start one node radius above-left")
	_check(entryBounds.size.is_equal_approx(Vector2.ONE * NODE_PADDING * 2.0), "entry-only bounds wrap the single node")
	_check(entryBounds.has_point(entryPosition), "entry-only bounds contain the projected node")

	var full = OverviewProjection.new()
	full.rebuild(INSTANCE, LAYOUT, _fullDiscovery(), SPACING)
	var bounds: Rect2 = full.contentBounds(NODE_PADDING)
	for chunk in full.visibleChunks():
		var position: Vector2 = full.positionFor(chunk)
		_check(
			bounds.position.x <= position.x - NODE_PADDING and bounds.position.y <= position.y - NODE_PADDING and
			bounds.end.x >= position.x + NODE_PADDING and bounds.end.y >= position.y + NODE_PADDING,
			"full bounds include %s with node padding" % _cellKey(chunk)
		)


func _testRebuildCache() -> void:
	print("\n--- Rebuild follows the discovery signature ---")
	var projection = OverviewProjection.new()
	var discovery := { Vector2i(0, 0): true }
	projection.rebuild(INSTANCE, LAYOUT, discovery, SPACING)
	_check(projection.rebuildCount == 1, "the first rebuild computes the projection")
	projection.rebuild(INSTANCE, LAYOUT, discovery, SPACING)
	_check(projection.rebuildCount == 1, "a repeated discovery set reuses the projection")
	projection.rebuild(INSTANCE, LAYOUT, discovery, Vector2(96, 48))
	_check(projection.rebuildCount == 2, "a changed spacing recomputes the projection")
	projection.rebuild(INSTANCE, LAYOUT, discovery, Vector2(96, 48), 0.1)
	_check(projection.rebuildCount == 3, "a changed offset fraction recomputes the projection")
	discovery[Vector2i(1, 0)] = true
	projection.rebuild(INSTANCE, LAYOUT, discovery, Vector2(96, 48), 0.1)
	_check(projection.rebuildCount == 4 and projection.visibleChunks().size() == 2, "a new discovery recomputes the projection")


func _testDecorationSeed() -> void:
	print("\n--- Decoration uses a separate seed ---")
	var first: int = OverviewProjection.decorationSeed(INSTANCE)
	var second: int = OverviewProjection.decorationSeed(INSTANCE)
	_check(first == second, "the decoration seed is deterministic")
	_check(first != hash(["location-overview", INSTANCE, Vector2i.ZERO]), "decoration does not reuse the node-offset seed")


func _testCrossProcessBaseline() -> void:
	print("\n--- OverviewProjection fixture reproduces in a fresh process ---")
	var projection = OverviewProjection.new()
	projection.rebuild(INSTANCE, LAYOUT, _fullDiscovery(), SPACING)
	var canonical := Characterization.canonical(_snapshot(projection, INSTANCE))
	var read := BaselineFixture.readRequired(BASELINE_PATH)
	if BaselineFixture.updatesRequested():
		var data := { "formatVersion": 1, "canonical": canonical }
		var write := BaselineFixture.writeRequested(BASELINE_PATH, data)
		_check(write.success, "the projection fixture is updated explicitly: %s" % str(write.reason))
		if write.success:
			print("UPDATED: ", BASELINE_PATH)
		return
	_check(read.success, "the projection fixture is readable: %s" % str(read.reason))
	if !read.success:
		return
	var stored: Dictionary = read.data
	_check(int(stored.get("formatVersion", -1)) == 1, "the projection fixture has a supported version")
	_check(str(stored.get("canonical", "")) == canonical, "the projection matches its cross-process fixture")
	if str(stored.get("canonical", "")) != canonical:
		print("EXPECTED: ", str(stored.get("canonical", "")))
		print("ACTUAL:   ", canonical)



func _snapshot(projection, instanceId: String) -> Dictionary:
	var positions := {}
	for chunk in projection.visibleChunks():
		var position: Vector2 = projection.positionFor(chunk)
		positions[_cellKey(chunk)] = "%s,%s" % [String.num(position.x, 6), String.num(position.y, 6)]
	var edges := _edgeKeys(projection.visibleEdges())
	edges.sort()
	var bounds: Rect2 = projection.contentBounds(NODE_PADDING)
	return {
		"instanceId": instanceId,
		"positions": positions,
		"edges": edges,
		"bounds": "%s,%s,%s,%s" % [
			String.num(bounds.position.x, 6), String.num(bounds.position.y, 6),
			String.num(bounds.size.x, 6), String.num(bounds.size.y, 6),
		],
		"decorationSeed": OverviewProjection.decorationSeed(instanceId),
	}


func _fullDiscovery() -> Dictionary:
	var discovered := {}
	for chunk in LAYOUT:
		discovered[chunk] = true
	return discovered


func _expectedEdgeKeys(layout: Array) -> Array:
	var chunks := {}
	for chunkValue in layout:
		chunks[Vector2i(chunkValue)] = true
	var edges := []
	for chunkValue in layout:
		var chunk := Vector2i(chunkValue)
		for direction in [Vector2i.RIGHT, Vector2i.DOWN]:
			var neighbor: Vector2i = chunk + direction
			if !chunks.has(neighbor):
				continue
			var first: Vector2i = chunk
			var second: Vector2i = neighbor
			if _cellOrder(second, first):
				first = neighbor
				second = chunk
			edges.append("%s>%s" % [_cellKey(first), _cellKey(second)])
	edges.sort()
	return edges


func _edgeKeys(edges: Array) -> Array:
	var keys := []
	for edgeValue in edges:
		var edge: Array = edgeValue
		keys.append("%s>%s" % [_cellKey(edge[0]), _cellKey(edge[1])])
	return keys


func _cellOrder(a: Vector2i, b: Vector2i) -> bool:
	if a.x != b.x:
		return a.x < b.x
	return a.y < b.y


func _cellKey(chunk: Vector2i) -> String:
	return "%d,%d" % [chunk.x, chunk.y]


func _check(condition: bool, message: String) -> bool:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
	return condition

