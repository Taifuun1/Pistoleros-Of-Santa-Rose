extends Node

## Focused legacy-session scene check: a saved 24x48 session must keep using
## its recorded dimensions after the production definition moves to 32x64.

const LOCATION := "Clearwater Grove"
const LEGACY_SIZE := Vector2i(24, 48)
const LEGACY_SEED := 20261217

var _failures := 0
var _map: Node


func _ready() -> void:
	Locations.currentLocation = LOCATION
	GeneratedLocations.releaseAllStaticSessions()
	var session = GeneratedLocations.ensureStaticSession(
		LOCATION, "ClearwaterGrove", "Clearwater Grove", LEGACY_SIZE, Vector2i.ZERO)
	if session == null:
		_fail("the legacy static session could not be created")
		return
	session.sessionSeed = LEGACY_SEED
	_map = load("res://Location/Location Generation/Clearwater Grove/ClearwaterGrove.tscn").instantiate()
	add_child(_map)
	await _run()
	GeneratedLocations.releaseAllStaticSessions()
	get_tree().quit(1 if _failures > 0 else 0)


func _run() -> void:
	var deadline := Time.get_ticks_msec() + 10000
	while is_instance_valid(_map) and !_map.isResumeReady() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(is_instance_valid(_map) and _map.isResumeReady(), "a 24x48 legacy session becomes ready")
	if !is_instance_valid(_map) or !_map.isResumeReady():
		return
	_check(_map.chunkSize == LEGACY_SIZE, "the map uses the recorded 24x48 session size")
	_check(_map.session.chunkSize == LEGACY_SIZE, "the session keeps its recorded 24x48 size")
	var overview = _map.get_node_or_null("LocationOverviewMap")
	_check(overview != null and _map.getOverviewMap() == overview, "the legacy generated scene binds its overview")
	_check(overview != null and overview.session == _map.session, "the legacy overview uses the recorded session")
	_check(_map.generatedChunks.has(_map.currentChunk), "the entry chunk generated at the legacy size")
	var tiles: Dictionary = _map.generatedChunks.get(_map.currentChunk, {}).get("tiles", {})
	_check(int(tiles.get(Vector2i(23, 47), -1)) >= 0, "legacy generation includes the 24x48 bottom-right cell")
	deadline = Time.get_ticks_msec() + 10000
	while !_map.isGenerationIdle() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(_map.isGenerationIdle(), "legacy neighborhood generation settles")
	print("LEGACY GENERATED LOCATION SIZE: ", "PASS" if _failures == 0 else "FAIL")


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		_fail(message)


func _fail(message: String) -> void:
	_failures += 1
	printerr("FAIL: ", message)
