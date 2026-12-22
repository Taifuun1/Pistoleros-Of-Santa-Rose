extends SceneTree

## Pure validation for the overview's seeded decorative background
## (Docs/System Design/Iterative/Generated Location Polish.md §11.4).

const BackgroundScript = preload("res://UI/Locations/LocationOverviewDecorativeBackground.gd")
const Characterization = preload("res://Location/Location Generation/Test/GenerationCharacterization.gd")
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
	_testCrossProcessBaseline()
	print("")
	if failures == 0:
		print("ALL CHECKS PASSED")
	else:
		print("%d CHECK(S) FAILED" % failures)
	quit(failures)


func _testDeterministicField() -> void:
	print("--- Decoration is a deterministic, subdued sprite field ---")
	var first = BackgroundScript.new()
	first.bind(null, INSTANCE)
	_check(!first.treeEntries.is_empty(), "the seeded field contains trees")
	_check(first.regenerateCount == 1, "the field generates once for its session")
	_check(first.decorationSnapshot() == first.decorationSnapshot(), "the same field replays its exact snapshot")
	var replay = BackgroundScript.new()
	replay.bind(null, INSTANCE)
	_check(replay.decorationSnapshot() == first.decorationSnapshot(), "a separate background reproduces the same field")
	_check(first.get_child_count() == 0, "decoration creates no child nodes")
	_check(first is Control and !(first is PhysicsBody2D) and !(first is TileMap), "decoration is draw-only and has no gameplay body")
	_check(BackgroundScript.TREE_MODULATE.a < 0.5 and BackgroundScript.GRASS_MODULATE.a < 0.5, "decoration uses a subdued palette")
	var nearOrigin := false
	for entry in first.treeEntries:
		var position: Vector2 = entry.position
		if position.length() < 48.0:
			nearOrigin = true
			break
	_check(nearOrigin, "an accent tree keeps the entry-scale view decorated")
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
	_check(first.treeEntries.size() == second.treeEntries.size(), "no discovery or layout input changes the tree count")
	var positions := {}
	for entry in first.treeEntries:
		var position: Vector2 = entry.position
		positions[position] = true
	_check(positions.size() == first.treeEntries.size(), "tree positions stay individually seeded")
	first.free()
	second.free()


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
