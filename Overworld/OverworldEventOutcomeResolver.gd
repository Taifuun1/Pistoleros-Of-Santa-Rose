class_name OverworldEventOutcomeResolver
extends RefCounted

## Pure event-choice outcome mapping. A choice must carry an explicit `outcome`
## Dictionary; legacy choices with only a `result` string remain unavailable
## instead of executing an accidental no-op.

const EncounterRequestScript = preload("res://Shootout/EncounterRequest.gd")
const EncounterPoolDataScript = preload("res://Data/Shootout/EncounterPoolData.gd")
const ZoneCatalogScript = preload("res://Overworld/OverworldZoneCatalog.gd")
const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const SUPPORTED_KINDS := ["none", "text", "encounter", "loot", "injury", "recover", "quest", "scene"]
const LOOT_ITEM_KINDS := ["item", "resource"]
const QUEST_ACTIONS := ["start", "complete_objective"]
const SCENE_KEYS := ["pregenerated_location", "overworld"]


## UI-facing validation without executing anything.
func canResolve(choice: Dictionary, zoneCatalog = null) -> Dictionary:
	var outcome := _outcomeFor(choice)
	if outcome.is_empty():
		return _failure("missing_outcome")
	var kind := str(outcome.get("kind", ""))
	if !SUPPORTED_KINDS.has(kind):
		return _failure("unsupported_outcome")
	match kind:
		"encounter":
			return _validateEncounterOutcome(outcome, zoneCatalog)
		"loot":
			return _validateLootOutcome(outcome)
		"injury", "recover":
			return _validateInjuryOutcome(outcome, kind)
		"quest":
			return _validateQuestOutcome(outcome)
		"scene":
			return _validateSceneOutcome(outcome)
		"none", "text":
			if !_hasOnlyOutcomeKeys(outcome, ["kind"]):
				return _failure("invalid_outcome")
	return { "success": true, "reason": "", "kind": kind, "outcome": outcome }


func _validateEncounterOutcome(outcome: Dictionary, zoneCatalog = null) -> Dictionary:
	if !_hasOnlyOutcomeKeys(outcome, ["kind", "encounter", "poolZone", "zone", "zoneId", "sourceId", "seed"]):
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
	return { "success": true, "reason": "", "kind": "encounter", "outcome": outcome }


func _validateLootOutcome(outcome: Dictionary) -> Dictionary:
	if !_hasOnlyOutcomeKeys(outcome, ["kind", "money", "items"]):
		return _failure("invalid_outcome")
	var money = outcome.get("money", 0)
	if typeof(money) != TYPE_INT or int(money) < 0:
		return _failure("invalid_outcome")
	var items = outcome.get("items", [])
	if !(items is Array):
		return _failure("invalid_outcome")
	if int(money) == 0 and (items as Array).is_empty():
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
		if definitionId == "" or typeof(quantity) != TYPE_INT or int(quantity) <= 0:
			return _failure("invalid_outcome")
		var definition = catalog.getDefinition(definitionId)
		if definition.is_empty():
			return _failure("invalid_outcome")
		var itemType := str(definition.get("itemType", ""))
		if entryKind == "resource" and itemType != "resources":
			return _failure("invalid_outcome")
		if entryKind == "item" and !["consumable", "map"].has(itemType):
			return _failure("invalid_outcome")
	return { "success": true, "reason": "", "kind": "loot", "outcome": outcome }


func _validateInjuryOutcome(outcome: Dictionary, kind: String) -> Dictionary:
	if !_hasOnlyOutcomeKeys(outcome, ["kind", "amount", "member"]):
		return _failure("invalid_outcome")
	var amount = outcome.get("amount", null)
	if typeof(amount) != TYPE_INT or int(amount) <= 0:
		return _failure("invalid_outcome")
	if outcome.has("member") and (typeof(outcome.get("member", null)) != TYPE_STRING or str(outcome.get("member", "")).strip_edges() == ""):
		return _failure("invalid_outcome")
	return { "success": true, "reason": "", "kind": kind, "outcome": outcome }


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
	return { "success": true, "reason": "", "kind": "quest", "outcome": outcome }


func _validateSceneOutcome(outcome: Dictionary) -> Dictionary:
	if !_hasOnlyOutcomeKeys(outcome, ["kind", "sceneKey", "location", "isTown", "playerPosition", "chunk", "tile"]):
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
		if outcome.has("chunk") and (typeof(outcome.get("chunk")) != TYPE_VECTOR2I or typeof(outcome.get("tile")) != TYPE_VECTOR2I):
			return _failure("invalid_outcome")
	return { "success": true, "reason": "", "kind": "scene", "outcome": outcome }


func _hasOnlyOutcomeKeys(value: Dictionary, allowed: Array) -> bool:
	for keyValue in value:
		if !allowed.has(str(keyValue)):
			return false
	return true


## Validates and executes one choice. `context` supplies the current canonical
## zone, origin, Trail state, RNG, and an injected `launchEncounter` Callable.
func resolve(eventName: String, _eventData: Dictionary, choice: Dictionary, context: Dictionary = {}) -> Dictionary:
	var zoneCatalog = context.get("zoneCatalog", null)
	var validation := canResolve(choice, zoneCatalog)
	if !validation.success:
		return validation
	var outcome: Dictionary = validation.outcome
	match validation.kind:
		"none", "text":
			return {
				"success": true,
				"reason": "",
				"kind": validation.kind,
				"request": {},
				"launched": false,
			}
		"encounter":
			return _resolveEncounter(eventName, outcome, context)
		"loot":
			return _resolveLoot(outcome, context)
		"injury":
			return _resolveInjury(outcome, context)
		"recover":
			return _resolveRecover(outcome, context)
		"quest":
			return _resolveQuest(outcome, context)
		"scene":
			return _resolveScene(outcome, context)
	return _failure("unsupported_outcome")


func _resolveLoot(outcome: Dictionary, context: Dictionary) -> Dictionary:
	var locations = context.get("locations", null)
	var onTrail := false
	if locations != null and locations.has_method("canGrantLoot"):
		onTrail = bool(locations.canGrantLoot())
	else:
		var trailState = context.get("trailState", null)
		onTrail = trailState is Dictionary and bool((trailState as Dictionary).get("onTrail", false))
	if !onTrail:
		return _failure("off_trail", "loot")
	var party = context.get("party", null)
	if party == null or !party.has_method("applyLoot"):
		return _failure("party_unavailable", "loot")
	var catalog = ItemCatalogScript.new()
	var items := []
	for entryValue in outcome.get("items", []):
		var entry: Dictionary = entryValue
		var item = catalog.makeStackable(str(entry.definition_id).strip_edges(), int(entry.quantity))
		if item.is_empty():
			return _failure("invalid_outcome", "loot")
		items.append(item)
	var money := int(outcome.get("money", 0))
	var applied = party.applyLoot({ "money": money, "items": items })
	if !(applied is Dictionary) or !bool(applied.get("success", true)):
		return _failure(str((applied as Dictionary).get("reason", "loot_failed")) if applied is Dictionary else "loot_failed", "loot")
	var accepted: Array = []
	var overflow: Array = []
	if applied is Dictionary:
		if applied.get("accepted", []) is Array:
			accepted = (applied.get("accepted", []) as Array).duplicate(true)
		if applied.get("overflow", []) is Array:
			overflow = (applied.get("overflow", []) as Array).duplicate(true)
	return {
		"success": true,
		"reason": "",
		"kind": "loot",
		"money": money,
		"accepted": accepted,
		"overflow": overflow,
		"request": {},
		"launched": false,
	}


func _resolveInjury(outcome: Dictionary, context: Dictionary) -> Dictionary:
	var party = context.get("party", null)
	if party == null or !party.has_method("applyInjury"):
		return _failure("party_unavailable", "injury")
	var partyResult = party.applyInjury(int(outcome.get("amount", 0)), str(outcome.get("member", "")).strip_edges())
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
	var partyResult = party.reduceInjury(int(outcome.get("amount", 0)), str(outcome.get("member", "")).strip_edges())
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
		succeeded = quests.has_method("completeObjective") and bool(quests.completeObjective(questId, objectiveId))
	if !succeeded:
		return _failure("quest_unavailable" if action == "start" else "objective_unavailable", "quest")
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
	var success := bool(changed) if changed is bool else (changed is Dictionary and bool(changed.get("success", false)))
	if !success:
		var reason := str((changed as Dictionary).get("reason", "scene_failed")) if changed is Dictionary else "scene_failed"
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
		var selected: Dictionary = pools.selectEncounter(poolZone, rng, context.get("zoneCatalog", null))
		if !selected.success:
			return _failure(str(selected.reason))
		encounterPath = str(selected.encounterPath)
		if zoneId == "":
			zoneId = poolZone
	var launch = context.get("launchEncounter", Callable())
	if !launch.is_valid():
		return _failure("launch_unavailable")
	var request = EncounterRequestScript.make({
		"encounterPath": encounterPath,
		"zoneId": zoneId,
		"source": "overworld_event",
		"sourceId": str(outcome.get("sourceId", eventName)),
		"origin": context.get("origin", {}),
		"progression": context.get("progression", {}),
		"trailState": context.get("trailState", {}),
		"seed": int(outcome.get("seed", -1)),
	}, context.get("zoneCatalog", null), context.get("locations", null))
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