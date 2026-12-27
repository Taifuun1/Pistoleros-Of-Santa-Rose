class_name EventOutcomeResolver
extends RefCounted

## Pure event-choice outcome mapping. A choice must carry an explicit `outcome`
## Dictionary; legacy choices with only a `result` string remain unavailable
## instead of executing an accidental no-op.

const EncounterRequestScript = preload("res://Shootout/EncounterRequest.gd")
const EncounterPoolDataScript = preload("res://Data/Shootout/EncounterPoolData.gd")
const ZoneCatalogScript = preload("res://Overworld/OverworldZoneCatalog.gd")
const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const ModifierDataScript = preload("res://Data/Events/ModifierData.gd")
const ItemGenerationScript = preload("res://Globals/ItemGeneration.gd")
const SUPPORTED_KINDS := [
	"none",
	"text",
	"random",
	"encounter",
	"loot",
	"resource_loss",
	"modifier",
	"trade",
	"injury",
	"recover",
	"quest",
	"scene",
	"sequence"
]
const LOOT_ITEM_KINDS := ["item", "resource"]
const MODIFIER_SCOPES := ["member", "party"]
const QUEST_ACTIONS := ["start", "complete_objective"]
const SCENE_KEYS := ["pregenerated_location", "overworld"]
const SEQUENCE_CHILD_KINDS := [
	"encounter", "loot", "resource_loss", "modifier", "trade", "injury", "recover", "quest", "scene"
]
const SEQUENCE_TERMINAL_KINDS := ["encounter", "scene"]
const SEQUENCE_TRANSACTION_KINDS := ["loot", "resource_loss", "modifier", "trade"]
const MAX_SEQUENCE_OUTCOMES := 4


## UI-facing validation without executing anything.
func canResolve(choice: Dictionary, zoneCatalog = null) -> Dictionary:
	var outcome := _outcomeFor(choice)
	if outcome.is_empty():
		return _failure("missing_outcome")
	var kind := str(outcome.get("kind", ""))
	if !SUPPORTED_KINDS.has(kind):
		return _failure("unsupported_outcome")
	match kind:
		"random":
			return _validateRandomOutcome(outcome, zoneCatalog)
		"encounter":
			return _validateEncounterOutcome(outcome, zoneCatalog)
		"loot":
			return _validateLootOutcome(outcome)
		"resource_loss":
			return _validateResourceLossOutcome(outcome)
		"modifier", "trade":
			return _validateModifierOutcome(outcome, kind)
		"injury", "recover":
			return _validateInjuryOutcome(outcome, kind)
		"quest":
			return _validateQuestOutcome(outcome)
		"scene":
			return _validateSceneOutcome(outcome)
		"sequence":
			return _validateSequenceOutcome(outcome, zoneCatalog)
		"none", "text":
			if !_hasOnlyOutcomeKeys(outcome, ["kind"]):
				return _failure("invalid_outcome")
	return {"success": true, "reason": "", "kind": kind, "outcome": outcome}


func _validateRandomOutcome(outcome: Dictionary, zoneCatalog = null) -> Dictionary:
	if !_hasOnlyOutcomeKeys(outcome, ["kind", "outcomes"]):
		return _failure("invalid_outcome")
	var branches = outcome.get("outcomes", null)
	if !(branches is Array) or (branches as Array).size() < 2:
		return _failure("invalid_outcome")
	var branchIds := {}
	for branchValue in branches:
		if !(branchValue is Dictionary):
			return _failure("invalid_outcome")
		var branch: Dictionary = branchValue
		if !_hasOnlyOutcomeKeys(branch, ["id", "weight", "result_text", "outcome"]):
			return _failure("invalid_outcome")
		var branchId := str(branch.get("id", "")).strip_edges()
		if (
			branch.has("id")
			and (branchId == "" or !branchId.is_valid_identifier() or branchIds.has(branchId))
		):
			return _failure("invalid_outcome")
		branchIds[branchId] = true
		if typeof(branch.get("weight", null)) != TYPE_INT or int(branch.weight) <= 0:
			return _failure("invalid_outcome")
		if branch.has("result_text") and str(branch.result_text).strip_edges() == "":
			return _failure("invalid_outcome")
		var nested = branch.get("outcome", null)
		if !(nested is Dictionary):
			return _failure("invalid_outcome")
		var nestedKind := str((nested as Dictionary).get("kind", ""))
		if nestedKind == "random":
			return _failure("invalid_outcome")
		var validation := canResolve({"outcome": nested}, zoneCatalog)
		if !bool(validation.get("success", false)):
			return validation
	return {"success": true, "reason": "", "kind": "random", "outcome": outcome}


func _validateSequenceOutcome(outcome: Dictionary, zoneCatalog = null) -> Dictionary:
	if !_hasOnlyOutcomeKeys(outcome, ["kind", "outcomes"]):
		return _failure("invalid_outcome")
	var children = outcome.get("outcomes", null)
	if (
		!(children is Array)
		or (children as Array).size() < 2
		or (children as Array).size() > MAX_SEQUENCE_OUTCOMES
	):
		return _failure("invalid_outcome")
	var terminalIndex := -1
	for index in (children as Array).size():
		var childValue = (children as Array)[index]
		if !(childValue is Dictionary):
			return _failure("invalid_outcome")
		var child: Dictionary = childValue
		var childKind := str(child.get("kind", ""))
		if !SEQUENCE_CHILD_KINDS.has(childKind):
			return _failure("invalid_outcome")
		if SEQUENCE_TERMINAL_KINDS.has(childKind):
			if terminalIndex >= 0:
				return _failure("invalid_outcome")
			terminalIndex = index
		var validation := canResolve({"outcome": child}, zoneCatalog)
		if !bool(validation.get("success", false)):
			return validation
	if terminalIndex >= 0 and terminalIndex != (children as Array).size() - 1:
		return _failure("invalid_outcome")
	return {"success": true, "reason": "", "kind": "sequence", "outcome": outcome}


func _validateEncounterOutcome(outcome: Dictionary, zoneCatalog = null) -> Dictionary:
	if !_hasOnlyOutcomeKeys(
		outcome, ["kind", "encounter", "poolZone", "zone", "zoneId", "sourceId", "seed"]
	):
		return _failure("invalid_outcome")
	var encounterPath := str(outcome.get("encounter", "")).strip_edges()
	var poolZone := str(outcome.get("poolZone", outcome.get("zone", ""))).strip_edges()
	if encounterPath != "":
		if !encounterPath.begins_with("res://") or !ResourceLoader.exists(encounterPath):
			return _failure("missing_encounter")
	elif poolZone == "":
		return _failure("invalid_outcome")
	else:
		if zoneCatalog == null:
			zoneCatalog = ZoneCatalogScript.new()
		if !zoneCatalog.hasZone(poolZone):
			return _failure("invalid_zone")
	return {"success": true, "reason": "", "kind": "encounter", "outcome": outcome}


func _validateLootOutcome(outcome: Dictionary) -> Dictionary:
	if outcome.has("table"):
		if !_hasOnlyOutcomeKeys(outcome, ["kind", "table"]):
			return _failure("invalid_outcome")
		return (
			{"success": true, "reason": "", "kind": "loot", "outcome": outcome}
			if !_lootTable(str(outcome.table)).is_empty()
			else _failure("invalid_outcome")
		)
	if !_hasOnlyOutcomeKeys(outcome, ["kind", "money", "items"]):
		return _failure("invalid_outcome")
	var money = outcome.get("money", 0)
	if !_validLootMoney(money):
		return _failure("invalid_outcome")
	var items = outcome.get("items", [])
	if !(items is Array):
		return _failure("invalid_outcome")
	if _lootMoneyMaximum(money) == 0 and (items as Array).is_empty():
		return _failure("invalid_outcome")
	var catalog = ItemCatalogScript.new()
	for entryValue in items:
		if !(entryValue is Dictionary):
			return _failure("invalid_outcome")
		var entry: Dictionary = entryValue
		if !_hasOnlyOutcomeKeys(entry, ["kind", "definition_id", "quantity"]):
			return _failure("invalid_outcome")
		var entryKind := str(entry.get("kind", "")).strip_edges()
		if !LOOT_ITEM_KINDS.has(entryKind):
			return _failure("invalid_outcome")
		var definitionId := str(entry.get("definition_id", "")).strip_edges()
		var quantity = entry.get("quantity", null)
		if definitionId == "" or !_validLootQuantity(quantity):
			return _failure("invalid_outcome")
		var definition = catalog.getDefinition(definitionId)
		if definition.is_empty():
			return _failure("invalid_outcome")
		var itemType := str(definition.get("itemType", ""))
		if entryKind == "resource" and itemType != "resources":
			return _failure("invalid_outcome")
		if entryKind == "item" and !["consumable", "map"].has(itemType):
			return _failure("invalid_outcome")
	return {"success": true, "reason": "", "kind": "loot", "outcome": outcome}


func _validLootQuantity(value) -> bool:
	if typeof(value) == TYPE_INT:
		return int(value) > 0
	if !(value is Dictionary) or !_hasOnlyOutcomeKeys(value, ["min", "max"]):
		return false
	return (
		typeof(value.get("min", null)) == TYPE_INT
		and typeof(value.get("max", null)) == TYPE_INT
		and int(value.min) > 0
		and int(value.max) >= int(value.min)
	)


func _rolledLootQuantity(value, rng) -> int:
	if typeof(value) == TYPE_INT:
		return int(value)
	if rng is RandomNumberGenerator:
		return (rng as RandomNumberGenerator).randi_range(int(value.min), int(value.max))
	return randi_range(int(value.min), int(value.max))


func _validLootMoney(value) -> bool:
	if value is Array:
		if (value as Array).is_empty():
			return false
		for entry in value:
			if !_validLootMoneyEntry(entry):
				return false
		return true
	return _validLootMoneyEntry(value)


func _validLootMoneyEntry(value) -> bool:
	if typeof(value) == TYPE_INT:
		return int(value) >= 0
	if !(value is Dictionary) or !_hasOnlyOutcomeKeys(value, ["min", "max"]):
		return false
	return (
		typeof(value.get("min", null)) == TYPE_INT
		and typeof(value.get("max", null)) == TYPE_INT
		and int(value.min) >= 0
		and int(value.max) >= int(value.min)
	)


func _lootMoneyMaximum(value) -> int:
	if typeof(value) == TYPE_INT:
		return int(value)
	if value is Dictionary:
		return int(value.max)
	if value is Array:
		var total := 0
		for entry in value:
			total += _lootMoneyMaximum(entry)
		return total
	return 0


func _rolledLootMoney(value, rng) -> int:
	if typeof(value) == TYPE_INT:
		return int(value)
	if value is Dictionary:
		if rng is RandomNumberGenerator:
			return (rng as RandomNumberGenerator).randi_range(int(value.min), int(value.max))
		return randi_range(int(value.min), int(value.max))
	if value is Array:
		var total := 0
		for entry in value:
			total += _rolledLootMoney(entry, rng)
		return total
	return 0


func _lootTable(path: String) -> Dictionary:
	if !path.begins_with("res://") or !ResourceLoader.exists(path):
		return {}
	var script = load(path)
	if script == null:
		return {}
	var holder = script.new()
	if holder == null or !("data" in holder) or !(holder.data is Dictionary):
		if holder != null:
			holder.free()
		return {}
	var table: Dictionary = holder.data.duplicate(true)
	holder.free()
	return table


func _validateResourceLossOutcome(outcome: Dictionary) -> Dictionary:
	if !_hasOnlyOutcomeKeys(outcome, ["kind", "resources"]):
		return _failure("invalid_outcome")
	var resources = outcome.get("resources", null)
	if !(resources is Array) or (resources as Array).is_empty():
		return _failure("invalid_outcome")
	var catalog = ItemCatalogScript.new()
	for resourceValue in resources:
		if !(resourceValue is Dictionary):
			return _failure("invalid_outcome")
		var resource: Dictionary = resourceValue
		if !_hasOnlyOutcomeKeys(resource, ["definition_id", "quantity"]):
			return _failure("invalid_outcome")
		var definitionId := str(resource.get("definition_id", "")).strip_edges()
		var quantity = resource.get("quantity", null)
		if definitionId == "" or typeof(quantity) != TYPE_INT or int(quantity) <= 0:
			return _failure("invalid_outcome")
		var definition = catalog.getDefinition(definitionId)
		if definition.is_empty() or str(definition.get("itemType", "")) != "resources":
			return _failure("invalid_outcome")
	return {"success": true, "reason": "", "kind": "resource_loss", "outcome": outcome}


func _validateModifierOutcome(outcome: Dictionary, kind: String) -> Dictionary:
	var allowed := ["kind", "modifier_id", "scope", "member", "shootouts"]
	if kind == "trade":
		allowed.append("resources")
	if !_hasOnlyOutcomeKeys(outcome, allowed):
		return _failure("invalid_outcome")
	var modifierId := str(outcome.get("modifier_id", "")).strip_edges()
	if ModifierDataScript.getDefinition(modifierId).is_empty():
		return _failure("invalid_outcome")
	var scope := str(outcome.get("scope", "")).strip_edges()
	if !MODIFIER_SCOPES.has(scope):
		return _failure("invalid_outcome")
	var shootouts = outcome.get("shootouts", null)
	if typeof(shootouts) != TYPE_INT or int(shootouts) <= 0:
		return _failure("invalid_outcome")
	var member := ""
	if outcome.has("member"):
		if typeof(outcome.get("member", null)) != TYPE_STRING:
			return _failure("invalid_outcome")
		member = str(outcome.get("member", "")).strip_edges()
		if member == "":
			return _failure("invalid_outcome")
	if scope == "party" and member != "":
		return _failure("invalid_outcome")
	if kind == "trade" and !_validResourceEntries(outcome.get("resources", null)):
		return _failure("invalid_outcome")
	return {"success": true, "reason": "", "kind": kind, "outcome": outcome}


func _validResourceEntries(resourcesValue) -> bool:
	if !(resourcesValue is Array) or (resourcesValue as Array).is_empty():
		return false
	var catalog = ItemCatalogScript.new()
	for resourceValue in resourcesValue:
		if !(resourceValue is Dictionary):
			return false
		var resource: Dictionary = resourceValue
		if !_hasOnlyOutcomeKeys(resource, ["definition_id", "quantity"]):
			return false
		var definitionId := str(resource.get("definition_id", "")).strip_edges()
		var quantity = resource.get("quantity", null)
		if definitionId == "" or typeof(quantity) != TYPE_INT or int(quantity) <= 0:
			return false
		var definition = catalog.getDefinition(definitionId)
		if definition.is_empty() or str(definition.get("itemType", "")) != "resources":
			return false
	return true


func _validateInjuryOutcome(outcome: Dictionary, kind: String) -> Dictionary:
	if !_hasOnlyOutcomeKeys(outcome, ["kind", "amount", "member"]):
		return _failure("invalid_outcome")
	var amount = outcome.get("amount", null)
	if typeof(amount) != TYPE_INT or int(amount) <= 0:
		return _failure("invalid_outcome")
	if (
		outcome.has("member")
		and (
			typeof(outcome.get("member", null)) != TYPE_STRING
			or str(outcome.get("member", "")).strip_edges() == ""
		)
	):
		return _failure("invalid_outcome")
	return {"success": true, "reason": "", "kind": kind, "outcome": outcome}


func _validateQuestOutcome(outcome: Dictionary) -> Dictionary:
	if !_hasOnlyOutcomeKeys(outcome, ["kind", "action", "quest_id", "objective_id"]):
		return _failure("invalid_outcome")
	var action := str(outcome.get("action", "")).strip_edges()
	if !QUEST_ACTIONS.has(action):
		return _failure("invalid_outcome")
	var questId := str(outcome.get("quest_id", "")).strip_edges()
	if questId == "" or !questId.is_valid_identifier():
		return _failure("invalid_outcome")
	var objectiveId := str(outcome.get("objective_id", "")).strip_edges()
	if action == "complete_objective" and (objectiveId == "" or !objectiveId.is_valid_identifier()):
		return _failure("invalid_outcome")
	if action == "start" and objectiveId != "":
		return _failure("invalid_outcome")
	return {"success": true, "reason": "", "kind": "quest", "outcome": outcome}


func _validateSceneOutcome(outcome: Dictionary) -> Dictionary:
	if !_hasOnlyOutcomeKeys(
		outcome, ["kind", "sceneKey", "location", "isTown", "playerPosition", "chunk", "tile"]
	):
		return _failure("invalid_outcome")
	var sceneKey := str(outcome.get("sceneKey", "")).strip_edges()
	if !SCENE_KEYS.has(sceneKey):
		return _failure("unsupported_scene")
	if sceneKey == "pregenerated_location":
		var locationId := str(outcome.get("location", "")).strip_edges()
		if locationId == "" or typeof(outcome.get("isTown", null)) != TYPE_BOOL:
			return _failure("invalid_outcome")
		if typeof(outcome.get("playerPosition", null)) != TYPE_VECTOR2I:
			return _failure("invalid_outcome")
	else:
		if outcome.has("chunk") != outcome.has("tile"):
			return _failure("invalid_outcome")
		if (
			outcome.has("chunk")
			and (
				typeof(outcome.get("chunk")) != TYPE_VECTOR2I
				or typeof(outcome.get("tile")) != TYPE_VECTOR2I
			)
		):
			return _failure("invalid_outcome")
	return {"success": true, "reason": "", "kind": "scene", "outcome": outcome}


func _hasOnlyOutcomeKeys(value: Dictionary, allowed: Array) -> bool:
	for keyValue in value:
		if !allowed.has(str(keyValue)):
			return false
	return true


## Validates and executes one choice. `context` supplies the current canonical
## zone, origin, Trail state, RNG, and an injected `launchEncounter` Callable.
func resolve(
	eventName: String, _eventData: Dictionary, choice: Dictionary, context: Dictionary = {}
) -> Dictionary:
	var zoneCatalog = context.get("zoneCatalog", null)
	var validation := canResolve(choice, zoneCatalog)
	if !validation.success:
		return validation
	var outcome: Dictionary = validation.outcome
	context["choice_id"] = str(choice.get("id", ""))
	match validation.kind:
		"none", "text":
			return {
				"success": true,
				"reason": "",
				"kind": validation.kind,
				"request": {},
				"launched": false,
			}
		"random":
			return _resolveRandom(eventName, _eventData, choice, outcome, context)
		"encounter":
			return _resolveEncounter(eventName, outcome, context)
		"loot":
			return _resolveLoot(outcome, context)
		"resource_loss":
			return _resolveResourceLoss(outcome, context)
		"modifier", "trade":
			return _resolveModifierOutcome(outcome, str(validation.kind), context)
		"injury":
			return _resolveInjury(outcome, context)
		"recover":
			return _resolveRecover(outcome, context)
		"quest":
			return _resolveQuest(outcome, context)
		"scene":
			return _resolveScene(outcome, context)
		"sequence":
			return _resolveSequence(eventName, choice, context)
	return _failure("unsupported_outcome")


# context: { zoneCatalog, party }
func prepare(choice: Dictionary, context: Dictionary = {}) -> Dictionary:
	var validation: Dictionary = canResolve(choice, context.get("zoneCatalog", null))
	if !bool(validation.get("success", false)):
		return validation
	var result: Dictionary = validation.duplicate(true)
	var outcome: Dictionary = validation.outcome
	if str(validation.kind) == "random":
		return _prepareRandom(choice, result, context)
	if str(validation.kind) == "sequence":
		return _prepareSequence(validation, context)
	match str(validation.kind):
		"loot":
			var reward := _lootReward(outcome, context)
			if !bool(reward.get("success", false)):
				return reward
			result["outcome"] = {
				"kind": "loot",
				"money": int(reward.money),
				"items": (reward.items as Array).duplicate(true)
			}
			result["transaction"] = {
				"money": int(reward.money),
				"items": (reward.items as Array).duplicate(true),
				"consume_resources": [],
				"modifiers": [],
			}
		"resource_loss":
			var resources := []
			var required := {}
			for entryValue in outcome.get("resources", []):
				var entry: Dictionary = entryValue
				var definitionId := str(entry.definition_id)
				var quantity := int(entry.quantity)
				resources.append({"definition_id": definitionId, "quantity": quantity})
				required[definitionId] = int(required.get(definitionId, 0)) + quantity
			var party = context.get("party", null)
			if party == null or !party.has_method("getResourceQuantity"):
				return _failure("party_unavailable", "resource_loss")
			for definitionId in required:
				if int(party.getResourceQuantity(str(definitionId))) < int(required[definitionId]):
					return _failure("insufficient_resources", "resource_loss")
			result["transaction"] = {
				"money": 0,
				"items": [],
				"consume_resources": resources,
				"modifiers": [],
			}
		"modifier", "trade":
			var modifierPrepared: Dictionary = _modifierTransaction(
				outcome, str(validation.kind), context
			)
			if !bool(modifierPrepared.get("success", false)):
				return modifierPrepared
			if modifierPrepared.has("transaction"):
				result["transaction"] = modifierPrepared.transaction
			if modifierPrepared.has("outcome"):
				result["outcome"] = modifierPrepared.outcome
	return result


func _prepareSequence(validation: Dictionary, context: Dictionary) -> Dictionary:
	var sourceOutcome: Dictionary = validation.outcome
	var sourceChildren: Array = sourceOutcome.outcomes
	var resolvedOutcome: Dictionary = sourceOutcome.duplicate(true)
	var resolvedChildren := []
	var preparedChildren := []
	var merged := {"money": 0, "items": [], "consume_resources": [], "modifiers": []}
	var hasTransaction := false
	var pendingMember := false
	for childValue in sourceChildren:
		var child: Dictionary = childValue
		var childPrepared: Dictionary = prepare(
			{"outcome": child.duplicate(true)}, context
		)
		if !bool(childPrepared.get("success", false)):
			var failure: Dictionary = childPrepared.duplicate(true)
			failure["kind"] = "sequence"
			return failure
		var childResolved: Dictionary = (childPrepared.get("outcome", child) as Dictionary).duplicate(
			true
		)
		resolvedChildren.append(childResolved)
		preparedChildren.append(childPrepared)
		if bool(childPrepared.get("pending_member", false)):
			pendingMember = true
			var pendingResources = child.get("resources", [])
			if pendingResources is Array and !(pendingResources as Array).is_empty():
				hasTransaction = true
				_mergeConsumeResources(merged["consume_resources"], pendingResources)
		var transaction = childPrepared.get("transaction", null)
		if transaction is Dictionary:
			hasTransaction = true
			_mergeTransaction(merged, transaction)
	resolvedOutcome["outcomes"] = resolvedChildren
	var result := {
		"success": true,
		"reason": "",
		"kind": "sequence",
		"outcome": resolvedOutcome,
		"children": preparedChildren,
	}
	if hasTransaction:
		var mergedValidation := _validateMergedTransaction(merged, context)
		if !bool(mergedValidation.get("success", false)):
			return mergedValidation
		result["transaction"] = merged
	if pendingMember:
		result["pending_member"] = true
	return result


func _mergeTransaction(target: Dictionary, source: Dictionary) -> void:
	target["money"] = int(target.get("money", 0)) + int(source.get("money", 0))
	for itemValue in source.get("items", []):
		target["items"].append((itemValue as Dictionary).duplicate(true))
	_mergeConsumeResources(target["consume_resources"], source.get("consume_resources", []))
	for modifierValue in source.get("modifiers", []):
		target["modifiers"].append((modifierValue as Dictionary).duplicate(true))


func _mergeConsumeResources(target: Array, entries: Array) -> void:
	for resourceValue in entries:
		var resource: Dictionary = (resourceValue as Dictionary).duplicate(true)
		var mergedEntry := false
		for existingValue in target:
			var existing: Dictionary = existingValue
			if str(existing.get("definition_id", "")) == str(resource.get("definition_id", "")):
				existing["quantity"] = int(existing.get("quantity", 0)) + int(
					resource.get("quantity", 0)
				)
				mergedEntry = true
				break
		if !mergedEntry:
			target.append(resource)


func _validateMergedTransaction(transaction: Dictionary, context: Dictionary) -> Dictionary:
	var modifiers: Array = transaction.get("modifiers", [])
	if !modifiers.is_empty():
		var modifierValidation := _validateMergedModifiers(modifiers, context)
		if !bool(modifierValidation.get("success", false)):
			return modifierValidation
	var resources: Array = transaction.get("consume_resources", [])
	if resources.is_empty():
		return {"success": true, "reason": ""}
	var party = context.get("party", null)
	if party == null or !party.has_method("getResourceQuantity"):
		return _failure("party_unavailable", "sequence")
	for resourceValue in resources:
		var resource: Dictionary = resourceValue
		var definitionId := str(resource.get("definition_id", ""))
		if (
			int(party.getResourceQuantity(definitionId)) < int(resource.get("quantity", 0))
		):
			return _failure("insufficient_resources", "sequence")
	return {"success": true, "reason": ""}


func _validateMergedModifiers(modifiers: Array, context: Dictionary) -> Dictionary:
	var party = context.get("party", null)
	if party == null or !party.has_method("getEventModifierSnapshot"):
		return _failure("party_unavailable", "sequence")
	var candidate := []
	for activeValue in party.getEventModifierSnapshot():
		if activeValue is Dictionary:
			candidate.append((activeValue as Dictionary).duplicate(true))
	for modifierValue in modifiers:
		if !(modifierValue is Dictionary):
			return _failure("invalid_outcome", "sequence")
		var descriptor: Dictionary = modifierValue
		var definitionId := str(descriptor.get("definition_id", ""))
		var definition: Dictionary = ModifierDataScript.getDefinition(definitionId)
		if definition.is_empty():
			return _failure("invalid_outcome", "sequence")
		var scope := str(descriptor.get("scope", ""))
		var member := str(descriptor.get("member", ""))
		var replaces := str(definition.get("replaces", ""))
		if replaces != "":
			var matched := false
			var remaining := []
			for activeValue in candidate:
				var active: Dictionary = activeValue
				if (
					str(active.get("definition_id", "")) == replaces
					and str(active.get("scope", "")) == scope
					and str(active.get("member", "")) == member
				):
					matched = true
				else:
					remaining.append(active)
			if !matched:
				return _failure("modifier_not_active", "sequence")
			candidate = remaining
		candidate.append({"definition_id": definitionId, "scope": scope, "member": member})
	return {"success": true, "reason": ""}


func _prepareRandom(choice: Dictionary, validation: Dictionary, context: Dictionary) -> Dictionary:
	if !bool(context.get("select_outcome", true)):
		return validation
	var selected := _selectRandomBranch(validation.outcome, context)
	if !bool(selected.get("success", false)):
		return selected
	var branch: Dictionary = selected.branch
	var resolvedChoice := choice.duplicate(true)
	resolvedChoice["outcome"] = (branch.outcome as Dictionary).duplicate(true)
	if branch.has("result_text"):
		resolvedChoice["result_text"] = str(branch.result_text)
	var prepared := prepare(resolvedChoice, context)
	if bool(prepared.get("success", false)):
		prepared["choice"] = resolvedChoice
		prepared["random_index"] = int(selected.index)
		prepared["random_outcome_id"] = str(branch.get("id", ""))
	return prepared


func _selectRandomBranch(outcome: Dictionary, context: Dictionary) -> Dictionary:
	var rng = context.get("rng", null)
	if !(rng is RandomNumberGenerator):
		return _failure("invalid_rng", "random")
	var total := 0
	for branchValue in outcome.get("outcomes", []):
		total += int((branchValue as Dictionary).weight)
	var pick := (rng as RandomNumberGenerator).randi_range(0, total - 1)
	for index in (outcome.outcomes as Array).size():
		var branch: Dictionary = outcome.outcomes[index]
		pick -= int(branch.weight)
		if pick < 0:
			return {"success": true, "reason": "", "index": index, "branch": branch}
	return _failure("invalid_outcome", "random")


func _resolveRandom(
	eventName: String,
	eventData: Dictionary,
	choice: Dictionary,
	outcome: Dictionary,
	context: Dictionary
) -> Dictionary:
	var selected := _selectRandomBranch(outcome, context)
	if !bool(selected.get("success", false)):
		return selected
	var branch: Dictionary = selected.branch
	var resolvedChoice := choice.duplicate(true)
	resolvedChoice["outcome"] = (branch.outcome as Dictionary).duplicate(true)
	if branch.has("result_text"):
		resolvedChoice["result_text"] = str(branch.result_text)
	var resolved := resolve(eventName, eventData, resolvedChoice, context)
	resolved["random_index"] = int(selected.index)
	resolved["random_outcome_id"] = str(branch.get("id", ""))
	return resolved


func _resolveSequence(
	eventName: String, choice: Dictionary, context: Dictionary
) -> Dictionary:
	var prepared: Dictionary = prepare(choice, context)
	if !bool(prepared.get("success", false)):
		return prepared
	return commitSequence(eventName, prepared, context)


## Executes a prepared sequence exactly once per child. Progress is kept in the
## caller-held prepared Dictionary so a refused retry never reapplies a child.
func commitSequence(
	eventName: String, prepared: Dictionary, context: Dictionary = {}
) -> Dictionary:
	var childrenValue = prepared.get("children", null)
	if !(childrenValue is Array):
		return _failure("invalid_outcome", "sequence")
	var progressValue = prepared.get("_sequence_progress", null)
	if !(progressValue is Dictionary):
		progressValue = {
			"transaction_done": false,
			"next_index": 0,
			"transaction_result": {},
			"results": {},
		}
		prepared["_sequence_progress"] = progressValue
	var progress: Dictionary = progressValue
	var transaction = prepared.get("transaction", null)
	if transaction is Dictionary and !bool(progress.get("transaction_done", false)):
		var party = context.get("party", null)
		if party == null or !party.has_method("applyEventTransaction"):
			return _failure("party_unavailable", "sequence")
		var applied: Dictionary = party.applyEventTransaction(transaction)
		if !bool(applied.get("success", false)):
			return _failure(str(applied.get("reason", "transaction_failed")), "sequence")
		progress["transaction_done"] = true
		progress["transaction_result"] = applied.duplicate(true)
	var children: Array = childrenValue
	var startIndex := int(progress.get("next_index", 0))
	var results: Dictionary = progress.get("results", {})
	for index in range(startIndex, children.size()):
		var childValue = children[index]
		if !(childValue is Dictionary):
			return _failure("invalid_outcome", "sequence")
		var childPrepared: Dictionary = childValue
		var childKind := str(childPrepared.get("kind", ""))
		if SEQUENCE_TRANSACTION_KINDS.has(childKind):
			progress["next_index"] = index + 1
			continue
		var childOutcomeValue = childPrepared.get("outcome", {})
		if !(childOutcomeValue is Dictionary):
			return _failure("invalid_outcome", "sequence")
		var childOutcome: Dictionary = childOutcomeValue
		var childResult: Dictionary
		match childKind:
			"injury":
				childResult = _resolveInjury(childOutcome, context)
			"recover":
				childResult = _resolveRecover(childOutcome, context)
			"quest":
				childResult = _resolveQuest(childOutcome, context)
			"scene":
				childResult = _resolveScene(childOutcome, context)
			"encounter":
				childResult = _resolveEncounter(eventName, childOutcome, context)
			_:
				return _failure("unsupported_outcome", "sequence")
		if !bool(childResult.get("success", false)):
			return _failure(str(childResult.get("reason", "sequence_failed")), "sequence")
		results[str(index)] = childResult.duplicate(true)
		progress["results"] = results
		progress["next_index"] = index + 1
	progress["results"] = results
	return _sequenceResult(prepared, progress)


func _sequenceResult(prepared: Dictionary, progress: Dictionary) -> Dictionary:
	var result := {
		"success": true,
		"reason": "",
		"kind": "sequence",
		"request": {},
		"launched": false,
		"results": [],
	}
	var transactionResultValue = progress.get("transaction_result", {})
	if transactionResultValue is Dictionary and !(transactionResultValue as Dictionary).is_empty():
		var transactionResult: Dictionary = transactionResultValue
		for keyValue in [
			"accepted",
			"acceptedInstanceIds",
			"consumed",
			"money",
			"moneyAfter",
			"granted_modifiers",
			"replaced_modifiers",
		]:
			if transactionResult.has(keyValue):
				var value = transactionResult[keyValue]
				result[keyValue] = value.duplicate(true) if (value is Array or value is Dictionary) else value
	var children: Array = prepared.get("children", [])
	var childResults: Dictionary = progress.get("results", {})
	var orderedResults := []
	for index in children.size():
		var childPreparedValue = children[index]
		if !(childPreparedValue is Dictionary):
			continue
		var childKind := str((childPreparedValue as Dictionary).get("kind", ""))
		if SEQUENCE_TRANSACTION_KINDS.has(childKind):
			continue
		var childResultValue = childResults.get(str(index), null)
		if !(childResultValue is Dictionary):
			continue
		var childResult: Dictionary = (childResultValue as Dictionary).duplicate(true)
		orderedResults.append(childResult)
		if bool(childResult.get("launched", false)):
			result["launched"] = true
			var requestValue = childResult.get("request", {})
			result["request"] = (
				requestValue.duplicate(true) if requestValue is Dictionary else requestValue
			)
		if childResult.has("scene"):
			var sceneValue = childResult.scene
			result["scene"] = sceneValue.duplicate(true) if sceneValue is Dictionary else sceneValue
	result["results"] = orderedResults
	return result


func _lootReward(outcome: Dictionary, context: Dictionary) -> Dictionary:
	if outcome.has("table"):
		var table := _lootTable(str(outcome.table))
		if table.is_empty():
			return _failure("invalid_outcome", "loot")
		var generator = context.get("itemGenerator", null)
		var ownsGenerator := false
		if generator == null:
			generator = ItemGenerationScript.new()
			ownsGenerator = true
		var reward: Dictionary = generator.generateLoot(
			table, {}, context.get("rng", null), str(context.get("zoneId", ""))
		)
		if ownsGenerator:
			generator.free()
		reward["success"] = true
		reward["reason"] = ""
		return reward
	var catalog = ItemCatalogScript.new()
	var items := []
	var money := _rolledLootMoney(outcome.get("money", 0), context.get("rng", null))
	for entryValue in outcome.get("items", []):
		var entry: Dictionary = entryValue
		var quantity := _rolledLootQuantity(entry.quantity, context.get("rng", null))
		var item = catalog.makeStackable(str(entry.definition_id), quantity)
		if item.is_empty():
			return _failure("invalid_outcome", "loot")
		items.append(item)
	return {"success": true, "reason": "", "money": money, "items": items}


func _modifierTransaction(outcome: Dictionary, kind: String, context: Dictionary) -> Dictionary:
	var party = context.get("party", null)
	if (
		party == null
		or !party.has_method("getEventModifierSnapshot")
		or !party.has_method("getResourceQuantity")
	):
		return _failure("party_unavailable", kind)
	var resources := []
	var required := {}
	if kind == "trade":
		for entryValue in outcome.get("resources", []):
			var entry: Dictionary = entryValue
			var definitionId := str(entry.definition_id)
			var quantity := int(entry.quantity)
			resources.append({"definition_id": definitionId, "quantity": quantity})
			required[definitionId] = int(required.get(definitionId, 0)) + quantity
		for definitionId in required:
			if int(party.getResourceQuantity(str(definitionId))) < int(required[definitionId]):
				return _failure("insufficient_resources", kind)
	var modifierId := str(outcome.get("modifier_id", "")).strip_edges()
	var definition: Dictionary = ModifierDataScript.getDefinition(modifierId)
	var scope := str(outcome.get("scope", "")).strip_edges()
	var member := str(outcome.get("member", "")).strip_edges()
	var replaces := str(definition.get("replaces", ""))
	var resolvedOutcome: Dictionary = outcome.duplicate(true)
	if scope == "member":
		if member != "":
			if !party.has_method("isRecruited") or !bool(party.isRecruited(member)):
				return _failure("unknown_member", kind)
		else:
			if !party.has_method("getRecruitedMemberKeys"):
				return _failure("party_unavailable", kind)
			var candidates: Array = party.getRecruitedMemberKeys()
			if replaces != "":
				var eligible: Array[String] = []
				for activeValue in party.getEventModifierSnapshot():
					if !(activeValue is Dictionary):
						continue
					var active: Dictionary = activeValue
					if (
						str(active.get("definition_id", "")) != replaces
						or str(active.get("scope", "")) != "member"
					):
						continue
					var activeMember := str(active.get("member", ""))
					if candidates.has(activeMember) and !eligible.has(activeMember):
						eligible.append(activeMember)
				candidates = eligible
			if candidates.is_empty():
				return _failure("modifier_not_active" if replaces != "" else "unknown_member", kind)
			if !bool(context.get("select_member", true)):
				return {"success": true, "reason": "", "kind": kind, "pending_member": true}
			var selectionRng = context.get("rng", null)
			if selectionRng is RandomNumberGenerator:
				member = str(
					candidates[(selectionRng as RandomNumberGenerator).randi_range(
						0, candidates.size() - 1
					)]
				)
			else:
				member = str(candidates[0])
		resolvedOutcome["member"] = member
	else:
		member = ""
		resolvedOutcome.erase("member")
	if replaces != "":
		var matched := false
		for activeValue in party.getEventModifierSnapshot():
			if !(activeValue is Dictionary):
				continue
			var active: Dictionary = activeValue
			if str(active.get("definition_id", "")) != replaces:
				continue
			if str(active.get("scope", "")) != scope or str(active.get("member", "")) != member:
				continue
			matched = true
			break
		if !matched:
			return _failure("modifier_not_active", kind)
	var transaction := {
		"money": 0,
		"items": [],
		"consume_resources": resources,
		"modifiers":
		[
			{
				"definition_id": modifierId,
				"scope": scope,
				"member": member,
				"remaining_shootouts": int(outcome.get("shootouts", 0)),
				"source_id": str(context.get("source_id", "")),
			}
		],
	}
	return {"success": true, "reason": "", "transaction": transaction, "outcome": resolvedOutcome}


func _resolveModifierOutcome(outcome: Dictionary, kind: String, context: Dictionary) -> Dictionary:
	var prepared: Dictionary = _modifierTransaction(outcome, kind, context)
	if !bool(prepared.get("success", false)):
		return prepared
	var party = context.get("party", null)
	var applied: Dictionary = party.applyEventTransaction(prepared.transaction)
	if !bool(applied.get("success", false)):
		return _failure(str(applied.get("reason", "modifier_failed")), kind)
	return {
		"success": true,
		"reason": "",
		"kind": kind,
		"consumed": (applied.get("consumed", []) as Array).duplicate(true),
		"granted_modifiers": (applied.get("granted_modifiers", []) as Array).duplicate(true),
		"replaced_modifiers": (applied.get("replaced_modifiers", []) as Array).duplicate(true),
		"request": {},
		"launched": false,
	}


func _resolveResourceLoss(outcome: Dictionary, context: Dictionary) -> Dictionary:
	var locations = context.get("locations", null)
	if (
		locations != null
		and locations.has_method("canGrantLoot")
		and !bool(locations.canGrantLoot())
	):
		return _failure("off_trail", "resource_loss")
	var party = context.get("party", null)
	if party == null or !party.has_method("applyEventTransaction"):
		return _failure("party_unavailable", "resource_loss")
	var resources: Array = outcome.get("resources", []).duplicate(true)
	var applied: Dictionary = (
		party
		. applyEventTransaction(
			{
				"money": 0,
				"items": [],
				"consume_resources": resources,
				"modifiers": [],
			}
		)
	)
	if !bool(applied.get("success", false)):
		return _failure(str(applied.get("reason", "resource_loss_failed")), "resource_loss")
	return {
		"success": true,
		"reason": "",
		"kind": "resource_loss",
		"consumed": (applied.get("consumed", []) as Array).duplicate(true),
		"request": {},
		"launched": false,
	}


func _resolveLoot(outcome: Dictionary, context: Dictionary) -> Dictionary:
	var locations = context.get("locations", null)
	var onTrail := false
	if locations != null and locations.has_method("canGrantLoot"):
		onTrail = bool(locations.canGrantLoot())
	else:
		var trailState = context.get("trailState", null)
		onTrail = (
			trailState is Dictionary and bool((trailState as Dictionary).get("onTrail", false))
		)
	if !onTrail:
		return _failure("off_trail", "loot")
	var party = context.get("party", null)
	if party == null or !party.has_method("applyEventTransaction"):
		return _failure("party_unavailable", "loot")
	var reward := _lootReward(outcome, context)
	if !bool(reward.get("success", false)):
		return reward
	var money := int(reward.get("money", 0))
	var applied: Dictionary = (
		party
		. applyEventTransaction(
			{
				"money": money,
				"items": (reward.get("items", []) as Array).duplicate(true),
				"consume_resources": [],
				"modifiers": [],
			}
		)
	)
	if !bool(applied.get("success", false)):
		return _failure(str(applied.get("reason", "loot_failed")), "loot")
	return {
		"success": true,
		"reason": "",
		"kind": "loot",
		"money": money,
		"moneyAfter": int(applied.get("moneyAfter", money)),
		"accepted": (applied.get("accepted", []) as Array).duplicate(true),
		"overflow": [],
		"request": {},
		"launched": false,
	}


func _resolveInjury(outcome: Dictionary, context: Dictionary) -> Dictionary:
	var party = context.get("party", null)
	if party == null or !party.has_method("applyInjury"):
		return _failure("party_unavailable", "injury")
	var partyResult = party.applyInjury(
		int(outcome.get("amount", 0)), str(outcome.get("member", "")).strip_edges()
	)
	if partyResult is Dictionary and !bool(partyResult.get("success", true)):
		return _failure(str(partyResult.get("reason", "injury_failed")), "injury")
	return {
		"success": true,
		"reason": "",
		"kind": "injury",
		"amount": int(outcome.get("amount", 0)),
		"member": str(outcome.get("member", "")).strip_edges(),
		"request": {},
		"launched": false,
	}


func _resolveRecover(outcome: Dictionary, context: Dictionary) -> Dictionary:
	var party = context.get("party", null)
	if party == null or !party.has_method("reduceInjury"):
		return _failure("party_unavailable", "recover")
	var partyResult = party.reduceInjury(
		int(outcome.get("amount", 0)), str(outcome.get("member", "")).strip_edges()
	)
	if partyResult is Dictionary and !bool(partyResult.get("success", true)):
		return _failure(str(partyResult.get("reason", "recover_failed")), "recover")
	return {
		"success": true,
		"reason": "",
		"kind": "recover",
		"amount": int(outcome.get("amount", 0)),
		"member": str(outcome.get("member", "")).strip_edges(),
		"request": {},
		"launched": false,
	}


func _resolveQuest(outcome: Dictionary, context: Dictionary) -> Dictionary:
	var quests = context.get("quests", null)
	if quests == null:
		return _failure("quest_unavailable", "quest")
	var action := str(outcome.get("action", "")).strip_edges()
	var questId := str(outcome.get("quest_id", "")).strip_edges()
	var objectiveId := str(outcome.get("objective_id", "")).strip_edges()
	var succeeded := false
	if action == "start":
		succeeded = quests.has_method("startQuest") and bool(quests.startQuest(questId))
	else:
		succeeded = (
			quests.has_method("completeObjective")
			and bool(quests.completeObjective(questId, objectiveId))
		)
	if !succeeded:
		return _failure(
			"quest_unavailable" if action == "start" else "objective_unavailable", "quest"
		)
	return {
		"success": true,
		"reason": "",
		"kind": "quest",
		"action": action,
		"quest_id": questId,
		"objective_id": objectiveId,
		"request": {},
		"launched": false,
	}


func _resolveScene(outcome: Dictionary, context: Dictionary) -> Dictionary:
	var scene := {
		"sceneKey": str(outcome.get("sceneKey", "")).strip_edges(),
	}
	if str(scene.sceneKey) == "pregenerated_location":
		scene["location"] = str(outcome.get("location", "")).strip_edges()
		scene["isTown"] = bool(outcome.get("isTown", false))
		scene["playerPosition"] = outcome.get("playerPosition", Vector2i.ZERO)
		if !bool(scene.isTown):
			var locations = context.get("locations", null)
			if locations != null and locations.has_method("canAccessLocation"):
				if !bool(locations.canAccessLocation(false)):
					return _failure("off_trail", "scene")
			elif !_contextOnTrail(context):
				return _failure("off_trail", "scene")
	elif outcome.has("chunk"):
		scene["chunk"] = outcome.chunk
		scene["tile"] = outcome.tile
	var changeScene = context.get("changeScene", Callable())
	if !changeScene.is_valid():
		return _failure("scene_unavailable", "scene")
	var changed = changeScene.call(scene)
	var success := (
		bool(changed)
		if changed is bool
		else (changed is Dictionary and bool(changed.get("success", false)))
	)
	if !success:
		var reason := (
			str((changed as Dictionary).get("reason", "scene_failed"))
			if changed is Dictionary
			else "scene_failed"
		)
		return _failure(reason, "scene")
	return {
		"success": true,
		"reason": "",
		"kind": "scene",
		"scene": scene,
		"request": {},
		"launched": false,
	}


func _contextOnTrail(context: Dictionary) -> bool:
	var locations = context.get("locations", null)
	if locations != null and locations.has_method("canGrantLoot"):
		return bool(locations.canGrantLoot())
	var trailState = context.get("trailState", null)
	if trailState is Dictionary:
		return bool((trailState as Dictionary).get("onTrail", false))
	return false


func _resolveEncounter(eventName: String, outcome: Dictionary, context: Dictionary) -> Dictionary:
	var rng: RandomNumberGenerator = context.get("rng", null)
	var zoneId := str(outcome.get("zoneId", context.get("zoneId", ""))).strip_edges()
	var encounterPath := str(outcome.get("encounter", "")).strip_edges()
	var poolZone := str(outcome.get("poolZone", outcome.get("zone", ""))).strip_edges()
	if encounterPath == "":
		var pools = context.get("encounterPools", null)
		if pools == null:
			pools = EncounterPoolDataScript.new()
			pools.loadProductionPools()
		var selected: Dictionary = pools.selectEncounter(
			poolZone, rng, context.get("zoneCatalog", null)
		)
		if !selected.success:
			return _failure(str(selected.reason))
		encounterPath = str(selected.encounterPath)
		if zoneId == "":
			zoneId = poolZone
	var launch = context.get("launchEncounter", Callable())
	if !launch.is_valid():
		return _failure("launch_unavailable")
	var sourceId := str(outcome.get("sourceId", ""))
	if sourceId == "":
		sourceId = eventName
		var sourcePrefix := str(context.get("source_id", ""))
		if sourcePrefix != "":
			sourceId = sourcePrefix
		var choiceId := str(context.get("choice_id", ""))
		if sourcePrefix != "" and choiceId != "":
			sourceId = "%s:%s" % [sourceId, choiceId]
	var encounterSource := (
		"location_event" if str(context.get("surface", "")) == "location" else "overworld_event"
	)
	var request = (
		EncounterRequestScript
		. make(
			{
				"encounterPath": encounterPath,
				"zoneId": zoneId,
				"source": encounterSource,
				"sourceId": sourceId,
				"origin": context.get("origin", {}),
				"progression": context.get("progression", {}),
				"trailState": context.get("trailState", {}),
				"seed": int(outcome.get("seed", -1)),
			},
			context.get("zoneCatalog", null),
			context.get("locations", null)
		)
	)
	if !request.isValid():
		return _failure(request.reason())
	var launched := bool(launch.call(request))
	if !launched:
		return _failure("launch_failed")
	return {
		"success": true,
		"reason": "",
		"kind": "encounter",
		"request": request,
		"launched": true,
	}


func _outcomeFor(choice: Dictionary) -> Dictionary:
	if choice.get("outcome", null) is Dictionary and !choice.outcome.is_empty():
		return (choice.get("outcome") as Dictionary).duplicate(true)
	return {}


func _failure(reason: String, kind := "") -> Dictionary:
	return {
		"success": false,
		"reason": reason,
		"kind": kind,
		"outcome": {},
		"request": {},
		"launched": false,
	}
