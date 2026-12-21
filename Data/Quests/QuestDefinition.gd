extends Resource
class_name QuestDefinition

## Authored quest definition (Docs/System Design/Journal/Quests.md). Objectives
## are listed in projection order; availability is a prerequisite DAG over them,
## so a quest may expose several objectives at once (parallel branches) and a
## join objective becomes available only after every branch completes.

const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const LegendaryDataScript = preload("res://Data/Items/LegendaryData.gd")
const REWARD_KINDS := ["item", "resource", "legendary"]
const REWARD_KEYS := ["kind", "definition_id", "quantity"]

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
		errors.append_array(_objectiveRewardErrors(objective))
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


## Validates every item/resource/legendary reward entry against the live
## catalogs. All errors are returned so content fixes stay one pass.
func _objectiveRewardErrors(objective: QuestObjectiveDefinition) -> Array[String]:
	var errors: Array[String] = []
	if objective.rewards.is_empty():
		return errors
	var catalog = ItemCatalogScript.new()
	var legendaries = LegendaryDataScript.new()
	var seen := {}
	var prefix := "quest '%s' objective '%s'" % [quest_id, objective.objective_id]
	for index in objective.rewards.size():
		var reward = objective.rewards[index]
		if reward == null:
			errors.append("%s reward %d is null" % [prefix, index])
			continue
		var hasUnknownKey := false
		for keyValue in reward:
			if !REWARD_KEYS.has(str(keyValue)):
				errors.append("%s reward %d has unknown key '%s'" % [prefix, index, str(keyValue)])
				hasUnknownKey = true
		if hasUnknownKey:
			continue
		var kind := str(reward.get("kind", "")).strip_edges()
		if !REWARD_KINDS.has(kind):
			errors.append("%s reward %d has unsupported kind '%s'" % [prefix, index, kind])
			continue
		var definitionId := str(reward.get("definition_id", "")).strip_edges()
		if definitionId == "":
			errors.append("%s reward %d needs a definition_id" % [prefix, index])
			continue
		var quantity = reward.get("quantity", null)
		if typeof(quantity) != TYPE_INT or int(quantity) <= 0:
			errors.append("%s reward '%s:%s' has an invalid quantity" % [prefix, kind, definitionId])
			continue
		if kind == "legendary" and int(quantity) != 1:
			errors.append("%s legendary reward '%s' must use quantity 1" % [prefix, definitionId])
			continue
		var key := kind + ":" + definitionId
		if seen.has(key):
			errors.append("%s has duplicate reward '%s'" % [prefix, key])
			continue
		seen[key] = true
		match kind:
			"item":
				var definition = catalog.getDefinition(definitionId)
				if definition.is_empty() or !["consumable", "map"].has(str(definition.get("itemType", ""))):
					errors.append("%s reward item '%s' is not a known item" % [prefix, definitionId])
			"resource":
				var definition = catalog.getDefinition(definitionId)
				if definition.is_empty() or str(definition.get("itemType", "")) != "resources":
					errors.append("%s reward resource '%s' is not a known resource" % [prefix, definitionId])
			"legendary":
				if !legendaries.legendaries.has(definitionId):
					errors.append("%s reward legendary '%s' is not authored" % [prefix, definitionId])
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
