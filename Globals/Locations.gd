extends Node

## Authoritative On/Off Trail lifecycle (Docs/System Design/System Coherence.md)
## Only a Town entry/command starts or ends a
## Trail; scene presence alone never changes this state. Vendors react to
## trailDeparted so rolled stock resets only on an explicit Trail start.

signal trailDeparted(departureId: int)
signal trailStateChanged(onTrail: bool)
## Emitted once per Town entry through enterTown(); recovery consumers listen
## here instead of polling scene loads (vendor-room returns do not fire it).
signal townEntered(locationId: String)

const STATE_FORMAT_VERSION := 2
## Scene keys whose exact context can be restored by Continue. A checkpoint is
## only captured after the scene is fully initialized; transient cutscene,
## Shootout, menu and vendor-room state is never resumable.
const RESUMABLE_SCENE_KEYS := ["overworld", "location", "pregenerated_location", "wfc_location"]
const DEFAULT_RESUME := { "sceneKey": "overworld" }

var currentLocation = "Clearwater Grove"
var currentQuest = "Pistoleros Regroup"
## Whether currentLocation was entered as a Town. Authored per Location entry
## in the Overworld chunk script; not inferred from vendor or scene data.
var currentLocationIsTown := false
var lastTownId := ""
var onTrail := false

var actorId = 0

var playerPosition

var trailDepartureId = 0
## Debug/New Game seed override for generated-session rolls. Zero means a fresh
## time/entropy seed per roll; a non-zero value makes rolls deterministic until
## the next New Game reset.
var generationSeedOverride := 0
var _generationSeedCounter := 0
var _resume = DEFAULT_RESUME.duplicate(true)


func isOnTrail() -> bool:
	return onTrail


func isCurrentLocationTown() -> bool:
	return currentLocationIsTown


## The Town recorded by the last enterTown() call; Vamoose returns here when no
## quest checkpoint is available.
func getLastTownId() -> String:
	return lastTownId


## Enters a designated Town through the Overworld entrance. Records the Town and
## ends an active Trail once. Repeated Town entry is idempotent.
func enterTown(locationId: String) -> Dictionary:
	var normalizedId := _normalizedLocationId(locationId)
	if normalizedId == "":
		return _failure("invalid_location")
	currentLocation = normalizedId
	currentLocationIsTown = true
	lastTownId = normalizedId
	var endedTrail := false
	if onTrail:
		onTrail = false
		endedTrail = true
		trailStateChanged.emit(false)
	townEntered.emit(normalizedId)
	return {
		"success": true,
		"reason": "",
		"endedTrail": endedTrail,
		"lastTownId": lastTownId,
	}


## Enters a non-town Location through the Overworld entrance. Does not end an
## active Trail.
func enterNonTownLocation(locationId: String) -> Dictionary:
	var normalizedId := _normalizedLocationId(locationId)
	if normalizedId == "":
		return _failure("invalid_location")
	currentLocation = normalizedId
	currentLocationIsTown = false
	return { "success": true, "reason": "" }


## Marks the Overworld as the active context so a stale Town flag cannot start a
## Trail from a scene that has no departure interaction.
func enterOverworld() -> void:
	currentLocationIsTown = false


## Starts a Trail from a Town while Off Trail. Sets the state before emitting,
## so listeners see the correct state when stock resets.
func startTrail() -> Dictionary:
	if onTrail:
		return _failure("already_on_trail")
	if !currentLocationIsTown:
		return _failure("not_in_town")
	onTrail = true
	# The departure interaction leaves the Town immediately; clear the flag so
	# a repeated call cannot start a second Trail while this one is active.
	currentLocationIsTown = false
	trailDepartureId += 1
	trailDeparted.emit(trailDepartureId)
	trailStateChanged.emit(true)
	return {
		"success": true,
		"reason": "",
		"departureId": trailDepartureId,
	}


## Ends an active Trail without recording a Town destination.
func endTrail() -> Dictionary:
	if !onTrail:
		return _failure("not_on_trail")
	onTrail = false
	trailStateChanged.emit(false)
	return { "success": true, "reason": "" }


## Non-town Locations require an active Trail. Town access is always allowed.
func canAccessLocation(isTown: bool) -> bool:
	return isTown or onTrail


func canApplyAttrition() -> bool:
	return onTrail


func canGrantLoot() -> bool:
	return onTrail


## Captures the exact safe-boundary resume context for the current scene. Only a
## fully initialized resumable scene calls this, and a failed capture changes
## nothing. Positions are normalized to plain String-keyed JSON data.
func captureResumeCheckpoint(sceneKey: String, playerPosition := Vector2.INF) -> bool:
	var key := str(sceneKey)
	if !RESUMABLE_SCENE_KEYS.has(key):
		return false
	if key == "overworld":
		_resume = DEFAULT_RESUME.duplicate(true)
		return true
	if key == "location":
		if !(currentLocation is Dictionary):
			return false
		var locationId := str(currentLocation.get("location", currentLocation.get(&"location", ""))).strip_edges()
		if locationId.is_empty():
			return false
		var locationPosition = currentLocation.get("playerPosition", currentLocation.get(&"playerPosition", null))
		var position := _resolvedPosition(playerPosition, locationPosition)
		_resume = {
			"sceneKey": "location",
			"location": {
				"location": locationId,
				"playerPosition": _positionData(position),
			},
			"currentQuest": str(currentQuest),
		}
		return true
	var locationId := str(currentLocation).strip_edges() if typeof(currentLocation) == TYPE_STRING else ""
	if locationId.is_empty():
		return false
	var position := _resolvedPosition(playerPosition, null)
	var resume := {
		"sceneKey": key,
		"location": locationId,
		"playerPosition": _positionData(position),
		"currentQuest": str(currentQuest),
	}
	if key == "wfc_location":
		# A generated Location is checkpoint-ready only through its owning
		# session; without one the checkpoint would resume into a lost area.
		# Static Locations persist through GeneratedLocations, expedition
		# Locations exclusively through TrailExpedition.
		var generated = get_node_or_null("/root/GeneratedLocations")
		var metadata := {}
		if generated != null and generated.has_method("getResumeMetadata"):
			metadata = generated.getResumeMetadata(locationId)
		if metadata.is_empty():
			var expedition = get_node_or_null("/root/TrailExpedition")
			if expedition != null and expedition.has_method("getResumeMetadata"):
				metadata = expedition.getResumeMetadata(locationId)
		if metadata.is_empty():
			return false
		resume["generatedSessionId"] = str(metadata.get("sessionId", ""))
		resume["currentChunk"] = _cellData(metadata.get("currentChunk", Vector2i.ZERO))
	_resume = resume
	return true


## Defensive copy of the last safe-boundary resume context. Invalid or old state
## falls back to the Overworld, so Continue always has a valid destination.
func getResumeContext() -> Dictionary:
	var fallback := { "sceneKey": "overworld", "context": {} }
	if !(_resume is Dictionary):
		return fallback
	var key := str(_resume.get("sceneKey", "overworld"))
	if !RESUMABLE_SCENE_KEYS.has(key) or key == "overworld":
		return fallback
	var context := {}
	if key == "location":
		var locationValue = _resume.get("location", null)
		if !(locationValue is Dictionary):
			return fallback
		var locationId := str(locationValue.get("location", "")).strip_edges()
		var position = _vectorFrom(locationValue.get("playerPosition", null))
		if locationId.is_empty() or position == null:
			return fallback
		var runtimeLocation := { "location": locationId, "playerPosition": position }
		context["location"] = runtimeLocation
		context["playerPosition"] = position
	else:
		var locationId := str(_resume.get("location", "")).strip_edges()
		var position = _vectorFrom(_resume.get("playerPosition", null))
		if locationId.is_empty() or position == null:
			return fallback
		context["location"] = locationId
		context["playerPosition"] = position
		if key == "wfc_location":
			var sessionId := str(_resume.get("generatedSessionId", "")).strip_edges()
			var chunk = _vectorFrom(_resume.get("currentChunk", null))
			if sessionId.is_empty() or chunk == null:
				return fallback
			context["generatedSessionId"] = sessionId
			context["currentChunk"] = Vector2i(roundi(chunk.x), roundi(chunk.y))
	return { "sceneKey": key, "context": context }


func _resolvedPosition(value, fallback) -> Vector2:
	var vector = _vectorFrom(value)
	if vector != null:
		return vector
	var fallbackVector = _vectorFrom(fallback)
	return fallbackVector if fallbackVector != null else Vector2.ZERO


func _vectorFrom(value):
	if value is Vector2:
		return value
	if value is Vector2i:
		return Vector2(value)
	if value is Dictionary:
		var xValue = value.get("x", null)
		var yValue = value.get("y", null)
		if typeof(xValue) in [TYPE_INT, TYPE_FLOAT] and typeof(yValue) in [TYPE_INT, TYPE_FLOAT]:
			if is_finite(float(xValue)) and is_finite(float(yValue)):
				return Vector2(float(xValue), float(yValue))
	return null


func _positionData(position: Vector2) -> Dictionary:
	return { "x": position.x, "y": position.y }


## Chunk-cell data stays integral so a loaded snapshot cannot drift into a
## fractional chunk coordinate.
func _cellData(cell) -> Dictionary:
	var chunk: Vector2i = cell if cell is Vector2i else Vector2i.ZERO
	return { "x": chunk.x, "y": chunk.y }


## Validates a resume value before any live mutation. Returns the normalized
## plain-data form, or null for malformed/unsupported contexts.
func _validatedResume(value):
	if !(value is Dictionary):
		return null
	var key := str(value.get("sceneKey", ""))
	if !RESUMABLE_SCENE_KEYS.has(key):
		return null
	if key == "overworld":
		return DEFAULT_RESUME.duplicate(true)
	var currentQuestValue = value.get("currentQuest", "")
	if typeof(currentQuestValue) != TYPE_STRING:
		return null
	if key == "location":
		var locationValue = value.get("location", null)
		if !(locationValue is Dictionary):
			return null
		var locationId := str((locationValue as Dictionary).get("location", "")).strip_edges()
		var position = _vectorFrom((locationValue as Dictionary).get("playerPosition", null))
		if locationId.is_empty() or position == null:
			return null
		return {
			"sceneKey": "location",
			"location": {
				"location": locationId,
				"playerPosition": _positionData(position),
			},
			"currentQuest": str(currentQuestValue),
		}
	var locationId := str(value.get("location", "")).strip_edges()
	var position = _vectorFrom(value.get("playerPosition", null))
	if locationId.is_empty() or position == null:
		return null
	var resume := {
		"sceneKey": key,
		"location": locationId,
		"playerPosition": _positionData(position),
		"currentQuest": str(currentQuestValue),
	}
	if key == "wfc_location":
		var sessionIdValue = value.get("generatedSessionId", null)
		if typeof(sessionIdValue) != TYPE_STRING or str(sessionIdValue).strip_edges().is_empty():
			return null
		var chunk = _vectorFrom(value.get("currentChunk", null))
		if chunk == null:
			return null
		resume["generatedSessionId"] = str(sessionIdValue).strip_edges()
		resume["currentChunk"] = _cellData(Vector2i(roundi(chunk.x), roundi(chunk.y)))
	return resume


## Backward-compatible departure entry point. New production callers use
## startTrail() so failures are visible; this keeps the legacy int contract.
func departForTrail() -> int:
	var result := startTrail()
	if bool(result.get("success", false)):
		return int(result.get("departureId", trailDepartureId))
	return trailDepartureId


## Save-load sink for the departure counter. Does not emit trailDeparted; vendor
## state is imported separately and synchronizes against this value.
func restoreTrailDepartureId(value: int) -> void:
	trailDepartureId = maxi(0, int(value))


func resetTrailDepartures() -> void:
	trailDepartureId = 0


## Versioned snapshot for the later save service. Scene-local location type is
## transient; the Trail state, departure id, last Town and safe resume context
## persist.
func exportState() -> Dictionary:
	return {
		"formatVersion": STATE_FORMAT_VERSION,
		"onTrail": onTrail,
		"trailDepartureId": trailDepartureId,
		"lastTownId": lastTownId,
		"resume": _resume.duplicate(true),
	}


## Validates the whole payload before committing; malformed imports leave the
## current state untouched. Version 1 has no resume data and defaults to the
## Overworld; version 2 validates the typed resume context.
func importState(state) -> Dictionary:
	if !(state is Dictionary):
		return _failure("invalid_state")
	var versionValue = state.get("formatVersion", null)
	if typeof(versionValue) != TYPE_INT:
		return _failure("invalid_state")
	var version := int(versionValue)
	if version != 1 and version != STATE_FORMAT_VERSION:
		return _failure("invalid_state")
	var onTrailValue = state.get("onTrail", null)
	if typeof(onTrailValue) != TYPE_BOOL:
		return _failure("invalid_state")
	var departureValue = state.get("trailDepartureId", null)
	if typeof(departureValue) != TYPE_INT or int(departureValue) < 0:
		return _failure("invalid_state")
	var lastTownValue = state.get("lastTownId", null)
	if typeof(lastTownValue) != TYPE_STRING:
		return _failure("invalid_state")
	var resumeCandidate = DEFAULT_RESUME.duplicate(true)
	if version == STATE_FORMAT_VERSION:
		resumeCandidate = _validatedResume(state.get("resume", null))
		if resumeCandidate == null:
			return _failure("invalid_state")
	var nextLocation = currentLocation
	var nextQuest = currentQuest
	var resume: Dictionary = resumeCandidate
	var resumeScene := str(resume.get("sceneKey", "overworld"))
	if resumeScene == "location":
		var locationValue: Dictionary = resume.get("location", {})
		var position = _vectorFrom(locationValue.get("playerPosition", null))
		if position == null:
			return _failure("invalid_state")
		nextLocation = {
			"location": str(locationValue.get("location", "")),
			"playerPosition": position,
		}
		nextQuest = str(resume.get("currentQuest", ""))
	elif resumeScene == "pregenerated_location" or resumeScene == "wfc_location":
		nextLocation = str(resume.get("location", ""))
		nextQuest = str(resume.get("currentQuest", ""))
	else:
		# Continue is Overworld-bound for this snapshot; do not keep a stale
		# tutorial Location selector.
		nextQuest = ""

	var changed := onTrail != bool(onTrailValue)
	onTrail = bool(onTrailValue)
	trailDepartureId = int(departureValue)
	lastTownId = str(lastTownValue)
	_resume = resume
	currentLocation = nextLocation
	currentQuest = nextQuest
	if changed:
		trailStateChanged.emit(onTrail)
	return { "success": true, "reason": "" }


## New Game starts Off Trail with no departure cycle and no remembered Town.
## Minigame session score resets here too (Locations owns that transient state).
## A non-zero seedOverride makes subsequent generated-session rolls repeatable
## (used by debug runs); zero rolls fresh entropy for each session.
func resetForNewGame(seedOverride := 0) -> void:
	var changed := onTrail
	onTrail = false
	trailDepartureId = 0
	lastTownId = ""
	currentLocationIsTown = false
	generationSeedOverride = maxi(0, int(seedOverride))
	_generationSeedCounter = 0
	_resume = DEFAULT_RESUME.duplicate(true)
	minigamePoints = MINIGAME_POINTS_DEFAULT.duplicate(true)
	if changed:
		trailStateChanged.emit(false)


## Rolls a non-negative seed for one generated session/expedition. Normal runs
## use fresh time/entropy per call so different players and departures vary; an
## explicit seed override (debug/new-game seed) keeps per-run sequence stable.
func rollGenerationSeed(scopeKey: String) -> int:
	_generationSeedCounter += 1
	var seedSource := RandomNumberGenerator.new()
	if generationSeedOverride != 0:
		seedSource.seed = hash([scopeKey, generationSeedOverride, _generationSeedCounter])
	else:
		seedSource.seed = hash([
			scopeKey,
			Time.get_unix_time_from_system(),
			Time.get_ticks_usec(),
			_generationSeedCounter,
			randi(),
		])
	return seedSource.randi_range(1, 2147483647)


func _normalizedLocationId(locationId: String) -> String:
	return locationId.strip_edges()


func _failure(reason: String) -> Dictionary:
	return { "success": false, "reason": reason }


# Points earned from minigames, keyed by minigame name
const MINIGAME_POINTS_DEFAULT = {
	"Dodging": 0,
	"Gathering": 0,
	"Hunting": 0,
	"Mining": 0,
	"Panning": 0,
	"Robbing": 0,
}

var minigamePoints = MINIGAME_POINTS_DEFAULT.duplicate(true)
