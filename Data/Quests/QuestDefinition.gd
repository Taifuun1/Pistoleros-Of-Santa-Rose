extends Resource
class_name QuestDefinition

## Authored quest definition (Docs/System Design/Journal/Quests.md). Objectives
## are listed in projection order; availability is a prerequisite DAG over them,
## so a quest may expose several objectives at once (parallel branches) and a
## join objective becomes available only after every branch completes.

@export var quest_id: String = ""
@export var title: String = ""
@export_multiline var summary: String = ""
@export var sort_order: int = 0
## Separate quest-fund target in fund units (Docs/System Design/Iterative/Bank Robbery
## Implementation Plan.md). Zero means the quest owns no fund, so the Journal
## renders no fund row for it.
@export var fund_target: int = 0
## The objective that completes once the separate fund reaches `fund_target`
## (confirmed by the Trail Return conversion). Required whenever `fund_target`
## is positive, and must name an authored objective.
@export var fund_objective_id: String = ""
@export var objectives: Array[QuestObjectiveDefinition] = []


## Returns every validation error instead of stopping at the first one.
func validate() -> Array[String]:
	var errors: Array[String] = []
	if !quest_id.is_valid_identifier():
		errors.append("quest_id '%s' must be a non-empty identifier" % quest_id)
	if title.strip_edges().is_empty():
		errors.append("quest '%s' has an empty title" % quest_id)
	if summary.strip_edges().is_empty():
		errors.append("quest '%s' has an empty summary" % quest_id)
	if fund_target < 0:
		errors.append("quest '%s' has a negative fund_target" % quest_id)
	if objectives.is_empty():
		errors.append("quest '%s' has no objectives" % quest_id)

	var seenObjectiveIds := {}
	for index in objectives.size():
		var objective := objectives[index]
		if objective == null:
			errors.append("quest '%s' objective %d is null" % [quest_id, index])
			continue
		if !objective.objective_id.is_valid_identifier():
			errors.append("quest '%s' objective %d has invalid objective_id '%s'" % [quest_id, index, objective.objective_id])
		if seenObjectiveIds.has(objective.objective_id):
			errors.append("quest '%s' has duplicate objective_id '%s'" % [quest_id, objective.objective_id])
		seenObjectiveIds[objective.objective_id] = true
		if objective.objective_text.strip_edges().is_empty():
			errors.append("quest '%s' objective '%s' has empty objective_text" % [quest_id, objective.objective_id])
		if objective.history_text.strip_edges().is_empty():
			errors.append("quest '%s' objective '%s' has empty history_text" % [quest_id, objective.objective_id])
		if !objective.map_target_id.is_empty() and objective.map_target_id.strip_edges().is_empty():
			errors.append("quest '%s' objective '%s' has a whitespace map_target_id" % [quest_id, objective.objective_id])
		if objective.reward_money < 0:
			errors.append("quest '%s' objective '%s' has a negative reward_money" % [quest_id, objective.objective_id])
	if !objectives.is_empty():
		errors.append_array(_prerequisiteErrors(seenObjectiveIds))
	var fundObjective := fund_objective_id.strip_edges()
	if fund_target > 0 and fundObjective.is_empty():
		errors.append("quest '%s' has a fund_target but no fund_objective_id" % quest_id)
	if fundObjective.is_empty():
		return errors
	if fund_target <= 0:
		errors.append("quest '%s' authors fund_objective_id without a positive fund_target" % quest_id)
	if !seenObjectiveIds.has(fundObjective):
		errors.append("quest '%s' fund_objective_id '%s' is not an authored objective" % [quest_id, fundObjective])
	return errors


## Prerequisite rules: ids must exist, no self-reference, no repeats, one entry
## objective at minimum, and no cycles (the dependency graph is a DAG).
func _prerequisiteErrors(seenObjectiveIds: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var hasEntryObjective := false
	for objective in objectives:
		if objective == null:
			continue
		if objective.prerequisite_objective_ids.is_empty():
			hasEntryObjective = true
		var seenPrerequisites := {}
		for prerequisiteValue in objective.prerequisite_objective_ids:
			var prerequisiteId := str(prerequisiteValue)
			if prerequisiteId == objective.objective_id:
				errors.append("quest '%s' objective '%s' requires itself" % [quest_id, objective.objective_id])
			elif !seenObjectiveIds.has(prerequisiteId):
				errors.append("quest '%s' objective '%s' requires unknown objective '%s'" % [quest_id, objective.objective_id, prerequisiteId])
			if seenPrerequisites.has(prerequisiteId):
				errors.append("quest '%s' objective '%s' lists prerequisite '%s' twice" % [quest_id, objective.objective_id, prerequisiteId])
			seenPrerequisites[prerequisiteId] = true
	if !hasEntryObjective:
		errors.append("quest '%s' has no entry objective (every objective has prerequisites)" % quest_id)
	errors.append_array(_cycleErrors())
	return errors


func _cycleErrors() -> Array[String]:
	var errors: Array[String] = []
	var visiting := {}
	var visited := {}
	for objective in objectives:
		if objective == null:
			continue
		_visitForCycle(objective.objective_id, visiting, visited, errors)
	return errors


func _visitForCycle(objectiveId: String, visiting: Dictionary, visited: Dictionary, errors: Array[String]) -> void:
	if visited.has(objectiveId):
		return
	if visiting.has(objectiveId):
		errors.append("quest '%s' has a prerequisite cycle through '%s'" % [quest_id, objectiveId])
		return
	var objective := objectiveById(objectiveId)
	if objective == null:
		return
	visiting[objectiveId] = true
	for prerequisiteValue in objective.prerequisite_objective_ids:
		_visitForCycle(str(prerequisiteValue), visiting, visited, errors)
	visiting.erase(objectiveId)
	visited[objectiveId] = true


## True when every prerequisite of the objective is present in the completed ids.
## `completedObjectiveIds` is the quest state's ordered completion list.
## param: Array[String]
func prerequisitesMet(objectiveId: String, completedObjectiveIds: Array) -> bool:
	var objective := objectiveById(objectiveId)
	if objective == null:
		return false
	for prerequisiteValue in objective.prerequisite_objective_ids:
		if !completedObjectiveIds.has(str(prerequisiteValue)):
			return false
	return true


## Incomplete objectives whose prerequisites are all completed, in authored order.
## param: Array[String]
func availableObjectiveIds(completedObjectiveIds: Array) -> Array[String]:
	var available: Array[String] = []
	for objective in objectives:
		if objective == null or completedObjectiveIds.has(objective.objective_id):
			continue
		if prerequisitesMet(objective.objective_id, completedObjectiveIds):
			available.append(objective.objective_id)
	return available


## The authored objective with this id, or null when absent.
func objectiveById(objectiveId: String) -> QuestObjectiveDefinition:
	for objective in objectives:
		if objective != null and objective.objective_id == objectiveId:
			return objective
	return null


## Index of an objective id in authored order, or -1 when absent.
func objectiveIndex(objectiveId: String) -> int:
	for index in objectives.size():
		var objective := objectives[index]
		if objective != null and objective.objective_id == objectiveId:
			return index
	return -1
