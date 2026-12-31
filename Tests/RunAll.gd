extends SceneTree

## Runs every automated test in one go, one isolated Godot process per test.
## Tests stay isolated because each one wants to be the main loop (SceneTree
## scripts) or own the tree (scene-run tests), so the runner spawns a child
## Godot per test and gates the run on its exit code. Tests run in a bounded
## process pool (default min(4, processor count)) while each child keeps its
## own save/log/test storage.
##
## Run with:
##   godot --headless --script res://Tests/RunAll.gd
## Override concurrency with user args:
##   godot --headless --script res://Tests/RunAll.gd -- --jobs=4
##   godot --headless --script res://Tests/RunAll.gd -- --jobs=1
## Narrow to matching tests (case-insensitive substrings) with user args:
##   godot --headless --script res://Tests/RunAll.gd -- Music
## Every plain arg must match (ANDed). Or run a named dev bundle (see GROUPS):
##   godot --headless --script res://Tests/RunAll.gd -- @animations
##   godot --headless --script res://Tests/RunAll.gd -- @combat Targeting
## Bundle fragments and multiple selected bundles are ORed; plain args still
## narrow the result with AND. The full run (no args) stays the CI gate.
##
## Discovered automatically: Tests/Test*.gd (headless --script) and
## Tests/Test*.tscn (run as scenes). When a test has both forms, only the
## scene runs — the scene is the canonical invocation (TestShootoutTurnTiming
## needs the project autoloads, which --script mode does not load).
## EXTRA_SCENE_TESTS adds the automated in-tree scene tests that return a real
## pass/fail exit code, including the Poker hand/flow suites and Scene Manager
## checks.
##
## Each test's output goes into its own log file under a runner-unique directory
## (`user://test-runs/runall-<pid>/`) and is echoed when that test finishes:
## spawned children do not reliably inherit the runner's redirected output, and
## this keeps a failing test's checks readable. Scheduled longest tests first
## using the previous run's timing profile under `user://test-runs/`.

const RUNNER_NAME = "RunAll.gd"
## Generous ceiling per test: these suites exist because of soft locks, so a
## hung test must fail the run instead of hanging it.
const SCRIPT_TIMEOUT_SECONDS = 120.0
const SCENE_TIMEOUT_SECONDS = 300.0
const MAX_JOBS = 32
const POLL_INTERVAL_SECONDS = 0.05
const DURATION_PROFILE_PATH := "user://test-runs/runall-durations.json"
## One-time ordering hints for the slowest suites; recorded durations take
## precedence after the first completed run.
const DURATION_HINTS := {
	"TestBankRobberyFlow": 180.0,
	"TestEncounters": 120.0,
	"ClearwaterGroveSceneTest": 85.0,
	"PokerFlowTest": 60.0,
	"TestOverworldMapCli": 55.0,
	"TestGeneratedLocationFlow": 55.0,
	"TestEncounterFlow": 50.0,
	"TestPrologueFlow": 45.0,
	"TestLocationEventFlow": 40.0,
	"TestHerbReachability": 35.0,
}
var _runner_log_directory := ""

# In-tree scene tests with meaningful exit codes (see the header note).
const EXTRA_SCENE_TESTS = [
	"res://Location/Location Generation/Test/WFCSolverTest.tscn",
	"res://Location/Location Generation/Test/WFCIntegrationTest.tscn",
	"res://Location/Location Generation/Test/ClearwaterGroveSceneTest.tscn",
	"res://Minigames/Gold Rush/Test/RobbingTest.tscn",
	"res://Minigames/Poker/Test/PokerHandTest.tscn",
	"res://Minigames/Poker/Test/PokerFlowTest.tscn",
	"res://Nodes/Scene Manager/Test/SceneManagerTest.tscn",
]

## Named dev bundles for quick iteration: `-- @name` selects every suite whose
## name contains one of the bundle's substrings (OR within a bundle, AND with
## plain substring args). Kept small enough to run during development; the
## unfiltered run remains the merge gate.
const GROUPS = {
	"animations": ["ActorAnimations", "ActorShadow", "Acts", "AnimationSequencer"],
	"combat": ["Encounters", "EncounterFlow", "EncounterMetrics", "EnemyAI", "Shootout", "Acts", "AnimationSequencer", "Targeting", "Cylinders", "Damage", "Effects", "TurnOrder", "MoveGrant", "MultiTarget", "Injury", "HPIndicator", "Vamoose"],
	"overworld": ["ZoneCatalog", "Overworld", "Quest", "Discovery", "SecretClaims", "TrailState", "TrailExpedition", "BankRobbery", "TownExit"],
	"vendors": ["Vendor", "Newspaper", "Loot", "ItemGeneration", "SecretClaims"],
	"progression": ["Save", "NewGameReset", "BeltOwnership", "Rodeos", "Journal", "CharacterSheet", "CharacterTab", "LocationResume", "PrologueFlow", "TrailExpedition", "BankRobbery"],
	"ui": ["Tab", "HPIndicator", "DamageNumber", "ShootoutUI", "InputMap", "UserSettings", "Inventory", "EquipmentStats"],
}


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var required: Array = []
	var bundles: Array = []
	var requestedJobs := -1
	var rawArgs: Array = OS.get_cmdline_user_args()
	var argIndex := 0
	while argIndex < rawArgs.size():
		var rawArg := str(rawArgs[argIndex])
		if rawArg.begins_with("--jobs="):
			requestedJobs = _parseJobs(rawArg.substr("--jobs=".length()))
		elif rawArg == "--jobs":
			if argIndex + 1 >= rawArgs.size():
				printerr("RunAll: --jobs requires a positive integer")
				quit(1)
				return
			argIndex += 1
			requestedJobs = _parseJobs(str(rawArgs[argIndex]))
		else:
			var argText := rawArg.to_lower()
			if argText.begins_with("@"):
				var bundle: Array = GROUPS.get(argText.substr(1), [])
				if bundle.is_empty():
					printerr("RunAll: unknown test bundle '%s' (known: %s)" % [rawArg, str(GROUPS.keys())])
					quit(1)
					return
				bundles.append_array(bundle.map(func(name): return str(name).to_lower()))
			else:
				required.append(argText)
		argIndex += 1
	if requestedJobs == 0:
		quit(1)
		return

	var jobs := requestedJobs if requestedJobs > 0 else clampi(OS.get_processor_count(), 1, 4)
	var tests = _discoverTests()
	tests = tests.filter(func(test):
		var testName: String = str(test.name).to_lower()
		for filter in required:
			if !testName.contains(filter):
				return false
		if !bundles.is_empty():
			var matched := false
			for filter in bundles:
				if testName.contains(filter):
					matched = true
					break
			if !matched:
				return false
		return true)

	if tests.is_empty():
		printerr("RunAll: no tests match %s" % str(rawArgs))
		quit(1)
		return
	for index in tests.size():
		tests[index]["order"] = index
	_cleanLogDir()
	var durationProfile := _loadDurationProfile()
	var scheduled := tests.duplicate()
	scheduled.sort_custom(func(a, b):
		var aSeconds := _durationHint(a.name, durationProfile)
		var bSeconds := _durationHint(b.name, durationProfile)
		if !is_equal_approx(aSeconds, bSeconds):
			return aSeconds > bSeconds
		return int(a.order) < int(b.order))
	print("RunAll: running %d test(s) with %d worker(s); logs in %s" % [tests.size(), jobs, _logDir()])
	var results = await _runPool(scheduled, jobs)
	results.sort_custom(func(a, b): return int(a.order) < int(b.order))
	_saveDurationProfile(durationProfile, results)
	_printSummary(results)
	quit(results.filter(func(result): return !result.passed).size())


func _parseJobs(value: String) -> int:
	if !value.is_valid_int():
		printerr("RunAll: --jobs must be an integer from 1 to %d, got '%s'" % [MAX_JOBS, value])
		return 0
	var jobs := int(value)
	if jobs < 1 or jobs > MAX_JOBS:
		printerr("RunAll: --jobs must be from 1 to %d, got %d" % [MAX_JOBS, jobs])
		return 0
	return jobs


func _runPool(scheduled: Array, jobs: int) -> Array:
	var results: Array = []
	var active: Array = []
	var nextIndex := 0
	while nextIndex < scheduled.size() or !active.is_empty():
		while active.size() < jobs and nextIndex < scheduled.size():
			var test: Dictionary = scheduled[nextIndex]
			nextIndex += 1
			var process := _spawnTest(test)
			if int(process.pid) <= 0:
				results.append(_result(test, false, "spawn failed", 0.0))
				print("\n===== %s (%s) =====\nFAIL: spawn failed" % [test.name, test.kind])
				continue
			active.append({
				"test": test,
				"process": process,
				"startedMsec": Time.get_ticks_msec(),
				"deadlineMsec": Time.get_ticks_msec() + int(float(test.timeoutSeconds) * 1000.0),
			})
		if active.is_empty():
			break
		await create_timer(POLL_INTERVAL_SECONDS).timeout
		var now := Time.get_ticks_msec()
		var stillActive: Array = []
		for entry in active:
			var test: Dictionary = entry.test
			var process: Dictionary = entry.process
			var pid := int(process.pid)
			var running := OS.is_process_running(pid)
			if !running:
				var seconds := float(now - int(entry.startedMsec)) / 1000.0
				var exitCode := OS.get_process_exit_code(pid)
				results.append(_result(test, exitCode == 0, "ok" if exitCode == 0 else "exit code %d" % exitCode, seconds))
				_echoLog(test, process)
			elif now >= int(entry.deadlineMsec):
				OS.kill(pid)
				var killDeadline := now + 2000
				while OS.is_process_running(pid) and Time.get_ticks_msec() < killDeadline:
					await create_timer(0.02).timeout
				var seconds := float(now - int(entry.startedMsec)) / 1000.0
				results.append(_result(test, false, "TIMED OUT after %ds (killed)" % int(test.timeoutSeconds), seconds))
				_echoLog(test, process)
			else:
				stillActive.append(entry)
		active = stillActive
	return results


func _durationHint(testName: String, profile: Dictionary) -> float:
	if profile.has(testName):
		return float(profile.get(testName, 0.0))
	return float(DURATION_HINTS.get(testName, 0.0))


func _loadDurationProfile() -> Dictionary:
	if !FileAccess.file_exists(DURATION_PROFILE_PATH):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DURATION_PROFILE_PATH))
	return parsed if parsed is Dictionary else {}


func _saveDurationProfile(profile: Dictionary, results: Array) -> void:
	for result in results:
		profile[str(result.name)] = snappedf(float(result.seconds), 0.01)
	var directory := DURATION_PROFILE_PATH.get_base_dir()
	DirAccess.make_dir_recursive_absolute(directory)
	var file := FileAccess.open(DURATION_PROFILE_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(profile, "  "))
		file.close()


func _discoverTests() -> Array:
	# A test with a sibling scene runs only as the scene: --script mode has no
	# autoloads, and TestShootoutTurnTiming.gd depends on them.
	var sceneBases = {}
	for fileName in DirAccess.get_files_at("res://Tests"):
		if fileName.begins_with("Test") and fileName.ends_with(".tscn"):
			sceneBases[fileName.get_basename()] = true
	var tests = []
	for fileName in DirAccess.get_files_at("res://Tests"):
		if !fileName.begins_with("Test") or fileName == RUNNER_NAME:
			continue
		if fileName.ends_with(".gd") and !sceneBases.has(fileName.get_basename()):
			tests.append({ "name": fileName.get_basename(), "args": ["--script", "res://Tests/" + fileName], "timeoutSeconds": SCRIPT_TIMEOUT_SECONDS, "kind": "script" })
		elif fileName.ends_with(".tscn"):
			tests.append({ "name": fileName.get_basename(), "args": ["res://Tests/" + fileName], "timeoutSeconds": SCENE_TIMEOUT_SECONDS, "kind": "scene" })
	for scenePath in EXTRA_SCENE_TESTS:
		if ResourceLoader.exists(scenePath):
			tests.append({ "name": scenePath.get_file().get_basename(), "args": [scenePath], "timeoutSeconds": SCENE_TIMEOUT_SECONDS, "kind": "scene" })
	tests.sort_custom(func(a, b): return a.name < b.name)
	return tests


func _spawnTest(test: Dictionary) -> Dictionary:
	var arguments = ["--headless", "--path", ProjectSettings.globalize_path("res://")]
	arguments.append_array(test.args)
	var logPath = _logDir() + "/" + test.name + ".log"
	# Child output does not follow the runner's own redirection, so route it
	# into a per-test log file. On Windows this goes through a tiny batch file:
	# a `cmd /C "..."` one-liner hits cmd's quote-stripping rules and breaks
	# quoting for the (spacey) Godot path.
	var quoted = ["\"%s\"" % OS.get_executable_path()]
	for argument in arguments:
		quoted.append("\"%s\"" % argument)
	var launcherPath = _logDir() + "/" + test.name + ".cmd"
	var pid = 0
	if OS.get_name() == "Windows":
		var batch = FileAccess.open(launcherPath, FileAccess.WRITE)
		batch.store_line("@echo off")
		batch.store_line(" ".join(quoted) + " > \"%s\" 2>&1" % logPath)
		batch.store_line("exit /B %ERRORLEVEL%")
		batch.close()
		pid = OS.create_process("cmd", ["/C", launcherPath])
	else:
		var command = " ".join(quoted) + " > \"%s\" 2>&1" % logPath
		pid = OS.create_process("sh", ["-c", command])
	return { "pid": pid, "logPath": logPath, "launcherPath": launcherPath }


func _logDir() -> String:
	if _runner_log_directory.is_empty():
		_runner_log_directory = OS.get_user_data_dir() + "/test-runs/runall-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(_runner_log_directory)
	return _runner_log_directory


## Each interrupted run leaves only its own PID-specific directory behind;
## clean just this runner's directory. Logs are removed as tests complete.
func _cleanLogDir() -> void:
	var directory = DirAccess.open(_logDir())
	if directory == null:
		return
	for fileName in directory.get_files():
		directory.remove(fileName)


## Prints how long the test took, echoes its captured output, and cleans the
## per-test log and launcher files. Called as each worker completes.
func _echoLog(test: Dictionary, process: Dictionary) -> void:
	print("\n===== %s (%s) =====" % [test.name, test.kind])
	var file = FileAccess.open(process.logPath, FileAccess.READ)
	if file != null:
		print(file.get_as_text())
		DirAccess.remove_absolute(process.logPath)
	DirAccess.remove_absolute(process.launcherPath)


func _result(test: Dictionary, passed: bool, detail: String, seconds: float) -> Dictionary:
	return { "name": test.name, "passed": passed, "detail": detail, "seconds": seconds, "order": int(test.get("order", 0)) }


func _printSummary(results: Array) -> void:
	print("\n===== Summary =====")
	for result in results:
		print("%s  %s  (%.1fs%s)" % ["PASS" if result.passed else "FAIL", result.name, result.seconds, "" if result.detail == "ok" else ", " + result.detail])
	var failed = results.filter(func(result): return !result.passed)
	if failed.is_empty():
		print("\nALL %d TEST(S) PASSED" % results.size())
	else:
		printerr("\n%d/%d TEST(S) FAILED" % [failed.size(), results.size()])