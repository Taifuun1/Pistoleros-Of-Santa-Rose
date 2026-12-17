extends Node2D

## One pure-data WFC solve plus post-processing build submitted to
## WorkerThreadPool (Docs/System Design/Iterative/Generated Location Polish.md
## §6.4). The main thread only builds immutable inputs, polls completion and
## delivers the completed record or a test-visible failure.
class ChunkBuildTask:
	extends RefCounted

	const Processor = preload("res://Location/Location Generation/Chunk Generation/ChunkPostProcessor.gd")
	const MAX_ATTEMPTS := 4

	var _mutex := Mutex.new()
	var _model: WFCModel
	var _spec: Dictionary
	var _result: Dictionary = {}
	var _completed := false

	func _init(model: WFCModel, spec: Dictionary) -> void:
		_model = model
		_spec = spec

	func run() -> void:
		var buildStartedAt := Time.get_ticks_usec()
		var solveStartedAt := Time.get_ticks_usec()
		var solvedTiles := WFCSolver.new(_model, _spec.chunkSize, int(_spec.chunkSeed)).run()
		var solveUs := Time.get_ticks_usec() - solveStartedAt
		var generationType := _selectGenerationType()
		if generationType.is_empty():
			_publish({ "success": false, "record": {}, "errors": ["no generation types"] })
			return
		var postStartedAt := Time.get_ticks_usec()
		var attemptErrors := []
		for attempt in MAX_ATTEMPTS:
			var postRng := RandomNumberGenerator.new()
			postRng.seed = int(_spec.postProcessSeeds[attempt])
			var outcome: Dictionary = Processor.new().process(
				solvedTiles, _spec, generationType, postRng, attempt
			)
			if bool(outcome.get("success", false)):
				var postUs := Time.get_ticks_usec() - postStartedAt
				_publish({
					"success": true,
					"record": outcome.record,
					"generationType": generationType,
					"attempt": attempt,
					"errors": [],
					"stats": {
						"attempt": attempt,
						"solveMs": solveUs / 1000.0,
						"postProcessMs": postUs / 1000.0,
						"buildMs": (Time.get_ticks_usec() - buildStartedAt) / 1000.0,
					},
				})
				return
			attemptErrors.append({
				"attempt": attempt,
				"errors": outcome.get("errors", []),
			})
		_publish({ "success": false, "record": {}, "errors": attemptErrors })

	func _selectGenerationType() -> String:
		var chanceTable := []
		var types: Dictionary = _spec.chunkGenerationTypes
		for type in types.chance:
			for _tableItem in types.chance[type]:
				chanceTable.append(type)
		if chanceTable.is_empty():
			return ""
		var typeRng := RandomNumberGenerator.new()
		typeRng.seed = int(_spec.definitionSeed)
		return str(chanceTable[typeRng.randi() % chanceTable.size()])

	func _publish(result: Dictionary) -> void:
		_mutex.lock()
		_result = result
		_completed = true
		_mutex.unlock()

	func isCompleted() -> bool:
		_mutex.lock()
		var completed := _completed
		_mutex.unlock()
		return completed

	func takeResult() -> Dictionary:
		_mutex.lock()
		var result := _result
		_mutex.unlock()
		return result

const MAX_POST_PROCESS_ATTEMPTS := 4

var generatedChunkPosition := Vector2i.ZERO
var buildTask: ChunkBuildTask
var buildTaskId := -1


func _ready():
	set_process(false)

## @param activeSession the GeneratedLocationSession that owns this chunk. All
## randomness (definition type, post-processing, solver) derives from its seed.
func initGeneration(selectedChunk: Vector2i, _generatedLocation: String, activeSession = null):
	if activeSession == null:
		push_error("LocationGeneration: chunk generation requires an owned session.")
		set_process(false)
		return
	generatedChunkPosition = selectedChunk
	var definitionId: String = str(activeSession.definitionId)
	var inputSetId: String = str(activeSession.inputSetId)
	var chunkSize: Vector2i = activeSession.chunkSize

	var definition = load("res://Data/Location Generation/{generatedLocation}.gd".format({ "generatedLocation": definitionId.replace(" ", "") })).new()
	var chunkGenerationTypes = definition.chunkGenerationTypes.duplicate(true)
	var generationVariables = definition.generationVariables.duplicate(true)
	if definition is Node:
		definition.free()

	var postProcessSeeds := []
	for attempt in MAX_POST_PROCESS_ATTEMPTS:
		var purpose := "post" if attempt == 0 else "post:attempt:%d" % attempt
		postProcessSeeds.append(activeSession.seedFor(purpose, generatedChunkPosition))
	var buildSpec := {
		"chunkPosition": generatedChunkPosition,
		"chunkSize": chunkSize,
		"layoutChunks": activeSession.layoutChunks.duplicate(),
		"entryChunk": activeSession.entryChunk,
		"entryBorder": str(generationVariables.get("entryBorder", "top")),
		"generationVariables": generationVariables,
		"chunkGenerationTypes": chunkGenerationTypes,
		"inputSetId": inputSetId,
		"instanceId": activeSession.instanceId,
		"chunkSeed": WFCSolver.makeSeed(inputSetId, generatedChunkPosition, activeSession.sessionSeed),
		"definitionSeed": activeSession.seedFor("definition", generatedChunkPosition),
		"postProcessSeeds": postProcessSeeds,
		"generationVersion": GeneratedLocationSession.GENERATION_VERSION,
		"noiseOrigin": _noiseOrigin(),
	}
	var model: WFCModel = WaveFunctionCollapse.models[inputSetId]
	buildTask = ChunkBuildTask.new(model, buildSpec)
	buildTaskId = WorkerThreadPool.add_task(buildTask.run, false, "WFC build %s" % str(generatedChunkPosition))
	set_process(true)


func _process(_delta: float) -> void:
	if buildTask == null or not buildTask.isCompleted():
		return
	# Completion is already published; this only releases WorkerThreadPool's task
	# bookkeeping without waiting for solver or post-processing work.
	WorkerThreadPool.wait_for_task_completion(buildTaskId)
	var outcome := buildTask.takeResult()
	buildTask = null
	buildTaskId = -1
	set_process(false)
	var position := generatedChunkPosition
	if bool(outcome.get("success", false)):
		$"../..".call_thread_safe("recordBuildStats", position, outcome.get("stats", {}))
		$"../..".call_thread_safe("chunkFinished", position, outcome.record.duplicate(true), name)
	else:
		$"../..".call_thread_safe("chunkFailed", position, outcome.get("errors", []), name)


func _noiseOrigin() -> Vector2i:
	if has_method("local_to_map"):
		return call("local_to_map", Vector2i.ZERO)
	return Vector2i.ZERO
