extends Node
class_name SceneManager

## Base scene of the game. Loads and swaps all gameplay scenes, with a
## built-in fade transition and a loading screen for scenes that take time
## to load.

signal scene_change_started(sceneKey)
signal scene_changed(sceneKey)

const EncounterRequestScript = preload("res://Shootout/EncounterRequest.gd")
const NewGameCoordinatorScript = preload("res://Globals/NewGameCoordinator.gd")
const FlairScene := preload("res://UI/Flair/Flair.tscn")

## Authored return-routing sources (no second geometry table): the map manifest
## resolves a Location id to its chunk/tile, the chunk data script holds
## isTown/pregenerated.
const MAP_MANIFEST_PATH := "res://Data/Overworld/OverworldMapData.tres"
const CHUNK_DATA_PATH := "res://Overworld/Overworld Chunks/#%d#%d.gd"

## Logical scene keys mapped to scene paths. Location paths are formatted
## with the "location" context value (see _resolveScenePath).
const SCENES := {
	"main_menu": "res://UI/Main Menu/MainMenu.tscn",
	"overworld": "res://Overworld/Overworld.tscn",
	"cutscene": "res://Cutscenes/Cutscene.tscn",
	"shootout": "res://Shootout/Shootout.tscn",
	# Generic location loader; reads Locations.currentLocation / currentQuest.
	"location": "res://Location/Locations/Location.tscn",
	# Pregenerated location loaded directly from its scene.
	"pregenerated_location": "res://Location/Locations/{location}/{location}.tscn",
	# WFC-generated location; the file name strips whitespace.
	"wfc_location": "res://Location/Location Generation/{location}/{file}.tscn",
	# Generic vendor room shell; loads the interior from VendorCatalog.
	"vendor_room": "res://Location/Vendors/VendorRoom.tscn",
	# Production Poker table scene.
	"poker": "res://Minigames/Poker/Poker.tscn",
}

## Scene loaded on game start.
@export var initialScene := "main_menu"
## Duration of the fade out / fade in, in seconds.
@export var fadeDuration := 0.3
## How long a load may take before the loading screen is shown, in seconds.
@export var loadingScreenDelay := 0.2
## Overworld-boundary save checkpoints. Scene-run tests instantiate this manager
## instead of being the live session, so they turn it off and save explicitly
## through the SaveGame service.
@export var autosaveEnabled := true
## Optional test overrides; negative values keep the Flair scene defaults.
@export var flairEntranceDuration := -1.0
@export var flairHoldDuration := -1.0
@export var flairExitDuration := -1.0

var currentSceneKey := ""
var transitioning := false

@onready var currentSceneContainer: Node = $CurrentScene
@onready var fadeRect: ColorRect = $TransitionLayer/FadeRect
@onready var loadingScreen: Control = $TransitionLayer/LoadingScreen
@onready var flairLayer: CanvasLayer = $FlairLayer
@onready var journal: Journal = $JournalLayer/Journal
@onready var vendorMenu: Control = $VendorLayer/VendorMenu
@onready var eventPopup: Control = $EventLayer/EventPopup
@onready var questDebugPanel: Control = $DebugLayer/QuestDebugPanel

## Per-scene Journal availability policy (Journal.md): the Overworld and
## normal Locations initially. Cutscenes, Shootouts, minigames and the main
## menu stay blocked until an explicit decision extends this list. Vendor rooms
## allow the Journal while the VendorMenu itself is closed.
@export var journalAllowedScenes: Array[String] = ["overworld", "location", "pregenerated_location", "wfc_location", "vendor_room"]

## How long a generated Location may take to report resume readiness before a
## checkpoint is skipped. The scene still finishes generating; it just cannot be
## captured as a valid resume point yet.
const GENERATED_LOCATION_READY_TIMEOUT_SECONDS := 15.0

var _pauseCoordinator: ModalPauseCoordinator
## Parent Location + safe door position captured when entering a vendor room.
var _vendorReturnContext := {}
## Origin Location/position captured when opening a production Poker table.
var _pokerReturnContext := {}
var _eventInventoryOpen := false
## Launch request, captured origin and one-shot result state for a Shootout.
var _shootoutContext := {}
var _nextShootoutResultNumber := 0
## One-shot: New Game leaves the Overworld for the tutorial's first Location, and
## that reset state is not a resumable session (the save payload has no Location
## state), so the transition writes no checkpoint.
var _suppressNextCheckpoint := false


func _ready() -> void:
	# Start from a black screen so the initial scene fades in.
	fadeRect.modulate.a = 1.0
	# The Journal is a persistent modal owned by the layer below the
	# transitions; its open/close and pause policy live here. The VendorMenu
	# shares the same pause coordinator and its own layer.
	_pauseCoordinator = ModalPauseCoordinator.new(get_tree())
	journal.pauseCoordinator = _pauseCoordinator
	vendorMenu.pauseCoordinator = _pauseCoordinator
	vendorMenu.musicProvider = get_node_or_null("/root/MusicPlayer")
	eventPopup.configure(get_node_or_null("/root/Events"), _pauseCoordinator, get_node_or_null("/root/MusicPlayer"))
	eventPopup.inventory_requested.connect(openEventInventory)
	journal.closed.connect(_on_journal_closed)
	questDebugPanel.pauseCoordinator = _pauseCoordinator
	questDebugPanel.debugService = get_node_or_null("/root/QuestDebug")
	scene_change_started.connect(_on_scene_change_started)
	_syncInventoryPolicy()
	if initialScene != "":
		change_scene(initialScene)


## Returns the currently active gameplay scene.
func get_current_scene() -> Node:
	if currentSceneContainer.get_child_count() == 0:
		return null
	return currentSceneContainer.get_child(0)


## Launches one validated encounter and owns its return context. Accepts an
## EncounterRequest or the options Dictionary that builds one; invalid requests
## never transition and production never falls back to the debug encounter.
func launchShootout(requestOptions) -> bool:
	if transitioning or currentSceneKey == "shootout" or !_shootoutContext.is_empty():
		return false
	var request = requestOptions
	if !_isEncounterRequest(request):
		request = EncounterRequestScript.make(requestOptions if requestOptions is Dictionary else {}, null, Locations)
	if !request.isValid():
		push_warning("SceneManager: Shootout launch rejected (%s)." % request.reason())
		return false
	var origin := _captureShootoutOrigin()
	if !request.origin.is_empty():
		for key in request.origin:
			origin[key] = request.origin[key]
	request.origin = origin
	if !request.isValid():
		push_warning("SceneManager: Shootout origin rejected (%s)." % request.reason())
		return false
	var shootoutGlobals = get_node_or_null("/root/Shootout")
	if shootoutGlobals == null or !shootoutGlobals.has_method("setPendingRequest"):
		push_warning("SceneManager: the Shootout launcher is unavailable.")
		return false
	if !shootoutGlobals.setPendingRequest(request):
		push_warning("SceneManager: another Shootout request is already pending.")
		return false
	_nextShootoutResultNumber += 1
	_shootoutContext = {
		"request": request,
		"origin": origin.duplicate(true),
		"result_id": "shootout:%d" % _nextShootoutResultNumber,
		"handled": false,
		"scene": null,
	}
	change_scene("shootout")
	return true


func hasPendingShootout() -> bool:
	return !_shootoutContext.is_empty()


## Main Menu New Game entry point. Resets every domain to its canonical initial
## state, closes modals and clears transient contexts. The first quest is a
## tutorial confined to the premade Pistoleros Regroup Locations, so a new game
## opens inside Finch Pond; the tutorial's final exit hands the party back to the
## Overworld.
const TUTORIAL_START_LOCATION := "Finch Pond"
const TUTORIAL_START_POSITION := Vector2i(275, 475)

func startNewGame(seedValue := 0) -> void:
	if transitioning:
		return
	_eventInventoryOpen = false
	if vendorMenu.isOpen:
		vendorMenu.close()
	if journal.isOpen:
		journal.close()
	if questDebugPanel.isOpen:
		questDebugPanel.close()
	if eventPopup.isOpen:
		eventPopup.closePresentation()
	_vendorReturnContext = {}
	_pokerReturnContext = {}
	_shootoutContext = {}
	# New Game always starts from a running, unpaused scene.
	get_tree().paused = false
	var shootoutGlobals = get_node_or_null("/root/Shootout")
	if shootoutGlobals != null and shootoutGlobals.has_method("clearPendingRequest"):
		shootoutGlobals.clearPendingRequest()
	NewGameCoordinatorScript.resetDomains(get_tree().root, seedValue)
	Locations.currentQuest = "Pistoleros Regroup"
	# The opening cutscene owns the first visual beat. It loads its own Finch
	# Pond setting, so New Game does not instantiate a Location first.
	Cutscene.cutsceneArc = "Pistoleros Regroup"
	Cutscene.cutsceneName = "Finch Pond"
	_suppressNextCheckpoint = currentSceneKey == "overworld"
	Locations.currentLocation = {
		"location": TUTORIAL_START_LOCATION,
		"playerPosition": TUTORIAL_START_POSITION,
	}
	_writeInitialTutorialCheckpoint()
	change_scene("cutscene")


## Main Menu Continue entry point: restores the stored save through the one save
## service and resumes the recorded scene (Overworld or a safe Location at the
## recorded position). A rejected or missing save leaves the current session and
## scene untouched.
func continueGame() -> bool:
	if transitioning or !hasValidSave():
		return false
	_eventInventoryOpen = false
	if vendorMenu.isOpen:
		vendorMenu.close()
	if journal.isOpen:
		journal.close()
	if questDebugPanel.isOpen:
		questDebugPanel.close()
	if eventPopup.isOpen:
		eventPopup.closePresentation()
	_cancelActiveEvent()
	_vendorReturnContext = {}
	_pokerReturnContext = {}
	_shootoutContext = {}
	get_tree().paused = false
	var shootoutGlobals = get_node_or_null("/root/Shootout")
	if shootoutGlobals != null and shootoutGlobals.has_method("clearPendingRequest"):
		shootoutGlobals.clearPendingRequest()
	var restored: Dictionary = loadSave()
	if !bool(restored.get("success", false)):
		return false
	var resume: Dictionary = Locations.getResumeContext()
	var resumeSceneKey := str(resume.get("sceneKey", "overworld"))
	var resumeContext = resume.get("context", {})
	if !SCENES.has(resumeSceneKey):
		resumeSceneKey = "overworld"
		resumeContext = {}
	change_scene(resumeSceneKey, resumeContext)
	return true


func hasValidSave() -> bool:
	var saveGame = get_node_or_null("/root/SaveGame")
	return saveGame != null and saveGame.has_method("hasValidSave") and saveGame.hasValidSave()


## Restores the stored save through the shared service. Failures are reported to
## the caller instead of half-applying: the service restores the previous session
## when a domain rejects its payload.
func loadSave() -> Dictionary:
	var saveGame = get_node_or_null("/root/SaveGame")
	if saveGame == null or !saveGame.has_method("loadSave"):
		return { "success": false, "reason": "save_service_unavailable" }
	var result: Dictionary = saveGame.loadSave()
	if !bool(result.get("success", false)):
		push_warning("SceneManager: save restore rejected (%s)." % str(result.get("reason", "")))
	return result


## Writes a safe pre-cutscene tutorial checkpoint when New Game starts without an
## existing valid save. A stored session is left untouched until the first real
## boundary so New Game remains independent of it.
func _writeInitialTutorialCheckpoint() -> void:
	if !autosaveEnabled:
		return
	var saveGame = get_node_or_null("/root/SaveGame")
	if saveGame == null or !saveGame.has_method("save") or !saveGame.has_method("hasValidSave"):
		return
	if saveGame.hasValidSave():
		return
	if !Locations.captureResumeCheckpoint("location", TUTORIAL_START_POSITION):
		return
	var result: Dictionary = saveGame.save()
	if !bool(result.get("success", false)):
		push_warning("SceneManager: initial tutorial checkpoint skipped (%s)." % str(result.get("reason", "")))


## Records one save checkpoint from the live session. Failures stay warnings: a
## checkpoint must never interrupt gameplay or a transition.
func _recordSaveCheckpoint() -> void:
	if _suppressNextCheckpoint:
		_suppressNextCheckpoint = false
		return
	if !_isCurrentSceneResumeReady():
		return
	if !Locations.captureResumeCheckpoint(currentSceneKey, _currentPlayerPosition()):
		# A scene without a safe resume context must not overwrite the last
		# valid checkpoint with stale state.
		return
	if !autosaveEnabled:
		return
	var saveGame = get_node_or_null("/root/SaveGame")
	if saveGame == null or !saveGame.has_method("save"):
		return
	var result: Dictionary = saveGame.save()
	if !bool(result.get("success", false)):
		push_warning("SceneManager: save checkpoint skipped (%s)." % str(result.get("reason", "")))


func _isEncounterRequest(value) -> bool:
	return value is Object and value.has_method("isValid") and value.has_method("reason") and value.has_method("toDictionary")


## Generated Locations report readiness explicitly; every other scene type is
## ready as soon as it is in the tree.
func _isCurrentSceneResumeReady() -> bool:
	var scene := get_current_scene()
	if scene == null or !scene.has_method("isResumeReady"):
		return true
	return bool(scene.isResumeReady())


## Bounded wait for a generated Location's resumeReady signal. A failed
## generation must never hang the transition.
func _awaitGeneratedLocationReady(scene: Node) -> bool:
	if scene == null or !is_instance_valid(scene) or !scene.has_method("isResumeReady"):
		return true
	if scene.isResumeReady():
		return true
	var deadline := Time.get_ticks_msec() + int(GENERATED_LOCATION_READY_TIMEOUT_SECONDS * 1000.0)
	while is_instance_valid(scene) and !scene.isResumeReady():
		if Time.get_ticks_msec() >= deadline:
			push_warning("SceneManager: the generated Location did not become resume-ready.")
			return false
		await get_tree().process_frame
	return is_instance_valid(scene) and scene.isResumeReady()


## Exact enough to restore the launching context. The Overworld autoload already
## reseeds spawnChunk/spawnTile from the destroyed scene's exact player position;
## Location origins keep their location value and player position.
func _captureShootoutOrigin() -> Dictionary:
	var origin := {
		"sceneKey": currentSceneKey,
		"location": _duplicateLocationValue(Locations.currentLocation),
		"trailState": Locations.exportState(),
	}
	if currentSceneKey == "overworld":
		var provider = get_node_or_null("/root/Overworld")
		if provider != null and provider.has_method("getOverworldMapPosition"):
			var positionInfo: Dictionary = provider.getOverworldMapPosition()
			if bool(positionInfo.get("valid", false)):
				origin["worldPosition"] = positionInfo.get("world_position", Vector2.ZERO)
	else:
		var player := _findScenePlayer()
		if player is Node2D:
			origin["playerPosition"] = (player as Node2D).global_position
		if currentSceneKey == "wfc_location":
			var scene := get_current_scene()
			if scene != null and scene.has_method("getShootoutOriginContext"):
				var generatedContext: Dictionary = scene.getShootoutOriginContext()
				for keyValue in generatedContext:
					if str(keyValue) != "trailState":
						origin[keyValue] = generatedContext[keyValue]
	return origin


func _findScenePlayer() -> Node:
	var scene := get_current_scene()
	if scene == null:
		return null
	for path in ["Entities/Actors/PlayerActor", "Actors/PlayerOverworldActor"]:
		var player = scene.get_node_or_null(path)
		if player != null:
			return player
	return null


## Exact live player position for a safe-boundary checkpoint. Location players
## join the shared location_player group; the Overworld actor falls back to the
## scene's authored player path.
func _currentPlayerPosition() -> Vector2:
	var scene := get_current_scene()
	if scene == null:
		return Vector2.ZERO
	for actor in get_tree().get_nodes_in_group("location_player"):
		if actor is Node2D and scene.is_ancestor_of(actor):
			return (actor as Node2D).global_position
	var player := _findScenePlayer()
	if player is Node2D:
		return (player as Node2D).global_position
	return Vector2.ZERO


func _connectShootoutResult(scene: Node) -> void:
	if _shootoutContext.is_empty() or bool(_shootoutContext.get("handled", false)):
		return
	if !scene.has_signal("shootoutEnded"):
		return
	var resultCallable := Callable(self, "_on_shootout_ended")
	if !scene.is_connected("shootoutEnded", resultCallable):
		scene.connect("shootoutEnded", resultCallable)
	_shootoutContext["scene"] = scene


func _disconnectShootoutResult() -> void:
	var scene = _shootoutContext.get("scene", null)
	if is_instance_valid(scene) and scene.is_connected("shootoutEnded", Callable(self, "_on_shootout_ended")):
		scene.disconnect("shootoutEnded", Callable(self, "_on_shootout_ended"))


## One-shot result handoff. Party/loot results are already committed by the
## Shootout; this only clears the request and routes the return: Vamoose goes to
## the recorded Town/checkpoint, every other outcome restores the launch origin.
func _on_shootout_ended(_winningSide: String, results: Dictionary) -> void:
	if _shootoutContext.is_empty() or bool(_shootoutContext.get("handled", false)):
		return
	_shootoutContext["handled"] = true
	_disconnectShootoutResult()
	var shootoutGlobals = get_node_or_null("/root/Shootout")
	if shootoutGlobals != null and shootoutGlobals.has_method("clearPendingRequest"):
		shootoutGlobals.clearPendingRequest()
	if ["victory", "defeat", "fled", "vamoose"].has(str(results.get("outcome", ""))):
		_fan_out_completed_shootout(str(_shootoutContext.get("result_id", "")), results)
	_applyQuestEncounterResult(_shootoutContext.get("request", null), results)
	var origin: Dictionary = _shootoutContext.get("origin", {})
	if str(results.get("outcome", "")) == "vamoose" and _routeVamooseReturn():
		_shootoutContext = {}
		return
	if !_restoreShootoutOrigin(origin):
		push_warning("SceneManager: could not restore the Shootout origin; staying in the current scene.")
		_shootoutContext = {}


## One fan-out for an acknowledged Shootout result. Party keeps the single
## existing duration decrement; Supplies receives the same result id for its
## separate Meal/Leisure duration layer. Rejected launches and failed loads
## never reach this seam, and _shootoutContext.handled prevents duplicates.
func _fan_out_completed_shootout(resultId: String, results: Dictionary) -> void:
	var outcome := str(results.get("outcome", ""))
	if !["victory", "defeat", "fled", "vamoose"].has(outcome):
		return
	var partyService = get_node_or_null("/root/Party")
	if partyService != null and partyService.has_method("consumeCompletedShootout"):
		partyService.consumeCompletedShootout()
	var suppliesService = get_node_or_null("/root/Supplies")
	if suppliesService != null and suppliesService.has_method("onShootoutCompleted"):
		suppliesService.onShootoutCompleted(resultId, outcome)


## Quest encounters commit through the one acknowledged Shootout result. The
## request supplies the objective identity; Quests decides whether it is current.
func _applyQuestEncounterResult(request, results: Dictionary) -> void:
	if request == null or str(request.source) != "quest":
		return
	if str(results.get("outcome", "")) != "victory" or bool(results.get("fled", false)):
		return
	var progression = request.progression
	if !(progression is Dictionary):
		push_warning("SceneManager: quest encounter has invalid progression data.")
		return
	var questId := str(progression.get("questId", progression.get("quest_id", "")))
	var objectiveId := str(progression.get("objectiveId", progression.get("objective_id", "")))
	if questId.is_empty() or objectiveId.is_empty():
		push_warning("SceneManager: quest encounter is missing its objective identity.")
		return
	var quests = get_node_or_null("/root/Quests")
	if quests == null or !quests.has_method("completeObjective"):
		push_warning("SceneManager: the Quests service is unavailable.")
		return
	if !bool(quests.call("completeObjective", questId, objectiveId)):
		push_warning("SceneManager: quest encounter result rejected (%s:%s)." % [questId, objectiveId])


## Vamoose return (Docs/System Design/System Coherence.md, outcome routing):
## one Vamoose command halves money and removes the selected carried stacks, the
## Trail ends, and the party is thrown to the active quest checkpoint when one
## exists, else the recorded last Town. A Town also applies recovery once
## through the single Locations command. A non-town checkpoint is restored at
## its authored Overworld entrance because Off Trail blocks the interior.
func _routeVamooseReturn() -> bool:
	var party = get_node_or_null("/root/Party")
	if party == null or !party.has_method("vamoose"):
		return false
	var retreat: Dictionary = party.vamoose()
	var destinationId := str(retreat.get("destination", ""))
	if destinationId == "":
		return false
	var entry := _resolveDestinationEntry(destinationId)
	var isTown := bool(entry.get("isTown", false)) or str(retreat.get("destinationKind", "")) == "town"
	if isTown:
		var locations = get_node_or_null("/root/Locations")
		if locations == null or !locations.has_method("enterTown"):
			return false
		var townResult: Dictionary = locations.enterTown(destinationId)
		if !bool(townResult.get("success", false)):
			return false
		var interiorKey := _interiorSceneKey(destinationId, bool(entry.get("pregenerated", false)))
		if interiorKey != "":
			change_scene(interiorKey, { "location": destinationId })
			return true
		_placeAtOverworldEntrance(entry)
		return true
	_endTrailIfActive()
	_placeAtOverworldEntrance(entry)
	return true


## Ends an active Trail once (no Town destination to record).
func _endTrailIfActive() -> void:
	var locations = get_node_or_null("/root/Locations")
	if locations != null and locations.has_method("isOnTrail") and locations.isOnTrail():
		locations.endTrail()


## Places the party at the destination's authored Overworld entrance and loads
## the Overworld. Falls back to the stored last-known position when the manifest
## entry is missing.
func _placeAtOverworldEntrance(entry: Dictionary) -> bool:
	if bool(entry.get("found", false)) and entry.get("chunk", null) is Vector2i and entry.get("tile", null) is Vector2i:
		var provider = get_node_or_null("/root/Overworld")
		if provider != null and provider.has_method("setSpawn"):
			provider.setSpawn(entry.chunk, entry.tile)
	change_scene("overworld")
	return true


## Resolves a Location id to its authored return metadata:
## { found, isTown, pregenerated, chunk, tile }. The map manifest supplies the
## chunk/tile and the chunk data script supplies isTown/pregenerated; both are
## the authored source of truth, never a second geometry table.
func _resolveDestinationEntry(locationId: String) -> Dictionary:
	var entry := {
		"found": false,
		"isTown": false,
		"pregenerated": false,
		"chunk": Vector2i.ZERO,
		"tile": Vector2i.ZERO,
	}
	var manifest = load(MAP_MANIFEST_PATH) if ResourceLoader.exists(MAP_MANIFEST_PATH) else null
	if manifest == null or !manifest.has_method("resolveLocation"):
		return entry
	var location: Dictionary = manifest.resolveLocation(locationId)
	if location.is_empty():
		return entry
	entry.found = true
	if location.get("chunk", null) is Vector2i:
		entry.chunk = location.chunk
	if location.get("tile", null) is Vector2i:
		entry.tile = location.tile
	var authored := _authoredChunkLocation(entry.chunk, locationId)
	entry.isTown = bool(authored.get("isTown", false))
	entry.pregenerated = bool(authored.get("pregenerated", false))
	return entry


func _authoredChunkLocation(chunk: Vector2i, locationId: String) -> Dictionary:
	var path := CHUNK_DATA_PATH % [chunk.x, chunk.y]
	if !ResourceLoader.exists(path):
		return {}
	var script = load(path)
	if script == null:
		return {}
	var instance = script.new()
	if instance == null:
		return {}
	var locations := {}
	if "locations" in instance:
		var authored = instance.locations
		if authored is Dictionary:
			locations = authored.duplicate(true)
	if instance is Node:
		instance.free()
	var locationValue = locations.get(locationId, {})
	return locationValue if locationValue is Dictionary else {}


## Interior scene key for a Town destination, trying the authored loader first
## and the other loader when the shipped scene disagrees. "" means neither
## loader has a scene, so the caller falls back to the Overworld entrance.
func _interiorSceneKey(locationId: String, pregenerated: bool) -> String:
	var primaryKey := "pregenerated_location" if pregenerated else "wfc_location"
	if ResourceLoader.exists(_resolveScenePath(primaryKey, { "location": locationId })):
		return primaryKey
	var alternateKey := "wfc_location" if pregenerated else "pregenerated_location"
	if ResourceLoader.exists(_resolveScenePath(alternateKey, { "location": locationId })):
		return alternateKey
	return ""


func _restoreShootoutOrigin(origin: Dictionary) -> bool:
	if transitioning:
		return false
	var sceneKey := str(origin.get("sceneKey", ""))
	if sceneKey == "" or sceneKey == "shootout" or !SCENES.has(sceneKey):
		return false
	var context := {}
	if sceneKey == "location" or sceneKey == "pregenerated_location" or sceneKey == "wfc_location":
		var returnLocation = _duplicateLocationValue(origin.get("location", Locations.currentLocation))
		if returnLocation is Dictionary and origin.has("playerPosition"):
			returnLocation["playerPosition"] = origin["playerPosition"]
		context["location"] = returnLocation
		if origin.has("playerPosition"):
			context["playerPosition"] = origin["playerPosition"]
		if sceneKey == "wfc_location":
			for key in ["scenePath", "definitionId", "inputSetId", "generatedSessionId", "currentChunk", "descriptor"]:
				if origin.has(key):
					context[key] = origin[key].duplicate(true) if (origin[key] is Dictionary or origin[key] is Array) else origin[key]
	# The Overworld restores from Overworld.spawnChunk/spawnTile, which its
	# _exit_tree reseeds from the exact live position before leaving.
	change_scene(sceneKey, context)
	return true



## Switches to a scene from the SCENES registry. Optional context values
## (e.g. { "location": "Clearwater Grove" }) are applied to globals and to
## the new scene's init() method, if it has one.
func change_scene(sceneKey: String, context := {}) -> void:
	if transitioning:
		push_warning("SceneManager: change to '{key}' ignored; a transition is already in progress.".format({ "key": sceneKey }))
		return
	if !SCENES.has(sceneKey):
		push_error("SceneManager: unknown scene key '{key}'.".format({ "key": sceneKey }))
		return
	change_scene_to_path(_resolveScenePath(sceneKey, context), context, sceneKey)


## Switches to a scene by resource path, for scenes not in the registry.
func change_scene_to_path(scenePath: String, context := {}, sceneKey := "") -> void:
	if transitioning:
		push_warning("SceneManager: change to '{path}' ignored; a transition is already in progress.".format({ "path": scenePath }))
		return
	transitioning = true
	_syncInventoryPolicy()
	scene_change_started.emit(sceneKey)
	fadeRect.mouse_filter = Control.MOUSE_FILTER_STOP
	if sceneKey == "shootout":
		await _playShootoutFlair()
	_swapScene(scenePath, context, sceneKey)


## Plays and frees the pre-swap Shootout flair while the outgoing scene stays
## current. The pending EncounterRequest is read but not consumed here.
func _playShootoutFlair() -> void:
	var encounterData: Dictionary = Shootout.loadPendingEncounterData()
	var text: String = Shootout.resolveFlairText(encounterData)
	var flair = FlairScene.instantiate()
	if flairEntranceDuration >= 0.0:
		flair.entranceDuration = flairEntranceDuration
	if flairHoldDuration >= 0.0:
		flair.holdDuration = flairHoldDuration
	if flairExitDuration >= 0.0:
		flair.exitDuration = flairExitDuration
	flairLayer.add_child(flair)
	await flair.play(text)
	flair.queue_free()
	await get_tree().process_frame


func _resolveScenePath(sceneKey: String, context: Dictionary) -> String:
	var scenePath: String = SCENES[sceneKey]
	if sceneKey == "pregenerated_location":
		scenePath = scenePath.format({ "location": context.get("location", Locations.currentLocation) })
	elif sceneKey == "wfc_location":
		# Expedition Locations carry their shared scene path explicitly; a unique
		# runtime id must never be formatted into a resource path.
		var explicitPath := str(context.get("scenePath", "")).strip_edges()
		if !explicitPath.is_empty() and ResourceLoader.exists(explicitPath):
			scenePath = explicitPath
		else:
			var locationName := str(context.get("location", Locations.currentLocation)).strip_edges()
			var expedition = get_node_or_null("/root/TrailExpedition")
			if expedition != null and expedition.has_method("getLocationDescriptor"):
				var descriptor: Dictionary = expedition.getLocationDescriptor(locationName)
				if !descriptor.is_empty():
					var descriptorPath := str(descriptor.get("scene_path", "")).strip_edges()
					if descriptorPath.is_empty() or !ResourceLoader.exists(descriptorPath):
						push_error("SceneManager: expedition Location '%s' has no loadable shared scene." % locationName)
						return ""
					return descriptorPath
			scenePath = scenePath.format({ "location": locationName, "file": locationName.replace(" ", "") })
	return scenePath


func _swapScene(scenePath: String, context: Dictionary, sceneKey: String) -> void:
	# Block input and fade out while the load starts on a background thread.
	fadeRect.mouse_filter = Control.MOUSE_FILTER_STOP
	var fadeOut := create_tween()
	fadeOut.tween_property(fadeRect, "modulate:a", 1.0, fadeDuration)
	# Headless test runs quit before ResourceLoader's background tasks join, so
	# they load synchronously; the game keeps the threaded path.
	var headless := DisplayServer.get_name() == "headless"
	var requestError := OK
	if !headless:
		requestError = ResourceLoader.load_threaded_request(scenePath)
	await fadeOut.finished
	var scenePacked: PackedScene = null
	if headless:
		scenePacked = load(scenePath)
		if scenePacked == null:
			requestError = ERR_CANT_OPEN
	else:
		if requestError != OK:
			push_error("SceneManager: could not start loading '{path}' (error {error}).".format({ "path": scenePath, "error": requestError }))
			await _abortTransition(sceneKey)
			return
		# Poll the load; show the loading screen only if it takes a while.
		var previousMsec := Time.get_ticks_msec()
		var elapsed := 0.0
		var status := ResourceLoader.load_threaded_get_status(scenePath)
		while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
			var now := Time.get_ticks_msec()
			elapsed += float(now - previousMsec) / 1000.0
			previousMsec = now
			if elapsed >= loadingScreenDelay:
				loadingScreen.show()
			status = ResourceLoader.load_threaded_get_status(scenePath)
		loadingScreen.hide()
		if status != ResourceLoader.THREAD_LOAD_LOADED:
			push_error("SceneManager: failed to load '{path}'.".format({ "path": scenePath }))
			await _abortTransition(sceneKey)
			return
		scenePacked = ResourceLoader.load_threaded_get(scenePath)

	if scenePacked == null:
		push_error("SceneManager: failed to load '{path}'.".format({ "path": scenePath }))
		await _abortTransition(sceneKey)
		return

	var newScene: Node = scenePacked.instantiate()
	if sceneKey == "shootout":
		# Connect before the scene enters the tree so combat can never emit a
		# result before the return handler exists.
		_connectShootoutResult(newScene)
	# Leaving the Overworld snapshots the exact player position while the live
	# actor is still registered; the payload records no scene/encounter context.
	if currentSceneKey == "overworld" and sceneKey != "overworld":
		_recordSaveCheckpoint()
	var oldScene := get_current_scene()
	currentSceneContainer.add_child(newScene)
	if oldScene != null:
		oldScene.queue_free()
	_applyContext(newScene, context)
	# A generated Location is resumable only after its chunk, player, camera and
	# discovery are ready; never capture it while it is still generating.
	if sceneKey == "wfc_location":
		await _awaitGeneratedLocationReady(newScene)
	# Scene music starts while the new scene fades in. The overworld, shootouts
	# and cutscenes drive their own music (see Globals/MusicPlayer.gd).
	MusicPlayer.on_scene_changed(sceneKey)
	currentSceneKey = sceneKey
	# A successful transition away from a vendor room completes the return.
	if sceneKey != "vendor_room" and !_vendorReturnContext.is_empty():
		_vendorReturnContext = {}
	# A successful transition away from Poker completes its one-shot return.
	if sceneKey != "poker" and !_pokerReturnContext.is_empty():
		_pokerReturnContext = {}
	# A successful return from a Shootout completes its one-shot context.
	if sceneKey != "shootout" and !_shootoutContext.is_empty() and bool(_shootoutContext.get("handled", false)):
		_shootoutContext = {}


	await _fadeIn()
	transitioning = false
	_syncInventoryPolicy()
	if sceneKey in ["location", "pregenerated_location", "wfc_location"]:
		_recordSaveCheckpoint()
	# Entering the Overworld records the checkpoint Continue resumes from: the
	# position is the entrance anchor or the restored origin at this point.
	if sceneKey == "overworld":
		_recordSaveCheckpoint()
	scene_changed.emit(sceneKey)
	if sceneKey == "wfc_location":
		_recordSaveCheckpoint()


func _applyContext(newScene: Node, context: Dictionary) -> void:
	if context.has("location"):
		Locations.currentLocation = context["location"]
	# Scenes can implement initScene(context) to receive the context.
	if newScene.has_method("initScene"):
		newScene.initScene(context)



func _fadeIn() -> void:
	var fadeIn := create_tween()
	fadeIn.tween_property(fadeRect, "modulate:a", 0.0, fadeDuration)
	await fadeIn.finished
	fadeRect.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _abortTransition(failedSceneKey := "") -> void:
	loadingScreen.hide()
	_suppressNextCheckpoint = false
	# A failed vendor-room entry must not leave a stale return context behind;
	# a failed return keeps the vendor room and its context intact.
	if failedSceneKey == "vendor_room":
		_vendorReturnContext = {}
	if failedSceneKey == "poker":
		_pokerReturnContext = {}
	# A failed Shootout load consumes no results and leaves no stale request.
	if failedSceneKey == "shootout":
		var shootoutGlobals = get_node_or_null("/root/Shootout")
		if shootoutGlobals != null and shootoutGlobals.has_method("clearPendingRequest"):
			shootoutGlobals.clearPendingRequest()
		_shootoutContext = {}
	# An acknowledged result whose origin return fails must clear its one-shot
	# context; otherwise a later launch sees a permanently pending encounter.
	if !_shootoutContext.is_empty() and bool(_shootoutContext.get("handled", false)):
		_shootoutContext = {}
	await _fadeIn()
	transitioning = false
	_syncInventoryPolicy()


## Domain mutation policy is separate from Journal visibility: only scenes that
## permit the Journal may equip/drop, and transitions always fail closed.
func _syncInventoryPolicy() -> void:
	var party = get_node_or_null("/root/Party")
	if party != null and party.has_method("setInventoryManagementAllowed"):
		party.setInventoryManagementAllowed(!transitioning and journalAllowedScenes.has(currentSceneKey))


func canOpenJournal() -> bool:
	if transitioning or !journalAllowedScenes.has(currentSceneKey) or vendorMenu.isOpen or questDebugPanel.isOpen or isEventOpen():
		return false
	var scene = get_current_scene()
	if scene != null and scene.has_method("blocksJournal") and bool(scene.blocksJournal()):
		return false
	return true


func isEventOpen() -> bool:
	return eventPopup != null and eventPopup.isOpen


func openEventInventory() -> bool:
	if _eventInventoryOpen or transitioning:
		return false
	var service = get_node_or_null("/root/Events")
	if service == null or !service.isResultHeld():
		return false
	var view: Dictionary = service.getView()
	if !bool(view.get("can_manage_inventory", false)):
		return false
	if !eventPopup.isOpen or journal.isOpen or vendorMenu.isOpen or questDebugPanel.isOpen:
		return false
	if !journalAllowedScenes.has(currentSceneKey):
		return false
	_eventInventoryOpen = true
	eventPopup.suspendForInventory()
	journal.selectTab("inventory")
	journal.open()
	if !journal.isOpen:
		_eventInventoryOpen = false
		eventPopup.resumeFromInventory()
		return false
	return true


func closeEventInventory() -> void:
	if !_eventInventoryOpen:
		return
	if journal.isOpen:
		journal.close()
	if !journal.isOpen:
		_on_journal_closed()


func _on_journal_closed() -> void:
	if !_eventInventoryOpen:
		return
	_eventInventoryOpen = false
	if eventPopup.isOpen:
		eventPopup.resumeFromInventory()


## Read-only modal query for Location overlays; never opens or mutates the Journal.
func isJournalOpen() -> bool:
	return journal != null and journal.isOpen


func toggleJournal() -> void:
	if vendorMenu.isOpen or questDebugPanel.isOpen:
		return
	if journal.isOpen:
		journal.close()
	elif !isEventOpen() and canOpenJournal():
		journal.open()


## Captures the parent Location + safe exterior position and enters a vendor
## room. Returns false without transitioning for invalid vendors, nested rooms,
## modals or blocked scenes.
func enterVendorRoom(vendorId: String, returnPosition := Vector2.ZERO) -> bool:
	if transitioning or currentSceneKey == "vendor_room":
		return false
	if !journalAllowedScenes.has(currentSceneKey) or currentSceneKey == "overworld":
		return false
	if journal.isOpen or vendorMenu.isOpen or questDebugPanel.isOpen or isEventOpen():
		return false
	var vendor = _vendorDefinition(vendorId)
	if vendor.is_empty():
		return false
	var roomScene = str(vendor.get("roomScene", ""))
	if roomScene == "" or !ResourceLoader.exists(roomScene):
		return false
	_vendorReturnContext = {
		"sceneKey": currentSceneKey,
		"location": _duplicateLocationValue(Locations.currentLocation),
		"playerPosition": returnPosition,
	}
	change_scene("vendor_room", { "vendorId": vendorId })
	return true


## Restores the captured parent Location and safe door position. The context is
## cleared only after the parent scene loads successfully.
func exitVendorRoom() -> bool:
	if transitioning or currentSceneKey != "vendor_room" or _vendorReturnContext.is_empty():
		return false
	var returnSceneKey = str(_vendorReturnContext.get("sceneKey", ""))
	if returnSceneKey == "":
		return false
	var returnPosition = _vendorReturnContext.get("playerPosition", Vector2.ZERO)
	var returnLocation = _vendorReturnContext.get("location", "")
	if returnLocation is Dictionary:
		returnLocation = returnLocation.duplicate(true)
		returnLocation["playerPosition"] = returnPosition
		Locations.currentLocation = returnLocation
		change_scene(returnSceneKey, { "location": Locations.currentLocation })
		return true
	if str(returnLocation) == "":
		return false
	Locations.currentLocation = str(returnLocation)
	change_scene(returnSceneKey, { "location": Locations.currentLocation, "playerPosition": returnPosition })
	return true


## Opens the production Poker table from a Location, recording the exact origin
## scene, Location and player position for one return.
func openPoker(context := {}) -> bool:
	if transitioning or currentSceneKey == "poker" or !_pokerReturnContext.is_empty():
		return false
	if journal.isOpen or vendorMenu.isOpen or questDebugPanel.isOpen or isEventOpen():
		return false
	if !journalAllowedScenes.has(currentSceneKey) or currentSceneKey == "overworld" or currentSceneKey == "vendor_room":
		return false
	_pokerReturnContext = {
		"sceneKey": currentSceneKey,
		"location": _duplicateLocationValue(Locations.currentLocation),
		"playerPosition": _currentPlayerPosition(),
	}
	var pokerContext: Dictionary = (context as Dictionary).duplicate(true) if context is Dictionary else {}
	change_scene("poker", pokerContext)
	return true


## Restores the exact captured Poker origin once and clears its context.
func closePoker() -> bool:
	if transitioning or currentSceneKey != "poker" or _pokerReturnContext.is_empty():
		return false
	var returnSceneKey := str(_pokerReturnContext.get("sceneKey", ""))
	if returnSceneKey == "" or returnSceneKey == "poker" or !SCENES.has(returnSceneKey):
		return false
	var returnPosition = _pokerReturnContext.get("playerPosition", Vector2.ZERO)
	var returnLocation = _duplicateLocationValue(_pokerReturnContext.get("location", Locations.currentLocation))
	var returnContext := { "playerPosition": returnPosition }
	if returnLocation is Dictionary:
		var locationCopy: Dictionary = (returnLocation as Dictionary).duplicate(true)
		locationCopy["playerPosition"] = returnPosition
		Locations.currentLocation = locationCopy
		returnContext["location"] = locationCopy
	elif typeof(returnLocation) == TYPE_STRING and !str(returnLocation).strip_edges().is_empty():
		Locations.currentLocation = str(returnLocation)
		returnContext["location"] = Locations.currentLocation
	else:
		return false
	_suppressNextCheckpoint = true
	change_scene(returnSceneKey, returnContext)
	return true


func openVendor(vendorId: String) -> bool:
	if transitioning or currentSceneKey != "vendor_room" or journal.isOpen or vendorMenu.isOpen or questDebugPanel.isOpen or isEventOpen():
		return false
	return vendorMenu.open(vendorId)


func closeVendor() -> void:
	vendorMenu.close()


func canOpenVendor() -> bool:
	return !transitioning and currentSceneKey == "vendor_room" and !journal.isOpen and !vendorMenu.isOpen and !questDebugPanel.isOpen and !isEventOpen()


## Debug-only F10 panel policy (Docs/System Design/Iterative/Debug Quest State.md):
## release builds and non-debug sessions always fail closed.
func isQuestDebugOpen() -> bool:
	return questDebugPanel != null and questDebugPanel.isOpen


func canOpenQuestDebug() -> bool:
	if transitioning or questDebugPanel == null or !questDebugPanel.isEnabled():
		return false
	return !journal.isOpen and !vendorMenu.isOpen and !isEventOpen()


func toggleQuestDebug() -> bool:
	if questDebugPanel == null or !questDebugPanel.isEnabled():
		return false
	if questDebugPanel.isOpen:
		questDebugPanel.close()
	elif canOpenQuestDebug():
		questDebugPanel.open()
	return questDebugPanel.isOpen


func _vendorDefinition(vendorId: String) -> Dictionary:
	var vendors = get_node_or_null("/root/Vendors")
	if vendors == null or !vendors.has_method("getVendorDefinition"):
		return {}
	return vendors.getVendorDefinition(vendorId)


func _duplicateLocationValue(value):
	return value.duplicate(true) if value is Dictionary else value


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).pressed and !(event as InputEventKey).echo:
		var keyEvent: InputEventKey = event
		if keyEvent.keycode == KEY_F10 or keyEvent.physical_keycode == KEY_F10:
			if questDebugPanel != null and questDebugPanel.isEnabled():
				get_viewport().set_input_as_handled()
				if !isEventOpen():
					toggleQuestDebug()
			return
	if event.is_action_pressed("TOGGLE_JOURNAL"):
		if vendorMenu.isOpen or isQuestDebugOpen() or (isEventOpen() and !_eventInventoryOpen):
			get_viewport().set_input_as_handled()
			return
		toggleJournal()
		get_viewport().set_input_as_handled()


func _cancelActiveEvent() -> void:
	var service = get_node_or_null("/root/Events")
	if service != null and service.has_method("cancelActive"):
		service.cancelActive()


func _on_scene_change_started(_sceneKey) -> void:
	# Modals are not allowed to survive a scene change.
	_eventInventoryOpen = false
	if eventPopup.isOpen:
		eventPopup.closePresentation()
	var eventsService = get_node_or_null("/root/Events")
	if eventsService != null and !eventsService.isCommitting():
		_cancelActiveEvent()
	if questDebugPanel.isOpen:
		questDebugPanel.close()
	if vendorMenu.isOpen:
		vendorMenu.close()
	if journal.isOpen:
		journal.close()
