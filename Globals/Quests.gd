extends Node

## Authoritative quest state (Docs/System Design/Journal/Quests.md, stage 1).
## Definitions are authored Resources; this autoload owns only known quests'
## runtime progress and projects it for the Journal and Map read APIs. The
## Journal never mutates state: gameplay triggers call startQuest() and
## completeCurrentObjective().

signal questStateChanged(questId: String)

const STATUS_ACTIVE := "active"
const STATUS_COMPLETED := "completed"
const CATALOG_PATH := "res://Data/Quests/QuestCatalog.tres"
## Save snapshot format for exportState()/importState() (Docs/System Design/
## First Steps Implementation Plan.md, save-service commit).
const STATE_FORMAT_VERSION := 1
const DEFAULT_MAIN_QUEST_LEVEL = {
	"level": 1,
	"rarity": "common"
}

var currentMainQuestLevel = DEFAULT_MAIN_QUEST_LEVEL.duplicate(true)

## quest_id -> QuestDefinition.
var _definitions: Dictionary = {}
## quest_id -> {"status", "current_objective_id", "completed_objective_ids"}.
var _states: Dictionary = {}
var _dataAvailable := false


func _ready() -> void:
	if !ResourceLoader.exists(CATALOG_PATH):
		push_warning("Quests: catalog not found at " + CATALOG_PATH)
		return
	loadCatalog(load(CATALOG_PATH) as QuestCatalog)


## Initialization/test seam. Validation is all-or-nothing: a failure clears
## definitions and runtime state instead of exposing a partial story.
func loadCatalog(catalog: QuestCatalog) -> bool:
	_definitions = {}
	_states = {}
	_dataAvailable = false
	if catalog == null:
		push_warning("Quests: catalog is missing or has the wrong type.")
		return false
	var errors := catalog.validate()
	if !errors.is_empty():
		for error in errors:
			push_warning("Quests catalog: " + error)
		return false
	for definition in catalog.definitions:
		_definitions[definition.quest_id] = definition
	_dataAvailable = true
	return true


## True when a valid catalog (including an empty one) has been loaded.
func isQuestDataAvailable() -> bool:
	return _dataAvailable


## Makes a quest known and active at its first objective.
func startQuest(questId: String) -> bool:
	if !_dataAvailable or !_definitions.has(questId) or _states.has(questId):
		return false
	var definition: QuestDefinition = _definitions[questId]
	_states[questId] = {
		"status": STATUS_ACTIVE,
		"current_objective_id": definition.objectives[0].objective_id,
		"completed_objective_ids": [],
	}
	questStateChanged.emit(questId)
	return true


## Completes the exact current objective once and advances or completes the
## quest. Unknown, duplicate, and out-of-order calls do not change state.
func completeCurrentObjective(questId: String, objectiveId: String) -> bool:
	if !_dataAvailable or !_states.has(questId):
		return false
	var state: Dictionary = _states[questId]
	if str(state.get("status", "")) != STATUS_ACTIVE:
		return false
	if str(state.get("current_objective_id", "")) != objectiveId:
		return false
	var definition: QuestDefinition = _definitions[questId]
	var objectiveIndex := definition.objectiveIndex(objectiveId)
	if objectiveIndex < 0:
		return false
	var completedObjectives: Array = state.get("completed_objective_ids", [])
	if completedObjectives.has(objectiveId):
		return false

	completedObjectives.append(objectiveId)
	if objectiveIndex + 1 < definition.objectives.size():
		state["current_objective_id"] = definition.objectives[objectiveIndex + 1].objective_id
	else:
		state["status"] = STATUS_COMPLETED
		state["current_objective_id"] = ""
	_states[questId] = state
	questStateChanged.emit(questId)
	return true


## UI-facing journal projection. Returns fresh Dictionaries/Arrays on every call
## so callers cannot mutate service state. Upcoming objectives are never exposed.
func getQuestJournalEntries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if !_dataAvailable:
		return entries
	for definition in _sortedDefinitions():
		if !_states.has(definition.quest_id):
			continue
		entries.append(_projectQuest(definition, _states[definition.quest_id]))
	return entries


## Current objectives for the Overworld map, in the same deterministic order as
## the journal projection. Completed quests and targetless objectives are absent.
func getCurrentMapMarkers() -> Array[Dictionary]:
	var markers: Array[Dictionary] = []
	if !_dataAvailable:
		return markers
	for definition in _sortedDefinitions():
		if !_states.has(definition.quest_id):
			continue
		var objective := _currentObjectiveFor(definition, _states[definition.quest_id])
		if objective == null or objective.map_target_id.is_empty():
			continue
		markers.append({
			"quest_id": definition.quest_id,
			"objective_id": objective.objective_id,
			"target_id": objective.map_target_id,
			"icon": "quest_current",
		})
	return markers


## True when at least one quest is active. Authoritative replacement for the
## removed Party.questInProgress second flag.
func hasActiveQuest() -> bool:
	for questId in _states:
		if str(_states[questId].get("status", "")) == STATUS_ACTIVE:
			return true
	return false


## The exact current objective id for a known active quest, or empty.
func getCurrentObjectiveId(questId: String) -> String:
	if !_dataAvailable or !_states.has(questId):
		return ""
	var definition: QuestDefinition = _definitions.get(questId, null)
	if definition == null:
		return ""
	var objective := _currentObjectiveFor(definition, _states[questId])
	return str(objective.objective_id) if objective != null else ""


## Read-only domain query for world triggers. They must not infer quest state
## from flags or mutate it from a projection.
func isCurrentObjective(questId: String, objectiveId: String) -> bool:
	return !objectiveId.is_empty() and getCurrentObjectiveId(questId) == objectiveId


## True when a quest has been started or completed. Used by cutscene shots to
## make a start idempotent when a transaction is retried.
func isQuestKnown(questId: String) -> bool:
	return _dataAvailable and _states.has(questId)


## True when the exact objective appears in a known quest's completion history.
## Used by cutscene shots to make a completion idempotent during replay/recovery.
func isObjectiveCompleted(questId: String, objectiveId: String) -> bool:
	if !_states.has(questId):
		return false
	var completed = _states[questId].get("completed_objective_ids", [])
	return completed is Array and (completed as Array).has(objectiveId)


## The authored text of a known active quest's current objective, or empty.
## Gate prompts use this instead of exposing the mutable state Dictionary.
func getCurrentObjectiveText(questId: String) -> String:
	if !_dataAvailable or !_states.has(questId):
		return ""
	var definition: QuestDefinition = _definitions.get(questId, null)
	if definition == null:
		return ""
	var objective := _currentObjectiveFor(definition, _states[questId])
	return objective.objective_text if objective != null else ""


## The authored map target of the highest-priority active quest's current
## objective, or "" when no checkpoint is available. Vamoose resolves its
## destination from this instead of a copied flag.
func getCurrentObjectiveTarget() -> String:
	if !_dataAvailable:
		return ""
	for definition in _sortedDefinitions():
		if !_states.has(definition.quest_id):
			continue
		var objective := _currentObjectiveFor(definition, _states[definition.quest_id])
		if objective != null and !objective.map_target_id.is_empty():
			return objective.map_target_id
	return ""


## Versioned save snapshot: the progression inputs plus every known quest's
## status, current objective and completed-objective order. Definitions stay in
## the authored catalog; only runtime progress is persisted.
func exportState() -> Dictionary:
	var states := {}
	var questIds: Array = _states.keys()
	questIds.sort()
	for questIdValue in questIds:
		var questId := str(questIdValue)
		var state = _states[questId]
		if !(state is Dictionary) or !_definitions.has(questId):
			push_warning("Quests: skipped unserializable state for '%s'." % questId)
			continue
		states[questId] = {
			"status": str(state.get("status", STATUS_ACTIVE)),
			"current_objective_id": str(state.get("current_objective_id", "")),
			"completed_objective_ids": (state.get("completed_objective_ids", []) as Array).duplicate(),
		}
	return {
		"formatVersion": STATE_FORMAT_VERSION,
		"currentMainQuestLevel": currentMainQuestLevel.duplicate(true),
		"states": states,
	}


## Validates the entire payload (objective chains included) before committing;
## a rejected import leaves quest state untouched.
func importState(state) -> Dictionary:
	if !_dataAvailable:
		return _stateFailure("data_unavailable")
	if !(state is Dictionary) or int(state.get("formatVersion", -1)) != STATE_FORMAT_VERSION:
		return _stateFailure("invalid_state")
	var levelValue = state.get("currentMainQuestLevel", null)
	if !(levelValue is Dictionary):
		return _stateFailure("invalid_state")
	var level = levelValue.get("level", null)
	var rarity = levelValue.get("rarity", null)
	if typeof(level) != TYPE_INT or int(level) < 1:
		return _stateFailure("invalid_state")
	if typeof(rarity) != TYPE_STRING or str(rarity).is_empty():
		return _stateFailure("invalid_state")
	var statesValue = state.get("states", null)
	if !(statesValue is Dictionary):
		return _stateFailure("invalid_state")

	var validated := {}
	for questIdValue in statesValue:
		var questId := str(questIdValue)
		if questId == "" or !_definitions.has(questId):
			return _stateFailure("invalid_state")
		var entryValue = statesValue[questIdValue]
		if !(entryValue is Dictionary):
			return _stateFailure("invalid_state")
		var validatedState := _validatedQuestState(_definitions[questId], entryValue)
		if validatedState.is_empty():
			return _stateFailure("invalid_state")
		validated[questId] = validatedState

	var previous: Array = _states.keys()
	currentMainQuestLevel = { "level": int(level), "rarity": str(rarity) }
	_states = validated
	for questIdValue in previous:
		if !validated.has(str(questIdValue)):
			questStateChanged.emit(str(questIdValue))
	for questIdValue in validated:
		questStateChanged.emit(str(questIdValue))
	return { "success": true, "reason": "" }


## New Game: forget all runtime progress without touching the authored catalog.
func resetForNewGame() -> void:
	var cleared: Array = _states.keys()
	_states = {}
	currentMainQuestLevel = DEFAULT_MAIN_QUEST_LEVEL.duplicate(true)
	for questId in cleared:
		questStateChanged.emit(str(questId))


## A payload state is only valid when its completed objectives are the authored
## order with no gaps or repeats and the current objective is the next one (or
## empty exactly when the quest is completed).
func _validatedQuestState(definition: QuestDefinition, entry: Dictionary) -> Dictionary:
	var status := str(entry.get("status", ""))
	if status != STATUS_ACTIVE and status != STATUS_COMPLETED:
		return {}
	var completedValue = entry.get("completed_objective_ids", null)
	if !(completedValue is Array):
		return {}
	var completed := []
	for objectiveIdValue in completedValue:
		if typeof(objectiveIdValue) != TYPE_STRING:
			return {}
		var objectiveId := str(objectiveIdValue)
		if definition.objectiveIndex(objectiveId) != completed.size():
			return {}
		completed.append(objectiveId)
	var currentValue = entry.get("current_objective_id", null)
	if typeof(currentValue) != TYPE_STRING:
		return {}
	var currentId := str(currentValue)
	if status == STATUS_ACTIVE:
		if completed.size() >= definition.objectives.size():
			return {}
		if currentId != definition.objectives[completed.size()].objective_id:
			return {}
	elif !currentId.is_empty() or completed.size() != definition.objectives.size():
		return {}
	return {
		"status": status,
		"current_objective_id": currentId,
		"completed_objective_ids": completed,
	}


func _stateFailure(reason: String) -> Dictionary:
	return { "success": false, "reason": reason }


func _projectQuest(definition: QuestDefinition, state: Dictionary) -> Dictionary:
	var history: Array[Dictionary] = []
	var completedObjectiveIds: Array = state.get("completed_objective_ids", [])
	for objectiveId in completedObjectiveIds:
		var index := definition.objectiveIndex(str(objectiveId))
		if index < 0:
			continue
		var completedObjective := definition.objectives[index]
		history.append({
			"objective_id": completedObjective.objective_id,
			"text": completedObjective.history_text,
		})

	var currentObjective: Dictionary = {}
	var objective := _currentObjectiveFor(definition, state)
	if objective != null:
		currentObjective = {
			"objective_id": objective.objective_id,
			"text": objective.objective_text,
			"target_id": objective.map_target_id,
		}

	return {
		"quest_id": definition.quest_id,
		"title": definition.title,
		"summary": definition.summary,
		"status": str(state.get("status", STATUS_ACTIVE)),
		"sort_order": definition.sort_order,
		"history": history,
		"current_objective": currentObjective,
	}


func _currentObjectiveFor(definition: QuestDefinition, state: Dictionary) -> QuestObjectiveDefinition:
	if str(state.get("status", "")) != STATUS_ACTIVE:
		return null
	var objectiveId := str(state.get("current_objective_id", ""))
	var index := definition.objectiveIndex(objectiveId)
	if index < 0:
		return null
	return definition.objectives[index]


## Authored order: sort_order, then stable quest id as the tie-breaker.
func _sortedDefinitions() -> Array[QuestDefinition]:
	var definitions: Array[QuestDefinition] = []
	for definition in _definitions.values():
		definitions.append(definition as QuestDefinition)
	definitions.sort_custom(func(a: QuestDefinition, b: QuestDefinition) -> bool:
		if a.sort_order != b.sort_order:
			return a.sort_order < b.sort_order
		return a.quest_id < b.quest_id
	)
	return definitions
