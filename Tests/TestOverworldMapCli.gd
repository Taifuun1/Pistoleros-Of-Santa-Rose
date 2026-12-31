extends SceneTree

## Subprocess regression tests for the map generator's fail-closed CLI policy
## (Docs/System Design/Journal/Overworld Map.md, iteration step 3): every mode
## exits with a meaningful status, invalid input refuses to bake or write, and
## no mode mutates the committed generated outputs. Each case runs a real child
## Godot process so the tested behavior is exactly the command-line contract.
## Run with: godot --headless --script res://Tests/TestOverworldMapCli.gd

const GENERATOR_SCRIPT := "res://Tools/GenerateOverworldMap.gd"
const OUTPUT_PATHS := [
	"res://Assets/Journal/OverworldMap.png",
	"res://Assets/Journal/OverworldMapOverview.png",
	"res://Data/Overworld/OverworldMapData.tres",
]

var failures := 0
var checks := 0
var _storage_root := ""
var _process_counter := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_storage_root = "user://test-runs/TestOverworldMapCli-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(_storage_root)
	print("--- Generator CLI exit statuses ---")
	var outputsBefore := _outputHashes()
	var previewDir := _storage_root + "/preview"

	var checkResult := await _runGenerator(["--check"])
	_check(checkResult["exitCode"] == 0, "--check exits 0 on current outputs")
	_check(checkResult["output"].contains("committed outputs are current"), "--check reports that the committed outputs are current")

	var surveyResult := await _runGenerator(["--survey"])
	_check(surveyResult["exitCode"] == 0, "--survey exits 0 on clean chunk data")
	_check(surveyResult["output"].contains("distinct tile keys"), "--survey still prints its palette survey")

	var paletteResult := await _runGenerator(["--palette-report"])
	_check(paletteResult["exitCode"] == 0, "--palette-report exits 0 when no source collapses and no key is unknown")
	_check(paletteResult["output"].contains("unknown keys: none"), "--palette-report reports complete key coverage")

	var previewResult := await _runGenerator(["--preview", "--orientation=aligned", "--preview-dir=%s" % previewDir])
	_check(previewResult["exitCode"] == 0, "--preview exits 0 on a clean bake")
	_check(previewResult["output"].contains("preview:"), "--preview reports the written preview files")
	var previewHashes := _directoryHashes(previewDir)
	_check(previewHashes.size() == 3, "preview writes its three files under the isolated test directory, got %d" % previewHashes.size())

	print("\n--- Invalid CLI input fails closed ---")
	var unknownArgResult := await _runGenerator(["--unknown-arg"])
	_check(unknownArgResult["exitCode"] == 1, "an unknown argument exits nonzero")
	_check(unknownArgResult["output"].contains("refusing to bake or write"), "an unknown argument refuses to bake or write")

	var badOrientationResult := await _runGenerator(["--orientation=diagonal"])
	_check(badOrientationResult["exitCode"] == 1, "an unknown orientation exits nonzero")
	_check(badOrientationResult["output"].contains("refusing to bake or write"), "an unknown orientation refuses to bake or write")

	var outputsAfter := _outputHashes()
	_check(str(outputsBefore) == str(outputsAfter), "no CLI mode changed the committed generated outputs")
	_check(_directoryHashes(previewDir) == previewHashes, "invalid CLI modes do not mutate the preview outputs")
	_removeTree(_storage_root)
	_check(!DirAccess.dir_exists_absolute(_storage_root), "test-owned logs and previews are cleaned after the run")

	if failures == 0:
		print("\nTestOverworldMapCli: %d checks passed" % checks)
		print("\nALL CHECKS PASSED")
	else:
		print("\nTestOverworldMapCli: %d passed, %d failed" % [checks - failures, failures])
		print("\n%d CHECK(S) FAILED" % failures)
	quit(failures)


## Runs the generator as a real child process with captured output, a log under
## the test root, and an independent timeout that kills a hung child.
func _runGenerator(arguments: Array) -> Dictionary:
	_process_counter += 1
	var logPath := _storage_root.path_join("case_%d.log" % _process_counter)
	var launcherPath := _storage_root.path_join("case_%d.%s" % [_process_counter, "cmd" if OS.get_name() == "Windows" else "sh"])
	var logOsPath := ProjectSettings.globalize_path(logPath)
	var launcherOsPath := ProjectSettings.globalize_path(launcherPath)
	var quoted := [str(OS.get_executable_path()).replace("\"", "")] as Array
	quoted.append("--headless")
	quoted.append("--path")
	quoted.append(ProjectSettings.globalize_path("res://"))
	quoted.append("--script")
	quoted.append(GENERATOR_SCRIPT)
	quoted.append("--")
	for argument in arguments:
		quoted.append(str(argument))
	quoted = quoted.map(func(part): return "\"%s\"" % str(part).replace("\"", "\\\""))
	var launcher := FileAccess.open(launcherPath, FileAccess.WRITE)
	if OS.get_name() == "Windows":
		launcher.store_line("@echo off")
	else:
		launcher.store_line("#!/bin/sh")
	launcher.store_line(" ".join(quoted) + " > \"%s\" 2>&1" % logOsPath)
	if OS.get_name() == "Windows":
		launcher.store_line("exit /B %ERRORLEVEL%")
	else:
		launcher.store_line("exit $?")
	launcher.close()
	var pid := OS.create_process("cmd", ["/C", launcherOsPath]) if OS.get_name() == "Windows" else OS.create_process("sh", [launcherOsPath])
	var started := Time.get_ticks_msec()
	var timeoutMs := 120000
	var timedOut := false
	if pid <= 0:
		DirAccess.remove_absolute(logOsPath)
		DirAccess.remove_absolute(launcherOsPath)
		return { "exitCode": -1, "output": "could not spawn generator", "timedOut": false }
	while OS.is_process_running(pid):
		if Time.get_ticks_msec() - started >= timeoutMs:
			OS.kill(pid)
			var killDeadline := Time.get_ticks_msec() + 2000
			while OS.is_process_running(pid) and Time.get_ticks_msec() < killDeadline:
				await create_timer(0.02).timeout
			timedOut = true
			break
		await create_timer(0.05).timeout
	var exitCode := -1 if timedOut else OS.get_process_exit_code(pid)
	var output := FileAccess.get_file_as_string(logPath)
	if timedOut:
		output += "\nTIMED OUT after %dms" % timeoutMs
	DirAccess.remove_absolute(logOsPath)
	DirAccess.remove_absolute(launcherOsPath)
	return { "exitCode": exitCode, "output": output, "timedOut": timedOut }


func _directoryHashes(directory: String) -> Dictionary:
	var hashes := {}
	if !DirAccess.dir_exists_absolute(directory):
		return hashes
	for fileName in DirAccess.get_files_at(directory):
		var path := directory.path_join(fileName)
		hashes[fileName] = FileAccess.get_md5(path)
	return hashes


func _removeTree(path: String) -> void:
	if !DirAccess.dir_exists_absolute(path):
		return
	var directory := DirAccess.open(path)
	if directory == null:
		return
	directory.list_dir_begin()
	var fileName := directory.get_next()
	while fileName != "":
		var child := path.path_join(fileName)
		if directory.current_is_dir():
			_removeTree(child)
		else:
			DirAccess.remove_absolute(child)
		fileName = directory.get_next()
	directory.list_dir_end()
	DirAccess.remove_absolute(path)


func _outputHashes() -> Dictionary:
	var hashes := {}
	for path in OUTPUT_PATHS:
		hashes[path] = FileAccess.get_md5(path) if FileAccess.file_exists(path) else ""
	return hashes


func _check(condition: bool, message: String) -> void:
	checks += 1
	if !condition:
		failures += 1
		printerr("CHECK FAILED: ", message)
