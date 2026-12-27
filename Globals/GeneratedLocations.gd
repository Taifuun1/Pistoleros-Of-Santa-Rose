extends Node

## Static generated-Location session owner
## (Docs/System Design/Iterative/Generated Location Polish.md §5.2).
##
## Owns sessions for ordinary static generated Locations only. Bank Robbery
## expedition sessions belong exclusively to TrailExpedition; this service
## refuses to create, keep or save a session for a Location that an active
## expedition descriptor owns.

const SessionScript = preload("res://Location/Location Generation/GeneratedLocationSession.gd")
const STATE_FORMAT_VERSION := 1

## Test seam: a TrailExpedition-shaped provider; production resolves the autoload.
var expeditionProvider: Node = null

var _sessions := {}
var _seedOverride := 0
var _sessionCounter := 0


func _expedition() -> Node:
	if expeditionProvider != null and is_instance_valid(expeditionProvider):
		return expeditionProvider
	return get_node_or_null("/root/TrailExpedition")


## True when an active expedition owns this runtime Location id, so the static
## owner must not hold a second session for it.
func isOwnedByExpedition(locationId: String) -> bool:
	var id := locationId.strip_edges()
	if id.is_empty():
		return false
	var expedition := _expedition()
	if expedition == null or !expedition.has_method("hasLocation"):
		return false
	return bool(expedition.hasLocation(id))


func hasStaticSession(locationId: String) -> bool:
	return _sessions.has(locationId.strip_edges())


func getStaticSession(locationId: String):
	return _sessions.get(locationId.strip_edges(), null)


## Returns the existing static session, or creates one with a fresh persisted
## seed. Null when the id is invalid or an expedition owns it.
func ensureStaticSession(
	locationId: String,
	definitionId: String,
	inputSetId: String,
	chunkSize: Vector2i,
	entryChunk: Vector2i
):
	var id := locationId.strip_edges()
	if id.is_empty() or isOwnedByExpedition(id):
		return null
	if _sessions.has(id):
		return _sessions[id]
	var session = SessionScript.create(id, definitionId, inputSetId, chunkSize)
	_sessionCounter += 1
	var seedSource := RandomNumberGenerator.new()
	if _seedOverride != 0:
		seedSource.seed = hash([id, _seedOverride, _sessionCounter])
	else:
		seedSource.seed = hash([
			id,
			Time.get_unix_time_from_system(),
			Time.get_ticks_usec(),
			_sessionCounter,
		])
	session.sessionSeed = seedSource.randi()
	session.entryChunk = entryChunk
	session.currentChunk = entryChunk
	_sessions[id] = session
	return session


## Adopts a session that was rebuilt from a save (used by tests and the map's
## Continue path when the session is restored before the scene loads).
func adoptStaticSession(session) -> Dictionary:
	if session == null or !(session is RefCounted):
		return _failure("invalid_session")
	var id := str(session.locationId).strip_edges()
	if id.is_empty() or isOwnedByExpedition(id):
		return _failure("owned_elsewhere")
	_sessions[id] = session
	return { "success": true, "reason": "" }


func setLayout(locationId: String, layout: Array) -> void:
	var session = getStaticSession(locationId)
	if session != null:
		session.setLayout(layout)


func setCurrentChunk(locationId: String, chunk: Vector2i) -> void:
	var session = getStaticSession(locationId)
	if session != null:
		session.currentChunk = chunk


func getCurrentChunk(locationId: String) -> Vector2i:
	var session = getStaticSession(locationId)
	return session.currentChunk if session != null else Vector2i.ZERO


func discover(locationId: String, chunk: Vector2i) -> bool:
	var session = getStaticSession(locationId)
	if session == null:
		return false
	return session.discover(chunk)


func markHarvested(locationId: String, sourceId: String) -> bool:
	var session = getStaticSession(locationId)
	if session == null:
		return false
	return session.markHarvested(sourceId)


func isHarvested(locationId: String, sourceId: String) -> bool:
	var session = getStaticSession(locationId)
	if session == null:
		return false
	return session.isHarvested(sourceId)


## Versioned snapshot of every static session. Expedition-owned ids are skipped
## even if a stale entry somehow survived, so a session can never be saved twice.
func exportState() -> Dictionary:
	var sessions := {}
	var ids: Array = _sessions.keys()
	ids.sort()
	for idValue in ids:
		var id := str(idValue)
		if isOwnedByExpedition(id):
			continue
		sessions[id] = _sessions[id].exportState()
	return { "formatVersion": STATE_FORMAT_VERSION, "sessions": sessions }


## Pure audit of a generated-locations payload, including the static-ownership
## invariant: every session is keyed by its own runtime id and uses the stable
## static instance id.
static func validateState(state) -> Dictionary:
	var parsed := parseState(state)
	return { "success": bool(parsed.get("success", false)), "reason": str(parsed.get("reason", "")) }


## Validates the whole payload before any session is replaced.
static func parseState(state) -> Dictionary:
	if !(state is Dictionary):
		return { "success": false, "reason": "invalid_state" }
	var payload: Dictionary = state
	if int(payload.get("formatVersion", -1)) != STATE_FORMAT_VERSION:
		return { "success": false, "reason": "invalid_state" }
	for keyValue in payload:
		if str(keyValue) != "formatVersion" and str(keyValue) != "sessions":
			return { "success": false, "reason": "invalid_state" }
	var sessionsValue = payload.get("sessions", null)
	if !(sessionsValue is Dictionary):
		return { "success": false, "reason": "invalid_state" }
	var sessions := {}
	for idValue in sessionsValue:
		var locationId := str(idValue).strip_edges()
		if locationId.is_empty():
			return { "success": false, "reason": "invalid_state" }
		var snapshot = (sessionsValue as Dictionary)[idValue]
		var sessionCheck := SessionScript.parseSnapshot(snapshot)
		if !bool(sessionCheck.get("success", false)):
			return { "success": false, "reason": "invalid_state" }
		var parsedSession: Dictionary = sessionCheck.snapshot
		if parsedSession.locationId != locationId:
			return { "success": false, "reason": "invalid_state" }
		if parsedSession.instanceId != SessionScript.staticInstanceId(locationId):
			return { "success": false, "reason": "invalid_state" }
		sessions[locationId] = snapshot
	return { "success": true, "reason": "", "sessions": sessions }


## All-or-nothing restore: every session is validated above, so a malformed
## payload leaves the current sessions untouched.
func importState(state) -> Dictionary:
	var parsed := parseState(state)
	if !bool(parsed.get("success", false)):
		return { "success": false, "reason": str(parsed.get("reason", "invalid_state")) }
	var restored := {}
	for locationId in parsed.sessions:
		var rawSnapshot: Dictionary = parsed.sessions[locationId]
		var typed: Dictionary = SessionScript.parseSnapshot(rawSnapshot).snapshot
		var session = SessionScript.create(
			locationId,
			typed.definitionId,
			typed.inputSetId,
			typed.chunkSize)
		var adopted: Dictionary = session.importState(rawSnapshot)
		if !bool(adopted.get("success", false)):
			return { "success": false, "reason": "invalid_state" }
		restored[locationId] = session
	_sessions = restored
	return { "success": true, "reason": "" }


func resetForNewGame(seedOverride := 0) -> void:
	_sessions = {}
	_seedOverride = maxi(0, int(seedOverride))
	_sessionCounter = 0


## Test/diagnostic helpers: drops one session or every session.
func releaseStaticSession(locationId: String) -> void:
	_sessions.erase(locationId.strip_edges())


func releaseAllStaticSessions() -> void:
	_sessions = {}


func _failure(reason: String) -> Dictionary:
	return { "success": false, "reason": reason }


## Resume metadata for Locations.captureResumeCheckpoint: the saved session id
## and the chunk the player is standing in. Empty when no static session exists.
func getResumeMetadata(locationId: String) -> Dictionary:
	var session = getStaticSession(locationId)
	if session == null:
		return {}
	return {
		"sessionId": session.instanceId,
		"currentChunk": session.currentChunk,
		"definitionId": session.definitionId,
		"inputSetId": session.inputSetId,
	}
