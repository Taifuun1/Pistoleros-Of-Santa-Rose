extends LocationMapBase

## WFC-generated Location entry point
## (Docs/System Design/Iterative/Generated Location Polish.md §5, §6.3).
##
## Resolves the authored definition and the owning session after the deferred
## context is applied, then generates the current chunk first and its logical
## neighbors afterwards. Every random draw comes from the session seed.

const CONCURRENT_CHUNK_GENERATORS := 1
const DEFINITION_PATH := "res://Data/Location Generation/%s.gd"
const NEIGHBOR_BORDERS := ["left", "right", "top", "bottom"]

var _generationQueue: Array[Vector2i] = []
var _queuedChunks: Dictionary = {}
var _inFlightChunks: Dictionary = {}
var generationStartCount := 0


func _beginGeneration() -> void:
	var locationId := _requestedLocationId()
	if locationId.is_empty():
		push_error("LocationMap: no Location id to generate.")
		return
	var generated = get_node_or_null("/root/GeneratedLocations")
	var expedition = get_node_or_null("/root/TrailExpedition")
	# Session ownership: static Locations through GeneratedLocations, expedition
	# Locations exclusively through TrailExpedition. A session is never created
	# in both owners.
	session = generated.getStaticSession(locationId) if generated != null else null
	if session == null and expedition != null and expedition.has_method("getSession"):
		session = expedition.getSession(locationId)
	var definitionIdHint := str(_pendingContext.get("definitionId", ""))
	if session != null and !str(session.definitionId).is_empty():
		definitionIdHint = str(session.definitionId)
	if definitionIdHint.is_empty():
		definitionIdHint = locationId.replace(" ", "")
	var definition = _loadDefinition(definitionIdHint)
	if definition == null:
		push_error("LocationMap: no generation definition for '%s'." % definitionIdHint)
		return
	generationVariables = definition.generationVariables
	definitionId = str(generationVariables.get("definitionId", definitionIdHint))
	inputSetId = str(generationVariables.get("inputSetId", locationId))
	var authoredChunkSize = generationVariables.get("chunkSize", null)
	if !(authoredChunkSize is Vector2i) or authoredChunkSize.x <= 0 or authoredChunkSize.y <= 0:
		definition.free()
		push_error("LocationMap: '%s' must author a positive Vector2i chunkSize." % definitionId)
		return
	chunkSize = authoredChunkSize
	entryChunk = generationVariables.get("entryChunk", Vector2i.ZERO)
	entryBorder = str(generationVariables.get("entryBorder", "top"))
	definition.free()

	if session == null:
		if generated == null:
			push_error("LocationMap: the GeneratedLocations owner is unavailable.")
			return
		session = generated.ensureStaticSession(locationId, definitionId, inputSetId, chunkSize, entryChunk)
	if session == null:
		push_error("LocationMap: '%s' has no owned session." % locationId)
		return
	if session.chunkSize.x <= 0 or session.chunkSize.y <= 0:
		push_error("LocationMap: '%s' has an invalid session chunk size." % locationId)
		return
	# Existing sessions keep the dimensions they were generated with, so old
	# 24x48 saves remain valid after a definition moves to a larger size.
	chunkSize = session.chunkSize
	entryChunk = session.entryChunk
	# A fresh expedition/static session with an authored small layout skips the
	# generated layout expansion and seeds the same topology every time.
	var authoredLayout = generationVariables.get("layout", [])
	if session.layoutChunks.is_empty() and authoredLayout is Array and !authoredLayout.is_empty():
		session.setLayout(authoredLayout)
		if generated != null and generated.has_method("setLayout"):
			generated.setLayout(locationId, authoredLayout)

	currentChunk = _resumeChunk()
	var revealController = get_node_or_null("Entities/PlayerRevealController")
	if revealController != null and revealController.has_method("init"):
		revealController.init(getPlayer())
	var overview = get_node_or_null("LocationOverviewMap")
	if overview != null:
		setOverviewMap(overview)
		bindOverview()

	set_process(true)
	# The shared WFC model must exist even when the session already carries a
	# saved layout, because chunk generation reads it.
	$ChunkGenerators/WFCInputCreation.initWFCGeneration([inputSetId])


func _requestedLocationId() -> String:
	if typeof(Locations.currentLocation) == TYPE_STRING:
		return str(Locations.currentLocation).strip_edges()
	return ""


func _loadDefinition(definitionId: String):
	var definitionPath := DEFINITION_PATH % definitionId
	if !ResourceLoader.exists(definitionPath):
		return null
	return load(definitionPath).new()


## Resume uses the recorded chunk when the session still has it; otherwise the
## session's own current chunk (or the entry chunk).
func _resumeChunk() -> Vector2i:
	var requested = _cellFrom(_pendingContext.get("currentChunk", null))
	if requested != null and session.layoutChunks.has(requested):
		return requested
	if session.layoutChunks.has(session.currentChunk):
		return session.currentChunk
	return session.entryChunk


func _cellFrom(value):
	if value is Vector2i:
		return value
	if value is Vector2 and is_equal_approx(value.x, roundf(value.x)) and is_equal_approx(value.y, roundf(value.y)):
		return Vector2i(roundi(value.x), roundi(value.y))
	if value is Dictionary:
		var x = value.get("x", null)
		var y = value.get("y", null)
		if typeof(x) in [TYPE_INT, TYPE_FLOAT] and typeof(y) in [TYPE_INT, TYPE_FLOAT]:
			return Vector2i(roundi(float(x)), roundi(float(y)))
	return null


## The deferred WFC input/model build reports back here.
func initWFCGenerationFinished() -> void:
	if session == null:
		return
	if session.layoutChunks.is_empty():
		var layout: Array = $ChunkGenerators/LocationMapLayoutGeneration.generateMapLayout(definitionId, session.rngFor("layout", Vector2i.ZERO))
		session.setLayout(layout)
		var generated = get_node_or_null("/root/GeneratedLocations")
		if generated != null and generated.has_method("setLayout"):
			generated.setLayout(session.locationId, layout)
	_applyLayout(session.layoutChunks)


func _applyLayout(layout: Array) -> void:
	currentChunk = _resumeChunk()
	_generationQueue.clear()
	_queuedChunks.clear()
	requestChunk(currentChunk, true)


## Requests one logical chunk. Session-cached records are adopted directly;
## queued and in-flight chunks are deduplicated, and a prioritized request moves
## to the front without cancelling an active build.
func requestChunk(chunk: Vector2i, prioritize: bool = false) -> bool:
	if session == null or !session.hasChunk(chunk):
		return false
	if _adoptCachedChunk(chunk):
		return true
	if _inFlightChunks.values().has(chunk):
		return true
	if _queuedChunks.has(chunk):
		if prioritize:
			_generationQueue.erase(chunk)
			_generationQueue.push_front(chunk)
		return true
	if prioritize:
		_generationQueue.push_front(chunk)
	else:
		_generationQueue.append(chunk)
	_queuedChunks[chunk] = true
	generateNewChunk()
	return true


## Queues only the existing immediate logical neighbors of a displayed chunk.
func requestChunkNeighborhood(center: Vector2i, prioritizeCenter: bool = false) -> void:
	if session == null:
		return
	if prioritizeCenter:
		requestChunk(center, true)
	var neighbors: Dictionary = session.openNeighbors(center)
	for border in NEIGHBOR_BORDERS:
		var neighbor = neighbors.get(border, null)
		if neighbor is Vector2i:
			requestChunk(neighbor)


func _adoptCachedChunk(chunk: Vector2i) -> bool:
	if generatedChunks.has(chunk):
		return true
	if session == null or !session.hasChunkRecord(chunk):
		return false
	var record: Dictionary = session.getChunkRecord(chunk)
	if record.is_empty():
		return false
	generatedChunks[chunk] = record
	return true


## True when no build or queued chunk remains.
func isGenerationIdle() -> bool:
	return _generationQueue.is_empty() and _queuedChunks.is_empty() and _inFlightChunks.is_empty()


func pendingGenerationCount() -> int:
	return _generationQueue.size() + _inFlightChunks.size()


func _isChunkAvailable(chunk: Vector2i) -> bool:
	return generatedChunks.has(chunk) or (session != null and session.hasChunkRecord(chunk))


func chunkFinished(generatedChunk: Vector2i, data: Dictionary, idleGenerator: String) -> void:
	_inFlightChunks.erase(idleGenerator)
	super.chunkFinished(generatedChunk, data, idleGenerator)


func chunkFailed(generatedChunk: Vector2i, errors, idleGenerator: String) -> void:
	_inFlightChunks.erase(idleGenerator)
	super.chunkFailed(generatedChunk, errors, idleGenerator)


## Pumps at most CONCURRENT_CHUNK_GENERATORS builds from the demand queue.
func generateNewChunk() -> void:
	if _inFlightChunks.size() >= CONCURRENT_CHUNK_GENERATORS:
		return
	if idleGenerators.is_empty():
		return
	while !_generationQueue.is_empty():
		var nextChunk: Vector2i = _generationQueue.pop_front()
		_queuedChunks.erase(nextChunk)
		if _adoptCachedChunk(nextChunk):
			continue
		if _inFlightChunks.values().has(nextChunk):
			continue
		var generatorName: String = str(idleGenerators.pop_front())
		var generator = get_node_or_null("ChunkGenerators/{generatorName}".format({ "generatorName": generatorName }))
		if generator == null:
			idleGenerators.push_back(generatorName)
			_generationQueue.push_front(nextChunk)
			_queuedChunks[nextChunk] = true
			return
		_inFlightChunks[generatorName] = nextChunk
		generationStartCount += 1
		generator.call_deferred("initGeneration", nextChunk, session.definitionId, session)
		return
