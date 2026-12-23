extends Node

## Authoritative quest state (Docs/System Design/Journal/Quests.md). Definitions
## are authored Resources; this autoload owns only known quests' runtime progress
## and projects it for the Journal and Map read APIs. Available objectives are
## derived from completed ids and authored prerequisites, so parallel branches
## can be current at once. The Journal never mutates state: gameplay triggers
## call startQuest() and completeObjective().

signal questStateChanged(questId: String)
## Emitted whenever the derived progression projection changes (level, rolled
## item rarity or loot band). The projection is the only writer of these values.
signal progressionChanged(level: int, rarity: String, band: String)

const STATUS_ACTIVE := "active"
const STATUS_COMPLETED := "completed"
const CATALOG_PATH := "res://Data/Quests/QuestCatalog.tres"
const ProgressionTableScript = preload("res://Data/Progression/ProgressionTable.gd")
const ItemGenerationScript = preload("res://Globals/ItemGeneration.gd")
const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
## Save snapshot format for exportState()/importState(). Version 2 stores only
## completed ids because availability is derived; version-1 linear saves are
## accepted and migrate to version 2 on the next export.
const STATE_FORMAT_VERSION := 2
const LEGACY_STATE_FORMAT_VERSION := 1
const DEFAULT_MAIN_QUEST_LEVEL = {
	"level": 1,
	"rarity": "common"
}
const DEFAULT_PROGRESSION_BAND := "early"

## Derived projection written only by _projectProgression(); importState()
## recomputes it from the completed quests instead of trusting the payload.
var currentMainQuestLevel = DEFAULT_MAIN_QUEST_LEVEL.duplicate(true)
var currentBand := DEFAULT_PROGRESSION_BAND

## Test/headless seam: the separate quest-fund owner. Null resolves the autoload.
var fundProvider: Node = null
## Test/headless seam: the Party owner used by reward grants and progression.
var partyProvider: Node = null

## quest_id -> QuestDefinition.
var _definitions: Dictionary = {}
## quest_id -> {"status", "completed_objective_ids"} in completion order.
var _states: Dictionary = {}
var _dataAvailable := false
var _progressionTable = null
var _progressionErrors: Array = []


func _ready() -> void:
	if !ResourceLoader.exists(CATALOG_PATH):
		push_warning("Quests: catalog not found at " + CATALOG_PATH)
		loadProgressionTable()
		_projectProgression()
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
		loadProgressionTable()
		_projectProgression()
		return false
	var errors := catalog.validate()
	if !errors.is_empty():
		for error in errors:
			push_warning("Quests catalog: " + error)
		loadProgressionTable()
		_projectProgression()
		return false
	for definition in catalog.definitions:
		_definitions[definition.quest_id] = definition
	_dataAvailable = true
	loadProgressionTable()
	_projectProgression()
	return true


## Loads the authored progression table against the known quest ids. A table
## with errors is dropped so the projection falls back to the base defaults; the
## content lint reports the same errors before content ships.
## @return Array of error strings from the table validation
func loadProgressionTable() -> Array:
	if _progressionTable == null:
		_progressionTable = ProgressionTableScript.new()
	_progressionErrors = _progressionTable.validate(_definitions.keys())
	for error in _progressionErrors:
		push_warning("Progression table: " + str(error))
	return _progressionErrors


func _exit_tree() -> void:
	_releaseProgressionTable()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_releaseProgressionTable()


func _releaseProgressionTable() -> void:
	if _progressionTable != null and is_instance_valid(_progressionTable):
		_progressionTable.free()
	_progressionTable = null


## The authoritative progression projection derived from main-quest completion:
## the shared party level, the rolled-item rarity and the loot band. Readers
## never derive these independently.
func getProgression() -> Dictionary:
	return {
		"level": int(currentMainQuestLevel.level),
		"rarity": str(currentMainQuestLevel.rarity),
		"band": currentBand,
	}


## Loot band the next encounter request carries. Encounter pool selection and
## loot-table bands read this instead of copying a level or rarity value.
func getProgressionBand() -> String:
	return currentBand


## True when a valid catalog (including an empty one) has been loaded.
func isQuestDataAvailable() -> bool:
	return _dataAvailable


## Makes a quest known and active. Its entry objective starts available; the rest
## unlock when their prerequisites complete.
func startQuest(questId: String) -> bool:
	if !_dataAvailable or !_definitions.has(questId) or _states.has(questId):
		return false
	var definition: QuestDefinition = _definitions[questId]
	if definition.availableObjectiveIds([]).is_empty():
		push_warning("Quests: '%s' has no entry objective." % questId)
		return false
	_states[questId] = {
		"status": STATUS_ACTIVE,
		"completed_objective_ids": [],
	}
	questStateChanged.emit(questId)
	return true


## Completes any available objective once: the quest is active, the objective is
## authored and incomplete, and every prerequisite is completed. The authored
## money reward is granted in the same command, so a completion and its payout
## can never disagree. Completing the last objective marks the quest completed.
## Unknown, duplicate, unavailable and reward-rejected calls do not change state.
## Parallel objectives may complete in any order.
func completeObjective(questId: String, objectiveId: String) -> bool:
	if !_dataAvailable or !_states.has(questId):
		return false
	var state: Dictionary = _states[questId]
	if str(state.get("status", "")) != STATUS_ACTIVE:
		return false
	var definition: QuestDefinition = _definitions.get(questId, null)
	if definition == null:
		return false
	var objective := definition.objectiveById(objectiveId)
	if objective == null:
		return false
	var completedObjectives: Array = state.get("completed_objective_ids", [])
	if completedObjectives.has(objectiveId):
		return false
	if !definition.prerequisitesMet(objectiveId, completedObjectives):
		return false
	if !bool(_grantObjectiveReward(objective).get("success", false)):
		return false

	completedObjectives.append(objectiveId)
	if completedObjectives.size() >= definition.objectives.size():
		state["status"] = STATUS_COMPLETED
	_states[questId] = state
	_projectProgression()
	questStateChanged.emit(questId)
	return true


## Compatibility wrapper for callers that only own one available objective: it
## completes the quest's first available objective and nothing else. New content
## uses completeObjective() so parallel branches can complete in any order.
func completeCurrentObjective(questId: String, objectiveId: String) -> bool:
	if objectiveId.is_empty() or getCurrentObjectiveId(questId) != objectiveId:
		return false
	return completeObjective(questId, objectiveId)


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


## Every available objective that carries a map target, in the same
## deterministic order as the journal projection (quest sort order, then authored
## objective order). Completed quests, completed objectives and targetless
## objectives are absent, so the generated Clearwater Grove expedition draws no Journal badge.
func getCurrentMapMarkers() -> Array[Dictionary]:
	var markers: Array[Dictionary] = []
	if !_dataAvailable:
		return markers
	for definition in _sortedDefinitions():
		if !_states.has(definition.quest_id):
			continue
		for objective in _availableObjectives(definition, _states[definition.quest_id]):
			if objective.map_target_id.is_empty():
				continue
			markers.append({
				"quest_id": definition.quest_id,
				"objective_id": objective.objective_id,
				"target_id": objective.map_target_id,
				"icon": "quest_current",
			})
	return markers


## True when at least one quest is active. Quest state is the authoritative
## progression source; callers must not keep a second in-progress flag.
func hasActiveQuest() -> bool:
	for questId in _states:
		if str(_states[questId].get("status", "")) == STATUS_ACTIVE:
			return true
	return false


## Every available objective id for a known active quest, in authored order.
## param: Array[String]
func getAvailableObjectiveIds(questId: String) -> Array[String]:
	var available: Array[String] = []
	if !_dataAvailable or !_states.has(questId):
		return available
	var definition: QuestDefinition = _definitions.get(questId, null)
	if definition == null:
		return available
	for objective in _availableObjectives(definition, _states[questId]):
		available.append(objective.objective_id)
	return available


## Every available objective definition for a known active quest, in authored
## order. Definitions are authored Resources; callers must not mutate them.
func getAvailableObjectives(questId: String) -> Array[QuestObjectiveDefinition]:
	var available: Array[QuestObjectiveDefinition] = []
	if !_dataAvailable or !_states.has(questId):
		return available
	var definition: QuestDefinition = _definitions.get(questId, null)
	if definition == null:
		return available
	return _availableObjectives(definition, _states[questId])


## Availability query for world triggers and cutscene gating: true only while the
## objective is authored, incomplete and every prerequisite is completed. They
## must not infer quest state from flags or mutate it from a projection.
func isObjectiveAvailable(questId: String, objectiveId: String) -> bool:
	if objectiveId.is_empty() or !_dataAvailable or !_states.has(questId):
		return false
	var definition: QuestDefinition = _definitions.get(questId, null)
	if definition == null or definition.objectiveById(objectiveId) == null:
		return false
	var completed: Array = _states[questId].get("completed_objective_ids", [])
	if completed.has(objectiveId):
		return false
	return definition.prerequisitesMet(objectiveId, completed)


## Compatibility "first available" query used by the single-row Journal
## projection and legacy callers. Empty when no objective is available.
func getCurrentObjectiveId(questId: String) -> String:
	var available := getAvailableObjectiveIds(questId)
	return available[0] if !available.is_empty() else ""


## Deprecated alias of isObjectiveAvailable() kept for existing callers/tests.
func isCurrentObjective(questId: String, objectiveId: String) -> bool:
	return isObjectiveAvailable(questId, objectiveId)


## True when a quest has been started or completed. Used by cutscene shots to
## make a start idempotent when a transaction is retried.
func isQuestKnown(questId: String) -> bool:
	return _dataAvailable and _states.has(questId)


## True when a known quest's status is completed. Quest-entry triggers gate on
## this (for example Bank Robbery starts only after Pistoleros Regroup).
func isQuestCompleted(questId: String) -> bool:
	if !_states.has(questId):
		return false
	return str(_states[questId].get("status", "")) == STATUS_COMPLETED


## True when the exact objective appears in a known quest's completion history.
## Used by cutscene shots to make a completion idempotent during replay/recovery.
func isObjectiveCompleted(questId: String, objectiveId: String) -> bool:
	if !_states.has(questId):
		return false
	var completed = _states[questId].get("completed_objective_ids", [])
	return completed is Array and (completed as Array).has(objectiveId)


## The authored text of a known active quest's first available objective, or
## empty. Gate prompts use this instead of exposing the mutable state Dictionary.
func getCurrentObjectiveText(questId: String) -> String:
	if !_dataAvailable or !_states.has(questId):
		return ""
	var definition: QuestDefinition = _definitions.get(questId, null)
	if definition == null:
		return ""
	var available := _availableObjectives(definition, _states[questId])
	return available[0].objective_text if !available.is_empty() else ""


## The authored map target of the highest-priority available objective, or ""
## when no checkpoint is available. Parallel objectives are scanned in authored
## order so a targetless branch never hides a later targeted one. Vamoose
## resolves its destination from this instead of a copied flag.
func getCurrentObjectiveTarget() -> String:
	if !_dataAvailable:
		return ""
	for definition in _sortedDefinitions():
		if !_states.has(definition.quest_id):
			continue
		for objective in _availableObjectives(definition, _states[definition.quest_id]):
			if !objective.map_target_id.is_empty():
				return objective.map_target_id
	return ""


## The authored separate-fund target for a known quest, or 0 when the quest owns
## no fund (Docs/System Design/Iterative/Bank Robbery Implementation Plan.md). The target
## lives in the quest definition; the balance lives in the QuestFund service.
func getQuestFundTarget(questId: String) -> int:
	if !_dataAvailable or !_definitions.has(questId):
		return 0
	var definition: QuestDefinition = _definitions[questId]
	return maxi(0, int(definition.fund_target))


## The authored objective completed by reaching the fund target, or "".
func getFundObjectiveId(questId: String) -> String:
	if !_dataAvailable or !_definitions.has(questId):
		return ""
	var definition: QuestDefinition = _definitions[questId]
	return str(definition.fund_objective_id).strip_edges()


## Completes the authored fund objective when the separate fund has reached its
## target. Called after a confirmed Trail Return conversion; a duplicate, an
## unreached target or an unavailable objective changes nothing.
func tryCompleteFundObjective(questId: String) -> Dictionary:
	var objectiveId := getFundObjectiveId(questId)
	if objectiveId.is_empty():
		return { "success": false, "reason": "no_fund_objective" }
	var target := getQuestFundTarget(questId)
	if target <= 0:
		return { "success": false, "reason": "no_fund_target" }
	var fund := _resolveFund()
	if fund == null or !fund.has_method("getFund"):
		return { "success": false, "reason": "fund_unavailable" }
	if int(fund.getFund(questId)) < target:
		return { "success": false, "reason": "fund_below_target" }
	if !completeObjective(questId, objectiveId):
		return { "success": false, "reason": "objective_unavailable" }
	return { "success": true, "reason": "", "objective_id": objectiveId, "fund": int(fund.getFund(questId)) }


func _resolveFund() -> Node:
	if fundProvider != null:
		return fundProvider
	if !is_inside_tree():
		return null
	return get_tree().root.get_node_or_null("QuestFund")


## The authored Party money reward of one objective, or 0 when the quest or
## objective is unknown. Read-only: the reward is applied by completeObjective().
func getObjectiveRewardMoney(questId: String, objectiveId: String) -> int:
	if !_dataAvailable or !_definitions.has(questId):
		return 0
	var definition: QuestDefinition = _definitions[questId]
	var objective := definition.objectiveById(objectiveId)
	return maxi(0, int(objective.reward_money)) if objective != null else 0


## Read-only projection of one objective's authored non-money rewards.
## @return Array[{ kind, definition_id, quantity }]
func getObjectiveRewards(questId: String, objectiveId: String) -> Array:
	var rewards := []
	if !_dataAvailable or !_definitions.has(questId):
		return rewards
	var definition: QuestDefinition = _definitions[questId]
	var objective := definition.objectiveById(objectiveId)
	if objective == null:
		return rewards
	for reward in objective.rewards:
		rewards.append({
			"kind": str(reward.get("kind", "")),
			"definition_id": str(reward.get("definition_id", "")),
			"quantity": int(reward.get("quantity", 0)),
		})
	return rewards


## Authored reward boundary shared by completion: money plus item/resource/
## legendary rewards are granted once, inside the completion command, and stay
## blocked while the world is Off Trail. Trail eligibility is checked first, then
## the Party service validates inventory capacity and commits everything
## atomically; any refusal leaves the objective incomplete and state unchanged.
func _grantObjectiveReward(objective: QuestObjectiveDefinition) -> Dictionary:
	var amount := maxi(0, int(objective.reward_money))
	var hasItemRewards := !objective.rewards.is_empty()
	if amount == 0 and !hasItemRewards:
		return { "success": true, "reason": "", "money": 0, "items": [] }
	var locationsService := _serviceNode("Locations")
	if locationsService != null and locationsService.has_method("canGrantLoot") and !bool(locationsService.canGrantLoot()):
		return { "success": false, "reason": "off_trail" }
	var partyService := _resolveParty()
	if partyService == null or !partyService.has_method("grantRewards"):
		return { "success": false, "reason": "party_unavailable" }
	var built := _buildRewardItems(objective)
	if !bool(built.get("success", false)):
		return { "success": false, "reason": str(built.get("reason", "invalid_reward")) }
	var applied = partyService.grantRewards(built.items, amount)
	if applied is Dictionary and !bool(applied.get("success", true)):
		return {
			"success": false,
			"reason": str(applied.get("reason", "party_rejected")),
			"overflow": applied.get("overflow", []),
		}
	var accepted = []
	if applied is Dictionary and applied.get("accepted", []) is Array:
		accepted = (applied.get("accepted", []) as Array).duplicate(true)
	return { "success": true, "reason": "", "money": amount, "items": accepted }


## Builds prepared Party reward items from authored objective rewards. Validation
## still re-checks definitions so a hand-built fixture cannot bypass content lint.
func _buildRewardItems(objective: QuestObjectiveDefinition) -> Dictionary:
	var items := []
	if objective.rewards.is_empty():
		return { "success": true, "reason": "", "items": items }
	var catalog = ItemCatalogScript.new()
	for reward in objective.rewards:
		var kind := str(reward.get("kind", "")).strip_edges()
		var definitionId := str(reward.get("definition_id", "")).strip_edges()
		var quantityValue = reward.get("quantity", null)
		if typeof(quantityValue) != TYPE_INT:
			return { "success": false, "reason": "invalid_reward", "items": [] }
		var quantity := int(quantityValue)
		if quantity <= 0:
			return { "success": false, "reason": "invalid_reward", "items": [] }
		match kind:
			"item", "resource":
				var item = catalog.makeStackable(definitionId, quantity)
				if item.is_empty():
					return { "success": false, "reason": "invalid_reward", "items": [] }
				var itemType := str(item.get("itemType", ""))
				if kind == "resource" and itemType != "resources":
					return { "success": false, "reason": "invalid_reward", "items": [] }
				if kind == "item" and !["consumable", "map"].has(itemType):
					return { "success": false, "reason": "invalid_reward", "items": [] }
				items.append(item)
			"legendary":
				if quantity != 1:
					return { "success": false, "reason": "invalid_reward", "items": [] }
				var legendary = _generateLegendaryReward(definitionId)
				if legendary.is_empty():
					return { "success": false, "reason": "invalid_reward", "items": [] }
				items.append(legendary)
			_:
				return { "success": false, "reason": "invalid_reward", "items": [] }
	return { "success": true, "reason": "", "items": items }


func _generateLegendaryReward(legendaryId: String) -> Dictionary:
	var generator = _serviceNode("ItemGeneration")
	var temporary := generator == null
	if temporary:
		generator = ItemGenerationScript.new()
	var item: Dictionary = {}
	if generator != null and generator.has_method("generateLegendary"):
		item = generator.generateLegendary(legendaryId)
	if temporary and generator != null:
		generator.free()
	return item


## Autoload lookup used only for the authored reward boundary. A service that is
## not in the tree (isolated domain fixtures) resolves to null.
func _serviceNode(nodeName: String) -> Node:
	if !is_inside_tree():
		return null
	return get_tree().root.get_node_or_null(nodeName)


## Party service seam: tests may inject a stand-in; production resolves /root/Party.
func _resolveParty() -> Node:
	if partyProvider != null:
		return partyProvider
	return _serviceNode("Party")


## status and completed-objective order. Availability is derived from those ids
## and the authored prerequisites, so it is never persisted. Definitions stay in
## the authored catalog; only runtime progress is written.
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
			"completed_objective_ids": (state.get("completed_objective_ids", []) as Array).duplicate(),
		}
	return {
		"formatVersion": STATE_FORMAT_VERSION,
		"currentMainQuestLevel": currentMainQuestLevel.duplicate(true),
		"states": states,
	}


## Validates the entire payload (objective sequences included) before committing;
## a rejected import leaves quest state untouched. Version-1 linear payloads are
## migrated through the same validation, so an old save cannot skip objectives.
func importState(state) -> Dictionary:
	if !_dataAvailable:
		return _stateFailure("data_unavailable")
	if !(state is Dictionary):
		return _stateFailure("invalid_state")
	var formatVersion := int(state.get("formatVersion", -1))
	if formatVersion != STATE_FORMAT_VERSION and formatVersion != LEGACY_STATE_FORMAT_VERSION:
		return _stateFailure("invalid_state")
	var levelValue = state.get("currentMainQuestLevel", null)
	if !(levelValue is Dictionary):
		return _stateFailure("invalid_state")
	var level = levelValue.get("level", null)
	var rarity = levelValue.get("rarity", null)
	if typeof(level) != TYPE_INT or int(level) < 1:
		return _stateFailure("invalid_state")
	if typeof(rarity) != TYPE_STRING or !ItemGenerationScript.RARITIES.has(str(rarity)):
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
		var validatedState := {}
		if formatVersion == LEGACY_STATE_FORMAT_VERSION:
			validatedState = _migratedLegacyQuestState(_definitions[questId], entryValue)
		else:
			validatedState = _validatedQuestState(_definitions[questId], entryValue)
		if validatedState.is_empty():
			return _stateFailure("invalid_state")
		validated[questId] = validatedState

	var previous: Array = _states.keys()
	_states = validated
	_projectProgression()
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
	_projectProgression()
	for questId in cleared:
		questStateChanged.emit(str(questId))


## Recomputes the derived progression projection and pushes the level to Party.
## Called after every quest-state mutation, import and reset, so the level,
## rarity and band cannot be written at independent call sites.
func _projectProgression() -> void:
	var projection := _progressionFor(_completedQuestIds())
	currentMainQuestLevel = {
		"level": int(projection.level),
		"rarity": str(projection.rarity),
	}
	currentBand = str(projection.band)
	_applyProgressionLevel(int(projection.level))
	progressionChanged.emit(int(projection.level), str(projection.rarity), str(projection.band))


## The highest authored row whose quest is completed (or the base row).
## @param completedQuestIds Array of completed quest ids
func _progressionFor(completedQuestIds: Array) -> Dictionary:
	var selected := {
		"level": int(DEFAULT_MAIN_QUEST_LEVEL.level),
		"rarity": str(DEFAULT_MAIN_QUEST_LEVEL.rarity),
		"band": DEFAULT_PROGRESSION_BAND,
	}
	if _progressionTable == null or !_progressionErrors.is_empty():
		return selected
	for rowValue in _progressionTable.data.get("rows", []):
		if !(rowValue is Dictionary):
			continue
		var row: Dictionary = rowValue
		var questId := str(row.get("quest_id", ""))
		if questId != "" and !completedQuestIds.has(questId):
			continue
		selected = {
			"level": int(row.get("level", selected.level)),
			"rarity": str(row.get("rarity", selected.rarity)),
			"band": str(row.get("band", selected.band)),
		}
	return selected


func _completedQuestIds() -> Array:
	var completed := []
	for questIdValue in _states:
		var state = _states[questIdValue]
		if state is Dictionary and str((state as Dictionary).get("status", "")) == STATUS_COMPLETED:
			completed.append(str(questIdValue))
	return completed


## Party owns the level value; this service owns the mapping that produces it.
func _applyProgressionLevel(level: int) -> void:
	var partyService := _resolveParty()
	if partyService != null and partyService.has_method("applyProgressionLevel"):
		partyService.applyProgressionLevel(level)


## A version-2 state is valid when it lists known, unique objective ids in a real
## completion order (every objective's prerequisites appear before it), the
## status matches the completion set, and no unknown keys appear. Any
## prerequisite-respecting subset is accepted, which is what lets parallel
## branches be saved in either order.
func _validatedQuestState(definition: QuestDefinition, entry: Dictionary) -> Dictionary:
	if !_hasOnlyKeys(entry, ["status", "completed_objective_ids"]):
		return {}
	var status := str(entry.get("status", ""))
	if status != STATUS_ACTIVE and status != STATUS_COMPLETED:
		return {}
	var completedValue = entry.get("completed_objective_ids", null)
	if !(completedValue is Array):
		return {}
	var completed := []
	var seen := {}
	for objectiveIdValue in completedValue:
		if typeof(objectiveIdValue) != TYPE_STRING:
			return {}
		var objectiveId := str(objectiveIdValue)
		if seen.has(objectiveId) or definition.objectiveIndex(objectiveId) < 0:
			return {}
		if !definition.prerequisitesMet(objectiveId, completed):
			return {}
		seen[objectiveId] = true
		completed.append(objectiveId)
	if status == STATUS_COMPLETED:
		if completed.size() != definition.objectives.size():
			return {}
	elif completed.size() >= definition.objectives.size():
		return {}
	return {
		"status": status,
		"completed_objective_ids": completed,
	}


## Version-1 saves stored `current_objective_id` plus a completed prefix. They are
## converted to the completed-ids shape when the authored definition still
## matches that linear reading, then revalidated as version 2.
func _migratedLegacyQuestState(definition: QuestDefinition, entry: Dictionary) -> Dictionary:
	if !_hasOnlyKeys(entry, ["status", "current_objective_id", "completed_objective_ids"]):
		return {}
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
	return _validatedQuestState(definition, {
		"status": status,
		"completed_objective_ids": completed,
	})


func _hasOnlyKeys(entry: Dictionary, allowedKeys: Array) -> bool:
	for keyValue in entry:
		if !allowedKeys.has(str(keyValue)):
			return false
	return true


func _stateFailure(reason: String) -> Dictionary:
	return { "success": false, "reason": reason }


## Journal projection of one known quest: completed history plus every available
## objective in authored order, so parallel branches become several Next rows.
## `fund_target` is authored and read-only; the balance is read from QuestFund.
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

	var currentObjectives: Array[Dictionary] = []
	for objective in _availableObjectives(definition, state):
		currentObjectives.append({
			"objective_id": objective.objective_id,
			"text": objective.objective_text,
			"target_id": objective.map_target_id,
		})

	return {
		"quest_id": definition.quest_id,
		"title": definition.title,
		"summary": definition.summary,
		"status": str(state.get("status", STATUS_ACTIVE)),
		"sort_order": definition.sort_order,
		"history": history,
		"current_objectives": currentObjectives,
		"fund_target": definition.fund_target,
	}


## Available objectives (incomplete, prerequisites met) in authored order. The
## single-row journal projection, "first available" queries and map markers all
## derive from this one function so they cannot disagree.
func _availableObjectives(definition: QuestDefinition, state: Dictionary) -> Array[QuestObjectiveDefinition]:
	var available: Array[QuestObjectiveDefinition] = []
	if str(state.get("status", "")) != STATUS_ACTIVE:
		return available
	var completed: Array = state.get("completed_objective_ids", [])
	for objective in definition.objectives:
		if objective == null or completed.has(objective.objective_id):
			continue
		if definition.prerequisitesMet(objective.objective_id, completed):
			available.append(objective)
	return available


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
