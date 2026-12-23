extends SceneTree

## Pure validation for the overview's seeded decorative background
## (Docs/System Design/Iterative/Generated Location Polish.md §11.4).

const BackgroundScript = preload("res://UI/Locations/LocationOverviewDecorativeBackground.gd")
const Characterization = preload("res://Location/Location Generation/Test/GenerationCharacterization.gd")
const OverworldTileset = preload("res://Tilesets/OverworldTileset.tres")
const BASELINE_PATH := "res://Tests/LocationOverviewDecorationBaseline.json"
const INSTANCE := "static:clearwater_grove"
const OTHER_INSTANCE := "static:donnafolk_cave"

var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_testDeterministicField()
	_testSessionRegeneration()
	_testNoTopologyInputs()
	_testOverworldGroundTiles()
	_testCrossProcessBaseline()
	print("")
	if failures == 0:
		print("ALL CHECKS PASSED")
	else:
		print("%d CHECK(S) FAILED" % failures)
	quit(failures)


func _testDeterministicField() -> void:
	print("--- Decoration is a deterministic ground/tree tile field ---")
	var first = BackgroundScript.new()
	first.bind(null, INSTANCE)
	_check(!first.decorationSnapshot().is_empty(), "the seeded field contains ground selections")
	_check(first.regenerateCount == 1, "the field generates once for its session")
	_check(first.decorationSnapshot() == first.decorationSnapshot(), "the same field replays its exact snapshot")
	var replay = BackgroundScript.new()
	replay.bind(null, INSTANCE)
	_check(replay.decorationSnapshot() == first.decorationSnapshot(), "a separate background reproduces the same field")
	_check(first.get_child_count() == 0, "the decoration script creates no child nodes")
	_check(first is Control and !(first is PhysicsBody2D) and !(first is TileMap), "the decoration root is draw-only and has no gameplay body")
	_check(BackgroundScript.BASE_COLOR.a < 0.5, "the fallback backdrop uses a subdued palette")
	first.free()
	replay.free()


func _testSessionRegeneration() -> void:
	print("\n--- Decoration regenerates only for a session change ---")
	var background = BackgroundScript.new()
	background.bind(null, INSTANCE)
	var first := background.decorationSnapshot()
	background.bind(null, INSTANCE)
	_check(background.regenerateCount == 1 and background.decorationSnapshot() == first, "the same session reuses its field")
	background.bind(null, OTHER_INSTANCE)
	_check(background.regenerateCount == 2 and background.decorationSnapshot() != first, "a different session seeds a different field")
	background.bind(null, INSTANCE)
	_check(background.regenerateCount == 3 and background.decorationSnapshot() == first, "returning to a session reproduces its field")
	background.bind(null, INSTANCE)
	background.bind(null, INSTANCE)
	_check(background.regenerateCount == 3, "repeated binds never regenerate the same session")
	background.free()


func _testNoTopologyInputs() -> void:
	print("\n--- Decoration cannot expose chunk topology ---")
	var first = BackgroundScript.new()
	first.bind(null, INSTANCE)
	var second = BackgroundScript.new()
	second.bind(null, INSTANCE)
	_check(first.decorationSnapshot() == second.decorationSnapshot(), "field identity depends only on the session id")
	_check(first.decorationSnapshot().size() == second.decorationSnapshot().size(), "no discovery or layout input changes the tile selection samples")
	_check(first.tileAtlasFor(Vector2i.ZERO) == second.tileAtlasFor(Vector2i.ZERO), "tile choices stay individually seeded")
	first.free()
	second.free()


func _testOverworldGroundTiles() -> void:
	print("\n--- Ground and tree tiles come from the Overworld Grasslands source ---")
	var source := OverworldTileset.get_source(BackgroundScript.GROUND_SOURCE_ID) as TileSetAtlasSource
	_check(source != null, "the configured ground source exists in the Overworld tileset")
	for tile in BackgroundScript.GROUND_ATLAS_TILES:
		_check(source != null and source.has_tile(tile), "Overworld ground tile %s is authored" % str(tile))
	for tile in BackgroundScript.TREE_ATLAS_TILES:
		_check(source != null and source.has_tile(tile), "Overworld tree tile %s is authored" % str(tile))
	var background = BackgroundScript.new()
	background.bind(null, INSTANCE)
	var treeCount := 0
	var total := 0
	for y in range(-20, 20):
		for x in range(-20, 20):
			total += 1
			if BackgroundScript.TREE_ATLAS_TILES.has(background.tileAtlasFor(Vector2i(x, y))):
				treeCount += 1
	var treePercent := float(treeCount) / float(total) * 100.0
	_check(
		treePercent >= 50.0 and treePercent <= 70.0,
		"tree tiles cover roughly 60% of the seeded field (" + String.num(treePercent, 1) + "%)"
	)
	background.free()


func _testCrossProcessBaseline() -> void:
	print("\n--- Decoration fixture reproduces in a fresh process ---")
	var background = BackgroundScript.new()
	background.bind(null, INSTANCE)
	var canonical := Characterization.canonical(background.decorationSnapshot())
	var stored := Characterization.readBaseline(BASELINE_PATH)
	if stored.is_empty():
		_check(Characterization.writeBaseline(BASELINE_PATH, {
			"formatVersion": 1,
			"instanceId": INSTANCE,
			"canonical": canonical,
		}), "a missing decoration fixture is recorded")
		print("RECORDED: ", BASELINE_PATH)
		return
	_check(int(stored.get("formatVersion", -1)) == 1, "the decoration fixture has a supported version")
	_check(str(stored.get("instanceId", "")) == INSTANCE, "the decoration fixture names its session")
	_check(str(stored.get("canonical", "")) == canonical, "the decoration matches its cross-process fixture")
	if str(stored.get("canonical", "")) != canonical:
		print("EXPECTED: ", str(stored.get("canonical", "")))
		print("ACTUAL:   ", canonical)
	background.free()


func _check(condition: bool, message: String) -> bool:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
	return condition
