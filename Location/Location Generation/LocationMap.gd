extends LocationMapBase

## WFC-generated Location entry point
## (Docs/System Design/Iterative/Generated Location Polish.md §5, §6.3).
##
## Resolves the authored definition and the owning session after the deferred
## context is applied, then generates the current chunk first and its logical
## neighbors afterwards. Every random draw comes from the session seed.

const CONCURRENT_CHUNK_GENERATORS := 1
const DEFINITION_PATH := "res://Data/Location Generation/%s.gd"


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
	chunkSize = generationVariables.get("chunkSize", HelperVariables.locationChunkSize)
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
	emptyChunks = []
	for chunkValue in layout:
		if chunkValue != currentChunk:
			emptyChunks.append(chunkValue)
	chunkPriority = currentChunk
	for _generator in CONCURRENT_CHUNK_GENERATORS:
		generateNewChunk()


## Generates the prioritized chunk first, then the remaining logical chunks on
## the idle generators. Generation order never changes a chunk's content.
func generateNewChunk() -> void:
	var prioritized := chunkPriority != null and !generatedChunks.has(chunkPriority)
	if !prioritized and emptyChunks.is_empty():
		return
	if idleGenerators.is_empty():
		return
	var generatorName = idleGenerators.pop_front()
	var generator = get_node_or_null("ChunkGenerators/{generatorName}".format({ "generatorName": generatorName }))
	if generator == null:
		# A missing generator must not consume the request.
		idleGenerators.push_back(generatorName)
		return
	if prioritized:
		var prioritizedChunk: Vector2i = chunkPriority
		chunkPriority = null
		emptyChunks.erase(prioritizedChunk)
		generator.call_deferred("initGeneration", prioritizedChunk, session.definitionId, session)
		return
	var nextChunk: Vector2i = emptyChunks.pop_front()
	generator.call_deferred("initGeneration", nextChunk, session.definitionId, session)
