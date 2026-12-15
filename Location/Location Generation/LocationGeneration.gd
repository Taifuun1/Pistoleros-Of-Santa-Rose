extends AStar

#@export var noise = FastNoiseLite.new()

## A pure-data WFC solve submitted to WorkerThreadPool. Process thread groups
## are synchronized with the frame and therefore still stall rendering when a
## group spends hundreds of milliseconds inside WFCSolver.run(). A worker-pool
## task is not part of that frame barrier.
class ChunkSolveTask:
	extends RefCounted

	var _mutex := Mutex.new()
	var _solver: WFCSolver
	var _result: Dictionary
	var _completed := false

	func _init(solver: WFCSolver) -> void:
		_solver = solver

	func run() -> void:
		var solvedTiles := _solver.run()
		_mutex.lock()
		_result = solvedTiles
		_completed = true
		_mutex.unlock()

	func isCompleted() -> bool:
		_mutex.lock()
		var completed := _completed
		_mutex.unlock()
		return completed

	func takeResult() -> Dictionary:
		_mutex.lock()
		var solvedTiles := _result
		_mutex.unlock()
		return solvedTiles

const MAX_POST_PROCESS_ATTEMPTS := 4

var chunkGenerationTypes

var generatedChunkPosition
var generatedChunk = {}
var tileTypes = {
	"water": [],
	"grass": [],
	"forest": []
}
var session = null
var generationVariables := {}
var solveTask: ChunkSolveTask
var solveTaskId := -1
var _typeRng: RandomNumberGenerator = null


func _ready():
	set_process(false)

## @param activeSession the GeneratedLocationSession that owns this chunk. All
## randomness (definition type, post-processing, solver) derives from its seed.
func initGeneration(selectedChunk: Vector2i, generatedLocation: String, activeSession = null):
	generatedChunkPosition = selectedChunk
	generatedChunk = {}
	tileTypes = {
		"water": [],
		"grass": [],
		"forest": []
	}
	session = activeSession
	var definitionId := generatedLocation
	var inputSetId := generatedLocation
	var seedValue: int = WaveFunctionCollapse.baseSeed
	if session != null:
		definitionId = session.definitionId
		inputSetId = session.inputSetId
		seedValue = session.sessionSeed
		_typeRng = session.rngFor("definition", selectedChunk)
	else:
		_typeRng = RandomNumberGenerator.new()
		_typeRng.randomize()

	var definition = load("res://Data/Location Generation/{generatedLocation}.gd".format({ "generatedLocation": definitionId.replace(" ", "") })).new()
	chunkGenerationTypes = definition.chunkGenerationTypes
	generationVariables = definition.generationVariables
	if definition is Node:
		definition.free()

	var processor = $ChunkProcessor
	processor.session = session
	processor.chunkSize = session.chunkSize if session != null else HelperVariables.locationChunkSize

	var model: WFCModel = WaveFunctionCollapse.models[inputSetId]
	var chunkSeed := WFCSolver.makeSeed(inputSetId, generatedChunkPosition, seedValue)
	var solver := WFCSolver.new(model, WaveFunctionCollapse.gridSize, chunkSeed)
	solveTask = ChunkSolveTask.new(solver)
	solveTaskId = WorkerThreadPool.add_task(solveTask.run, false, "WFC chunk %s" % str(generatedChunkPosition))
	set_process(true)


func _process(_delta: float) -> void:
	if solveTask == null or not solveTask.isCompleted():
		return
	# Release WorkerThreadPool's task bookkeeping. The task has already published
	# completion, so this only waits for its run() call to return and cannot turn
	# the expensive solve back into a main-thread wait.
	WorkerThreadPool.wait_for_task_completion(solveTaskId)
	var tiles := solveTask.takeResult()
	solveTask = null
	solveTaskId = -1
	set_process(false)
	processTiles(tiles)


func processTiles(tiles: Dictionary):
	var baseTiles := tiles.duplicate(true)
	var chanceTable = []
	for type in chunkGenerationTypes.chance:
		for tableItem in chunkGenerationTypes.chance[type]:
			chanceTable.append(type)

	var generationType = chanceTable[_typeRng.randi() % chanceTable.size()]
	var generationCommands = chunkGenerationTypes.types[generationType]
	var processor = $ChunkProcessor
	var attempt := 0
	while attempt < MAX_POST_PROCESS_ATTEMPTS:
		generatedChunk = {
			"tiles": baseTiles.duplicate(true),
			"vegetation": [],
			"interactables": {},
			"generationType": generationType,
		}
		tileTypes = {
			"water": [],
			"grass": [],
			"forest": []
		}
		processor.resetChunkState()
		processor.rng = _postProcessRng(attempt)
		for generationCommand in generationCommands:
			if generationCommands[generationCommand] == null:
				Callable(processor, generationCommand).call()
				continue
			Callable(processor, generationCommand).call(generationCommands[generationCommand])
		if processor.reachabilityValid:
			break
		push_warning("LocationGeneration: chunk %s post-processing attempt %d failed reachability (%s)." % [
			str(generatedChunkPosition), attempt, str(processor.reachabilityReason),
		])
		attempt += 1
	if !processor.reachabilityValid:
		push_error("LocationGeneration: chunk %s has no reachable post-processing result after %d attempts (%s; session=%s)." % [
			str(generatedChunkPosition), MAX_POST_PROCESS_ATTEMPTS,
			str(processor.reachabilityReason), str(session.instanceId) if session != null else "unbound",
		])

	$"../..".call_thread_safe("chunkFinished", generatedChunkPosition, generatedChunk.duplicate(true), name)


func _postProcessRng(attempt: int) -> RandomNumberGenerator:
	if session == null:
		return null
	if attempt == 0:
		return session.rngFor("post", generatedChunkPosition)
	return session.rngFor("post:attempt:%d" % attempt, generatedChunkPosition)
