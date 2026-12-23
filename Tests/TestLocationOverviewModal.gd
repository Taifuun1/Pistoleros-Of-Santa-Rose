extends Node

## Modal ownership validation for the generated-Location overview
## (Docs/System Design/Iterative/Generated Location Polish.md §11.1).

const OverlayScene = preload("res://UI/Locations/LocationOverviewMap.tscn")

var failures := 0
var overlay
var map: LocationMapBase = null
var player: FakePlayer = null
var director: FakeDirector = null
var manager: FakeSceneManager = null


func _ready() -> void:
	overlay = OverlayScene.instantiate()
	add_child(overlay)
	await get_tree().process_frame
	_prepare()
	await _run()
	_cleanup()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _prepare() -> void:
	manager = FakeSceneManager.new()
	manager.name = "SceneManager"
	get_tree().root.add_child(manager)
	var session = GeneratedLocationSession.create(
		"Overview Modal", "ClearwaterGrove", "Clearwater Grove", Vector2i(32, 64))
	session.setLayout([Vector2i(0, 0), Vector2i(1, 0)])
	session.entryChunk = Vector2i.ZERO
	session.currentChunk = Vector2i.ZERO
	session.discover(Vector2i(0, 0))
	map = FakeMap.new()
	map.session = session
	map.entryChunk = Vector2i.ZERO
	map.currentChunk = Vector2i.ZERO
	map._resumeReady = true
	map._state = LocationMapBase.TransitionState.ACTIVE
	add_child(map)
	var entities := Node2D.new()
	entities.name = "Entities"
	map.add_child(entities)
	var actors := Node2D.new()
	actors.name = "Actors"
	entities.add_child(actors)
	player = FakePlayer.new()
	player.name = "PlayerActor"
	actors.add_child(player)
	director = FakeDirector.new()
	director.name = "LocationInteractionDirector"
	entities.add_child(director)
	map.setOverviewMap(overlay)
	overlay.bindLocation(map)


func _run() -> void:
	await _testOpenAndClose()
	await _testEntryGates()
	await _testPausedOwnership()
	await _testToggleInput()


func _testOpenAndClose() -> void:
	print("--- Overview owns modal input and restores control ---")
	_check(map.canOpenOverview(), "a settled interactive Location may open the overview")
	_check(map.openOverview(), "the overview opens")
	_check(map.isOverviewOpen() and overlay.isOpen, "map and overlay agree that the overview is open")
	_check(player.paused, "opening pauses the real player")
	_check(director.suspended, "opening suspends the interaction director")
	_check(map.blocksJournal(), "the open overview blocks the Journal")
	_check(!map.requestChunkCrossing("right"), "the open overview rejects chunk crossings")
	var fakeInteractable := Node.new()
	_check(!map.requestHerbHarvest(fakeInteractable), "the open overview rejects herb launches")
	fakeInteractable.free()

	_press_action("ui_cancel")
	_check(!map.isOverviewOpen() and !overlay.isOpen, "ui_cancel closes the overview")
	_check(!player.paused, "closing restores the player it paused")
	_check(!director.suspended, "closing resumes the interaction director")
	_check(!map.blocksJournal(), "closing restores Journal availability")


func _testEntryGates() -> void:
	print("\n--- Overview entry gates ---")
	manager.journalOpen = true
	_check(!map.canOpenOverview(), "an open Journal blocks the overview")
	manager.journalOpen = false

	map._harvestOverlay = Node.new()
	_check(!map.canOpenOverview(), "an active harvest overlay blocks the overview")
	map._harvestOverlay.free()
	map._harvestOverlay = null

	map._resumeReady = false
	_check(!map.canOpenOverview(), "the overview waits for resume readiness")
	map._resumeReady = true

	map._state = LocationMapBase.TransitionState.COMMITTING
	_check(!map.canOpenOverview(), "the overview waits for an active transition state")
	_check(map.blocksJournal(), "a non-active chunk transition blocks the Journal")
	map._state = LocationMapBase.TransitionState.ACTIVE
	_check(map.canOpenOverview(), "the settled Location is openable again")


func _testPausedOwnership() -> void:
	print("\n--- Closing restores only controls it acquired ---")
	player.paused = true
	_check(map.openOverview(), "a Location whose player is already paused can still open the overview")
	_check(player.paused, "the already-paused player stays paused")
	overlay.close()
	_check(player.paused, "closing does not clear a pause the overview did not acquire")
	player.paused = false
	_check(!map.isOverviewOpen(), "the modal state closes cleanly")


func _testToggleInput() -> void:
	print("\n--- TOGGLE_LOCATION_MAP opens and closes ---")
	await _route_action("TOGGLE_LOCATION_MAP")
	_check(map.isOverviewOpen() and overlay.isOpen, "TOGGLE_LOCATION_MAP opens the overview")
	_check(player.paused and director.suspended, "toggle-open acquires the same controls")
	await _route_action("TOGGLE_LOCATION_MAP")
	_check(!map.isOverviewOpen() and !overlay.isOpen, "TOGGLE_LOCATION_MAP closes the overview")
	_check(!player.paused and !director.suspended, "toggle-close restores the same controls")


func _press_action(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	overlay._unhandled_input(event)


## Routes a real action through the viewport so hidden-node unhandled input is
## exercised exactly as in the game.
func _route_action(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	await get_tree().process_frame
	await get_tree().process_frame


func _cleanup() -> void:
	if overlay.isOpen:
		overlay.close()
	if map != null and is_instance_valid(map):
		map.queue_free()
	if manager != null and is_instance_valid(manager):
		manager.queue_free()


func _check(condition: bool, message: String) -> bool:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
	return condition


class FakeMap extends LocationMapBase:
	func _beginGeneration() -> void:
		pass


class FakePlayer extends CharacterBody2D:
	var paused := false


class FakeDirector extends Node:
	var suspended := false

	func setSuspended(value: bool) -> void:
		suspended = value


class FakeSceneManager extends Node:
	var journalOpen := false

	func isJournalOpen() -> bool:
		return journalOpen

