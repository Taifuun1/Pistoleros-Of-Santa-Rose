class_name GeneratedLocationSession
extends RefCounted

## Deterministic generated-Location session
## (Docs/System Design/Iterative/Generated Location Polish.md §5).
##
## Pure data: it owns the session seed, the logical layout, discovery and
## depletion state, and the runtime chunk cache. It never renders nodes, writes
## saves or grants rewards. Vegetation and interactables are regenerated from
## stable purpose seeds derived from the session and chunk, while
## GENERATION_VERSION invalidates stale records whenever generation rules change.
## Runtime chunk records are never serialized.

const FORMAT_VERSION := 3
const LEGACY_FORMAT_VERSION := 1
const PREVIOUS_FORMAT_VERSION := 2
## Bumped whenever the deterministic generation contract changes; it invalidates
## cached chunk records without touching the saved session shape.
const GENERATION_VERSION := 3
## Stable across generation-output versions so structural and retry behavior does
## not churn when rendering/content rules change.
const SEED_CONTRACT_VERSION := 1
const SNAPSHOT_KEYS := [
	"formatVersion", "locationId", "definitionId", "inputSetId", "instanceId",
	"sessionSeed", "chunkSize", "entryChunk", "currentChunk", "layoutChunks",
	"discoveredChunks", "harvestedInteractableIds", "chunkEventStates",
]
const ARRIVAL_ACTIONS := ["none", "event", "shootout"]
const CHUNK_EVENT_STATE_KEYS := ["arrival_action", "event_id", "allows_shootout", "resolved"]
const LEGACY_CHUNK_EVENT_STATE_KEYS := ["event_id", "allows_shootout", "resolved"]
## Kept local so this pure-data class compiles without autoloads (script tests).
const CARDINAL_DIRECTIONS := {
	"left": Vector2i(-1, 0),
	"right": Vector2i(1, 0),
	"top": Vector2i(0, -1),
	"bottom": Vector2i(0, 1),
}

## Emitted only when a newly displayed chunk is inserted into persisted discovery.
signal chunkDiscovered(chunk: Vector2i)

var formatVersion := FORMAT_VERSION
## Static or expedition-runtime Location id.
var locationId := ""
## Authored generation definition, not the runtime Location id.
var definitionId := ""
## Shared WFC model/input set.
var inputSetId := ""
## Stable session identity: `static:<location>` for static sessions.
var instanceId := ""
var sessionSeed := 0
var chunkSize := Vector2i.ZERO
var entryChunk := Vector2i.ZERO
var layoutChunks: Array = []
var currentChunk := Vector2i.ZERO
## Vector2i -> true, persisted.
var discoveredChunks := {}
## Stable interactable source id -> true, persisted.
var harvestedInteractableIds := {}
## Vector2i -> { arrival_action, event_id, allows_shootout, resolved }, persisted.
var chunkEventStates: Dictionary = {}
## Vector2i -> chunk state record, runtime cache only.
var chunks := {}


## Stable static session id derived from the canonical Location id.
static func staticInstanceId(location: String) -> String:
	return "static:" + location.strip_edges().to_lower().replace(" ", "_")


## Creates an unseeded session shell; the caller assigns the persisted seed.
static func create(location: String, definition: String, inputSet: String, size: Vector2i) -> GeneratedLocationSession:
	var session := GeneratedLocationSession.new()
	session.locationId = location.strip_edges()
	session.definitionId = definition.strip_edges()
	session.inputSetId = inputSet.strip_edges()
	session.instanceId = staticInstanceId(location)
	session.chunkSize = size
	return session


## Deterministic seed for one generation purpose of one chunk.
func seedFor(purpose: String, chunkPosition: Vector2i) -> int:
	var parts := [sessionSeed, SEED_CONTRACT_VERSION, locationId, instanceId, purpose, chunkPosition.x, chunkPosition.y]
	return hash(parts)


## Local RNG for one deterministic generation purpose of one chunk. Dictionary
## iteration order must never influence the result: sort candidate tiles before
## drawing from this generator.
func rngFor(purpose: String, chunkPosition: Vector2i) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seedFor(purpose, chunkPosition)
	return rng
func setLayout(layout: Array) -> void:
	var sorted := []
	for chunkValue in layout:
		var chunk = parseCell(chunkValue)
		if chunk != null and !sorted.has(chunk):
			sorted.append(chunk)
	sorted.sort_custom(_cellOrder)
	layoutChunks = sorted
	if !layoutChunks.has(currentChunk):
		if layoutChunks.has(entryChunk):
			currentChunk = entryChunk
		elif !layoutChunks.is_empty():
			currentChunk = layoutChunks[0]
		else:
			currentChunk = Vector2i.ZERO
	if !layoutChunks.has(entryChunk) and !layoutChunks.is_empty():
		entryChunk = layoutChunks[0]


func hasChunk(chunk: Vector2i) -> bool:
	return layoutChunks.has(chunk)


## Logical neighbors that exist in the layout, keyed by border name; null when
## the layout has no chunk on that side.
func openNeighbors(chunk: Vector2i) -> Dictionary:
	var neighbors := {}
	for border in ["left", "right", "top", "bottom"]:
		var candidate: Vector2i = chunk + CARDINAL_DIRECTIONS[border]
		neighbors[border] = candidate if layoutChunks.has(candidate) else null
	return neighbors


func setChunkRecord(chunk: Vector2i, record: Dictionary) -> void:
	record["generationVersion"] = GENERATION_VERSION
	chunks[chunk] = record


## Rejects and evicts a runtime record generated under a different contract.
func getChunkRecord(chunk: Vector2i) -> Dictionary:
	var record: Dictionary = chunks.get(chunk, {})
	if record.is_empty():
		return {}
	if int(record.get("generationVersion", -1)) != GENERATION_VERSION:
		chunks.erase(chunk)
		return {}
	return record


func hasChunkRecord(chunk: Vector2i) -> bool:
	return !getChunkRecord(chunk).is_empty()


## Read-only runtime lookup for one stable interactable source. Returns a copy
## with its owning chunk, or {} when no generated chunk has recorded the source.
func findInteractable(sourceId: String) -> Dictionary:
	var id := sourceId.strip_edges()
	if id.is_empty():
		return {}
	for chunkValue in chunks:
		var chunk: Vector2i = chunkValue
		var placements: Dictionary = (chunks[chunk] as Dictionary).get("interactables", {})
		if !placements.has(id):
			continue
		var entry: Dictionary = (placements[id] as Dictionary).duplicate(true)
		entry["chunk"] = chunk
		return entry
	return {}


## Records discovery. Generation alone never reveals a chunk; only a successful
## display calls this.
func discover(chunk: Vector2i) -> bool:
	if !layoutChunks.has(chunk) or discoveredChunks.has(chunk):
		return false
	discoveredChunks[chunk] = true
	chunkDiscovered.emit(chunk)
	return true


func isDiscovered(chunk: Vector2i) -> bool:
	return discoveredChunks.has(chunk)


## Marks one stable interactable source harvested. Returns true only for the
## first call, so a repeated reward can never pay twice.
func markHarvested(sourceId: String) -> bool:
	var id := sourceId.strip_edges()
	if id.is_empty() or harvestedInteractableIds.has(id):
		return false
	harvestedInteractableIds[id] = true
	return true


func isHarvested(sourceId: String) -> bool:
	return harvestedInteractableIds.has(sourceId.strip_edges())


func getChunkEventState(chunk: Vector2i) -> Dictionary:
	if !chunkEventStates.has(chunk):
		return {}
	return (chunkEventStates[chunk] as Dictionary).duplicate()


func hasChunkEventState(chunk: Vector2i) -> bool:
	return chunkEventStates.has(chunk)


## Appends the one-time arrival plan for a chunk. Refuses to overwrite a record
## and validates the record before mutating.
func setChunkEventState(chunk: Vector2i, state: Dictionary) -> Dictionary:
	if !layoutChunks.has(chunk):
		return { "success": false, "reason": "invalid_chunk" }
	if chunkEventStates.has(chunk):
		return { "success": false, "reason": "already_planned" }
	var normalized := _validatedArrivalRecord(state, false)
	if normalized.is_empty():
		return { "success": false, "reason": "invalid_state" }
	chunkEventStates[chunk] = normalized
	return { "success": true, "reason": "" }


## One-time pending -> resolved transition. Verifies action, chunk, session and
## expected event identity so callbacks can never resolve a different plan.
func markChunkArrivalResolved(chunk: Vector2i, action: String, expectedEventId := "") -> bool:
	if !chunkEventStates.has(chunk):
		return false
	var resolvedAction := action.strip_edges()
	if !ARRIVAL_ACTIONS.has(resolvedAction) or resolvedAction == "none":
		return false
	var state: Dictionary = chunkEventStates[chunk]
	if bool(state.get("resolved", false)):
		return false
	if str(state.get("arrival_action", "")) != resolvedAction:
		return false
	var expectedId := expectedEventId.strip_edges()
	if resolvedAction == "event":
		if expectedId.is_empty() or str(state.get("event_id", "")) != expectedId:
			return false
	elif resolvedAction == "shootout":
		if !expectedId.is_empty() or !str(state.get("event_id", "")).is_empty() or !bool(state.get("allows_shootout", false)):
			return false
	state["resolved"] = true
	chunkEventStates[chunk] = state
	return true


func markChunkEventResolved(chunk: Vector2i, eventId: String) -> bool:
	return markChunkArrivalResolved(chunk, "event", eventId)


static func _validatedArrivalRecord(record: Dictionary, legacy: bool) -> Dictionary:
	var expectedKeys: Array = LEGACY_CHUNK_EVENT_STATE_KEYS if legacy else CHUNK_EVENT_STATE_KEYS
	for keyValue in record:
		if !expectedKeys.has(str(keyValue)):
			return {}
	for requiredKey in expectedKeys:
		if !record.has(requiredKey):
			return {}
	if typeof(record.get("event_id", null)) != TYPE_STRING:
		return {}
	if typeof(record.get("allows_shootout", null)) != TYPE_BOOL or typeof(record.get("resolved", null)) != TYPE_BOOL:
		return {}
	var eventId := str(record.get("event_id", "")).strip_edges()
	var allowsShootout := bool(record.get("allows_shootout", false))
	var resolved := bool(record.get("resolved", false))
	if legacy:
		if eventId.is_empty():
			if !resolved or allowsShootout:
				return {}
			return {
				"arrival_action": "none",
				"event_id": "",
				"allows_shootout": false,
				"resolved": true,
			}
		return {
			"arrival_action": "event",
			"event_id": eventId,
			"allows_shootout": allowsShootout,
			"resolved": resolved,
		}
	if typeof(record.get("arrival_action", null)) != TYPE_STRING:
		return {}
	var action := str(record.get("arrival_action", "")).strip_edges()
	if !ARRIVAL_ACTIONS.has(action):
		return {}
	if action == "none":
		if !eventId.is_empty() or allowsShootout or !resolved:
			return {}
	elif action == "event":
		if eventId.is_empty():
			return {}
	elif action == "shootout":
		if !eventId.is_empty() or !allowsShootout:
			return {}
	return {
		"arrival_action": action,
		"event_id": eventId,
		"allows_shootout": allowsShootout,
		"resolved": resolved,
	}


func exportState() -> Dictionary:
	var layout := []
	for chunk in layoutChunks:
		layout.append(cellKey(chunk))
	var discovered := []
	for chunk in discoveredChunks:
		discovered.append(cellKey(chunk))
	discovered.sort()
	var harvested := []
	for sourceId in harvestedInteractableIds:
		harvested.append(str(sourceId))
	harvested.sort()
	var eventStates := {}
	var eventChunkKeys := []
	for chunk in chunkEventStates:
		eventChunkKeys.append(cellKey(chunk))
	eventChunkKeys.sort()
	for keyValue in eventChunkKeys:
		var eventChunk = parseCell(str(keyValue))
		if eventChunk == null:
			continue
		var state: Dictionary = chunkEventStates[eventChunk]
		eventStates[str(keyValue)] = {
			"arrival_action": str(state.get("arrival_action", "")),
			"event_id": str(state.get("event_id", "")),
			"allows_shootout": bool(state.get("allows_shootout", false)),
			"resolved": bool(state.get("resolved", false)),
		}
	return {
		"formatVersion": FORMAT_VERSION,
		"locationId": locationId,
		"definitionId": definitionId,
		"inputSetId": inputSetId,
		"instanceId": instanceId,
		"sessionSeed": sessionSeed,
		"chunkSize": chunkSizeKey(chunkSize),
		"entryChunk": cellKey(entryChunk),
		"currentChunk": cellKey(currentChunk),
		"layoutChunks": layout,
		"discoveredChunks": discovered,
		"harvestedInteractableIds": harvested,
		"chunkEventStates": eventStates,
	}


## All-or-nothing import: the snapshot is fully validated and parsed before any
## live field changes.
func importState(state) -> Dictionary:
	var parsed := parseSnapshot(state)
	if !bool(parsed.get("success", false)):
		return { "success": false, "reason": str(parsed.get("reason", "invalid_state")) }
	var snapshot: Dictionary = parsed.snapshot
	formatVersion = FORMAT_VERSION
	locationId = snapshot.locationId
	definitionId = snapshot.definitionId
	inputSetId = snapshot.inputSetId
	instanceId = snapshot.instanceId
	sessionSeed = snapshot.sessionSeed
	chunkSize = snapshot.chunkSize
	entryChunk = snapshot.entryChunk
	layoutChunks = snapshot.layoutChunks
	currentChunk = snapshot.currentChunk
	discoveredChunks = {}
	for chunk in snapshot.discoveredChunks:
		discoveredChunks[chunk] = true
	harvestedInteractableIds = {}
	for sourceId in snapshot.harvestedInteractableIds:
		harvestedInteractableIds[sourceId] = true
	chunkEventStates = {}
	for chunk in snapshot.chunkEventStates:
		chunkEventStates[chunk] = (snapshot.chunkEventStates[chunk] as Dictionary).duplicate()
	chunks = {}
	return { "success": true, "reason": "" }


static func validateState(state) -> Dictionary:
	var parsed := parseSnapshot(state)
	return { "success": bool(parsed.get("success", false)), "reason": str(parsed.get("reason", "")) }


## Validates and normalizes one snapshot. Returns
## { success, reason, snapshot } with typed Vector2i values.
static func parseSnapshot(state) -> Dictionary:
	if !(state is Dictionary):
		return { "success": false, "reason": "invalid_state" }
	var snapshot: Dictionary = state
	for keyValue in snapshot:
		if !SNAPSHOT_KEYS.has(str(keyValue)):
			return { "success": false, "reason": "invalid_state" }
	var version = _intValue(snapshot.get("formatVersion", null))
	if version == null or ![LEGACY_FORMAT_VERSION, PREVIOUS_FORMAT_VERSION, FORMAT_VERSION].has(int(version)):
		return { "success": false, "reason": "invalid_state" }
	var isLegacy := int(version) == LEGACY_FORMAT_VERSION
	var isPrevious := int(version) == PREVIOUS_FORMAT_VERSION
	var parsedLocation := str(snapshot.get("locationId", "")).strip_edges()
	var parsedDefinition := str(snapshot.get("definitionId", "")).strip_edges()
	var parsedInputSet := str(snapshot.get("inputSetId", "")).strip_edges()
	var parsedInstance := str(snapshot.get("instanceId", "")).strip_edges()
	if parsedLocation.is_empty() or parsedDefinition.is_empty() or parsedInputSet.is_empty() or parsedInstance.is_empty():
		return { "success": false, "reason": "invalid_state" }
	if typeof(snapshot.get("sessionSeed", null)) != TYPE_INT and _intValue(snapshot.get("sessionSeed", null)) == null:
		return { "success": false, "reason": "invalid_state" }
	var parsedSeed = _intValue(snapshot.get("sessionSeed", null))
	if parsedSeed == null:
		return { "success": false, "reason": "invalid_state" }
	var parsedChunkSize = parseChunkSize(snapshot.get("chunkSize", null))
	var parsedEntry = parseCell(snapshot.get("entryChunk", null))
	var parsedCurrent = parseCell(snapshot.get("currentChunk", null))
	if parsedChunkSize == null or parsedEntry == null or parsedCurrent == null:
		return { "success": false, "reason": "invalid_state" }
	var layoutValue = snapshot.get("layoutChunks", null)
	if !(layoutValue is Array) or (layoutValue as Array).is_empty():
		return { "success": false, "reason": "invalid_state" }
	var layout := []
	for chunkValue in layoutValue:
		var chunk = parseCell(chunkValue)
		if chunk == null or layout.has(chunk):
			return { "success": false, "reason": "invalid_state" }
		layout.append(chunk)
	if !layout.has(parsedEntry) or !layout.has(parsedCurrent):
		return { "success": false, "reason": "invalid_state" }
	var discoveredValue = snapshot.get("discoveredChunks", null)
	if !(discoveredValue is Array):
		return { "success": false, "reason": "invalid_state" }
	var discovered := []
	for chunkValue in discoveredValue:
		var chunk = parseCell(chunkValue)
		if chunk == null or !layout.has(chunk) or discovered.has(chunk):
			return { "success": false, "reason": "invalid_state" }
		discovered.append(chunk)
	var harvestedValue = snapshot.get("harvestedInteractableIds", null)
	if !(harvestedValue is Array):
		return { "success": false, "reason": "invalid_state" }
	var harvested := []
	for sourceValue in harvestedValue:
		if typeof(sourceValue) != TYPE_STRING:
			return { "success": false, "reason": "invalid_state" }
		var sourceId := str(sourceValue).strip_edges()
		if sourceId.is_empty() or harvested.has(sourceId):
			return { "success": false, "reason": "invalid_state" }
		harvested.append(sourceId)
	var eventStates := {}
	if isLegacy:
		if snapshot.has("chunkEventStates"):
			return { "success": false, "reason": "invalid_state" }
	else:
		var eventStatesValue = snapshot.get("chunkEventStates", null)
		if !(eventStatesValue is Dictionary):
			return { "success": false, "reason": "invalid_state" }
		for chunkKeyValue in eventStatesValue:
			if typeof(chunkKeyValue) != TYPE_STRING:
				return { "success": false, "reason": "invalid_state" }
			var eventChunk = parseCell(chunkKeyValue)
			if eventChunk == null or !layout.has(eventChunk) or eventStates.has(eventChunk):
				return { "success": false, "reason": "invalid_state" }
			var recordValue = (eventStatesValue as Dictionary)[chunkKeyValue]
			if !(recordValue is Dictionary):
				return { "success": false, "reason": "invalid_state" }
			var record: Dictionary = recordValue
			var normalized := _validatedArrivalRecord(record, isPrevious)
			if normalized.is_empty():
				return { "success": false, "reason": "invalid_state" }
			eventStates[eventChunk] = normalized
	return {
		"success": true,
		"reason": "",
		"snapshot": {
			"locationId": parsedLocation,
			"definitionId": parsedDefinition,
			"inputSetId": parsedInputSet,
			"instanceId": parsedInstance,
			"sessionSeed": int(parsedSeed),
			"chunkSize": parsedChunkSize,
			"entryChunk": parsedEntry,
			"currentChunk": parsedCurrent,
			"layoutChunks": layout,
			"discoveredChunks": discovered,
			"harvestedInteractableIds": harvested,
			"chunkEventStates": eventStates,
		},
	}


static func cellKey(chunk: Vector2i) -> String:
	return "%d,%d" % [chunk.x, chunk.y]


## @return int, or null for a non-integral value. JSON numbers arrive as floats,
## so integral floats are the same value as an int.
static func _intValue(value):
	if typeof(value) == TYPE_INT:
		return int(value)
	if typeof(value) == TYPE_FLOAT and is_finite(float(value)) and absf(float(value)) < 1e15:
		if float(value) == roundf(float(value)):
			return int(roundf(float(value)))
	return null


static func chunkSizeKey(size: Vector2i) -> String:
	return "%dx%d" % [size.x, size.y]


## @return Vector2i, or null when the value is not a cell key. Accepts an
## "x,y" string, a Vector2i, or a plain {x, y} dictionary (the resume payload).
static func parseCell(value):
	if value is Vector2i:
		return value
	if value is Dictionary:
		var xValue = _intValue(value.get("x", null))
		var yValue = _intValue(value.get("y", null))
		if xValue == null or yValue == null:
			return null
		return Vector2i(int(xValue), int(yValue))
	if !(value is String):
		return null
	var parts := str(value).split(",", false)
	if parts.size() != 2:
		return null
	var xText := parts[0].strip_edges()
	var yText := parts[1].strip_edges()
	if !xText.is_valid_int() or !yText.is_valid_int():
		return null
	return Vector2i(int(xText), int(yText))


## @return Vector2i, or null when the value is not a positive "WxH" size key.
static func parseChunkSize(value):
	if value is Vector2i:
		return value if value.x > 0 and value.y > 0 else null
	if !(value is String):
		return null
	var parts := str(value).split("x", false)
	if parts.size() != 2:
		return null
	var xText := parts[0].strip_edges()
	var yText := parts[1].strip_edges()
	if !xText.is_valid_int() or !yText.is_valid_int():
		return null
	var size := Vector2i(int(xText), int(yText))
	return size if size.x > 0 and size.y > 0 else null


static func _cellOrder(a: Vector2i, b: Vector2i) -> bool:
	if a.y != b.y:
		return a.y < b.y
	return a.x < b.x

