extends Node

## Supply domain coordinator: owns wagon damage, active meal/Leisure state,
## travel cadence, settled trigger ids and deterministic roll counters. Party
## remains the sole inventory owner; this node never carries item stacks.
## Design source: Docs/System Design/Iterative/Supply Feature Implementation
## Plan.md §3–§4. Phase 1 provides persistence, validation and reset scaffolding.

signal supplyChanged(snapshot)
signal supplyConsumed(entries)
signal wagonChanged(level)
signal campOpened(snapshot)
signal mealCooked(result)

const SupplyBalanceScript = preload("res://Data/Supplies/SupplyBalance.gd")
const SupplyRulesScript = preload("res://Globals/SupplyRules.gd")
const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const WeaponDataScript = preload("res://Data/Items/WeaponData.gd")
const LEISURE_SUPPLY_KINDS = ["drink", "cigarette", "girlie"]
const USE_SUPPLY_KINDS = ["drink", "cigarette", "girlie", "tools"]

const STATE_FORMAT_VERSION := 1
const STATE_KEYS := [
	"formatVersion", "trailDepartureId", "wagonDamageLevel", "activeMeal",
	"activeLeisure", "progTravelRemainder", "settledTriggerIds", "rollCounter",
]
const ACTIVE_MEAL_KEYS := [
	"sourceId", "definitionId", "partyLevel", "effects",
	"targetMemberKeys", "remainingTiles", "remainingShootouts",
]
const ACTIVE_LEISURE_KEYS := [
	"sourceId", "instanceId", "definitionId", "targetScope", "member",
	"effects", "cylinder", "cylinderResult", "remainingShootouts",
]

var wagonDamageLevel := 0
var activeMeal := {}
var activeLeisure: Array = []
var progTravelRemainder := 0.0
var settledTriggerIds: Array = []
var rollCounter := 0
var trailDepartureId := 0
var _campFlowActive := false
var _partyProvider: Node = null
var _locationsProvider: Node = null
var _eventsProvider: Node = null
var _vendorsProvider: Node = null
var _handledShootoutResultIds := {}
var _nextProgBucketByDeparture := {}


func _ready() -> void:
	bindProviders(
		get_node_or_null("/root/Party"),
		get_node_or_null("/root/Locations"),
		get_node_or_null("/root/Events"),
		get_node_or_null("/root/Vendors")
	)


func bindProviders(party: Node = null, locations: Node = null, events: Node = null, vendors: Node = null) -> void:
	_partyProvider = party
	_vendorsProvider = vendors
	bindLocations(locations)
	_bindEvents(events)


func bindLocations(locations: Node) -> void:
	if _locationsProvider != null and is_instance_valid(_locationsProvider):
		if _locationsProvider.has_signal("trailDeparted") and _locationsProvider.trailDeparted.is_connected(_onTrailDeparted):
			_locationsProvider.trailDeparted.disconnect(_onTrailDeparted)
		if _locationsProvider.has_signal("townEntered") and _locationsProvider.townEntered.is_connected(_onTownEntered):
			_locationsProvider.townEntered.disconnect(_onTownEntered)
	_locationsProvider = locations
	if _locationsProvider != null:
		if _locationsProvider.has_signal("trailDeparted"):
			if !_locationsProvider.trailDeparted.is_connected(_onTrailDeparted):
				_locationsProvider.trailDeparted.connect(_onTrailDeparted)
		if _locationsProvider.has_signal("townEntered"):
			if !_locationsProvider.townEntered.is_connected(_onTownEntered):
				_locationsProvider.townEntered.connect(_onTownEntered)


func _bindEvents(events: Node) -> void:
	if _eventsProvider != null and is_instance_valid(_eventsProvider):
		if _eventsProvider.has_signal("closed") and _eventsProvider.closed.is_connected(_onEventClosed):
			_eventsProvider.closed.disconnect(_onEventClosed)
	_eventsProvider = events
	if _eventsProvider != null and _eventsProvider.has_signal("closed"):
		if !_eventsProvider.closed.is_connected(_onEventClosed):
			_eventsProvider.closed.connect(_onEventClosed)


func _party() -> Node:
	if _partyProvider != null and is_instance_valid(_partyProvider):
		return _partyProvider
	return _rootNode("Party")


func _locations() -> Node:
	if _locationsProvider != null and is_instance_valid(_locationsProvider):
		return _locationsProvider
	return _rootNode("Locations")


func _events() -> Node:
	if _eventsProvider != null and is_instance_valid(_eventsProvider):
		return _eventsProvider
	return _rootNode("Events")


func _rootNode(nodeName: String) -> Node:
	if !is_inside_tree() or get_tree().root == null:
		return null
	return get_tree().root.get_node_or_null(nodeName)


func _supply_inventory_snapshot(party: Node) -> Dictionary:
	if party != null and party.has_method("getSupplySnapshot"):
		return party.getSupplySnapshot()
	if party != null and party.has_method("getInventorySnapshot"):
		return party.getInventorySnapshot()
	return { "items": [], "members": [] }


func _onTrailDeparted(departureId: int) -> void:
	trailDepartureId = maxi(0, departureId)
	progTravelRemainder = 0.0
	settledTriggerIds = []
	_nextProgBucketByDeparture.clear()


func _onTownEntered(_locationId: String) -> void:
	_reset_for_town()


func _onEventClosed(result) -> void:
	if !(result is Dictionary):
		return
	var outcome: Dictionary = result
	onEventSettled(str(outcome.get("settlement_id", "")), outcome)


static func canonicalState(departureId: int = 0) -> Dictionary:
	return {
		"formatVersion": STATE_FORMAT_VERSION,
		"trailDepartureId": maxi(0, departureId),
		"wagonDamageLevel": 0,
		"activeMeal": {},
		"activeLeisure": [],
		"progTravelRemainder": 0.0,
		"settledTriggerIds": [],
		"rollCounter": 0,
	}


func exportState() -> Dictionary:
	return {
		"formatVersion": STATE_FORMAT_VERSION,
		"trailDepartureId": trailDepartureId,
		"wagonDamageLevel": wagonDamageLevel,
		"activeMeal": activeMeal.duplicate(true),
		"activeLeisure": activeLeisure.duplicate(true),
		"progTravelRemainder": progTravelRemainder,
		"settledTriggerIds": settledTriggerIds.duplicate(),
		"rollCounter": rollCounter,
	}


func importState(state) -> Dictionary:
	var audit := auditState(state)
	if !bool(audit.get("success", false)):
		return { "success": false, "reason": str(audit.get("reason", "invalid_state")) }
	var data: Dictionary = state
	trailDepartureId = int(data.trailDepartureId)
	wagonDamageLevel = int(data.wagonDamageLevel)
	var importedMeal: Dictionary = (data.activeMeal as Dictionary).duplicate(true)
	if !importedMeal.is_empty():
		importedMeal["remainingTiles"] = float(importedMeal.get("remainingTiles", 0.0))
		var effects: Dictionary = (importedMeal.get("effects", {}) as Dictionary).duplicate(true)
		for statKeyValue in effects.keys():
			var statKey := str(statKeyValue)
			if SupplyBalanceScript.RESISTANCE_STATS.has(statKey):
				effects[statKey] = float(effects[statKey])
			else:
				effects[statKey] = int(effects[statKey])
		importedMeal["effects"] = effects
	activeMeal = importedMeal
	activeLeisure = (data.activeLeisure as Array).duplicate(true)
	progTravelRemainder = float(data.progTravelRemainder)
	settledTriggerIds = (data.settledTriggerIds as Array).duplicate()
	rollCounter = int(data.rollCounter)
	_campFlowActive = false
	_nextProgBucketByDeparture.clear()
	supplyChanged.emit(getSnapshot())
	return { "success": true, "reason": "" }


func resetForNewGame() -> void:
	var canonical := canonicalState(0)
	trailDepartureId = int(canonical.trailDepartureId)
	wagonDamageLevel = int(canonical.wagonDamageLevel)
	activeMeal = (canonical.activeMeal as Dictionary).duplicate(true)
	activeLeisure = (canonical.activeLeisure as Array).duplicate(true)
	progTravelRemainder = float(canonical.progTravelRemainder)
	settledTriggerIds = (canonical.settledTriggerIds as Array).duplicate()
	rollCounter = int(canonical.rollCounter)
	_handledShootoutResultIds = {}
	_campFlowActive = false
	_nextProgBucketByDeparture.clear()
	wagonChanged.emit(wagonDamageLevel)
	supplyChanged.emit(getSnapshot())


func getSnapshot() -> Dictionary:
	return exportState()


func getWagonEffects() -> Dictionary:
	return SupplyRulesScript.wagonEffects(wagonDamageLevel)


## Derived HUD projection (never serialized): totals recomputed from Party
## inventory plus the current wagon tier, Camp quantity and availability.
func getHudSnapshot() -> Dictionary:
	var party = _party()
	var items: Array = []
	if party != null and party.has_method("getInventorySnapshot"):
		var snapshot: Dictionary = _supply_inventory_snapshot(party)
		items = snapshot.get("items", []) if snapshot.get("items", []) is Array else []
	var catalog = ItemCatalogScript.new()
	var durations := []
	if !activeMeal.is_empty():
		durations.append({
			"kind": "meal",
			"sourceId": str(activeMeal.get("sourceId", "")),
			"remainingTiles": float(activeMeal.get("remainingTiles", 0.0)),
			"remainingShootouts": int(activeMeal.get("remainingShootouts", 0)),
		})
	for entryValue in activeLeisure:
		if entryValue is Dictionary:
			durations.append({
				"kind": "leisure",
				"sourceId": str(entryValue.get("sourceId", "")),
				"definitionId": str(entryValue.get("definitionId", "")),
				"remainingShootouts": int(entryValue.get("remainingShootouts", 0)),
			})
	var totals: Dictionary = SupplyRulesScript.projectTotals(items, catalog.definitions, wagonDamageLevel, durations)
	var wagon: Dictionary = SupplyRulesScript.wagonEffects(wagonDamageLevel)
	totals["campQuantity"] = int(totals.get("campsRemaining", 0))
	totals["wagonState"] = str(wagon.get("state", ""))
	totals["wagonEffects"] = wagon
	totals["campAvailability"] = getCampAvailability()
	totals["activeMeal"] = activeMeal.duplicate(true)
	totals["activeLeisure"] = activeLeisure.duplicate(true)
	totals["trailDepartureId"] = trailDepartureId
	return totals


func getSpeedMultiplier() -> float:
	return float(getWagonEffects().get("effectiveSpeedMultiplier", 1.0))


func getStatModifierEntries(memberKey: String = "") -> Array:
	var entries := []
	var wagon := SupplyRulesScript.wagonEffects(wagonDamageLevel)
	var stat_effects: Dictionary = wagon.get("statEffects", {})
	for statKey in ["mxHp", "sixShootin", "highTailin", "taffyin", "style", "sand"]:
		var amount := int(stat_effects.get(statKey, 0))
		if amount == 0:
			continue
		entries.append({
			"stat": statKey,
			"amount": amount,
			"definition_id": "supply_wagon",
			"instance_id": "supply_wagon_%d" % wagonDamageLevel,
			"scope": "party",
			"member": "",
			"remaining_shootouts": 0,
		})
	for entryValue in activeLeisure:
		if !(entryValue is Dictionary):
			continue
		var entry: Dictionary = entryValue
		var scope := str(entry.get("targetScope", "member"))
		var member := str(entry.get("member", ""))
		if scope == "member" and member != memberKey:
			continue
		if scope == "party" and member != "":
			continue
		var definitionId := str(entry.get("definitionId", ""))
		var sourceId := str(entry.get("sourceId", ""))
		var effects: Dictionary = entry.get("effects", {}) if entry.get("effects", {}) is Dictionary else {}
		var added_effect := false
		for statKeyValue in effects:
			var statKey := str(statKeyValue)
			var amount := int(effects[statKeyValue])
			if amount == 0:
				continue
			added_effect = true
			entries.append({
				"stat": statKey,
				"amount": amount,
				"definition_id": definitionId,
				"instance_id": sourceId,
				"scope": scope,
				"member": member,
				"remaining_shootouts": int(entry.get("remainingShootouts", 0)),
			})
		if !added_effect:
			var cylinder = entry.get("cylinder", null)
			if cylinder is Dictionary and !(cylinder as Dictionary).is_empty():
				entries.append({
					"stat": "cylinder",
					"amount": 1,
					"definition_id": definitionId,
					"instance_id": sourceId,
					"scope": scope,
					"member": member,
					"remaining_shootouts": int(entry.get("remainingShootouts", 0)),
				})
	if !activeMeal.is_empty():
		var meal_targets: Array = activeMeal.get("targetMemberKeys", [])
		if memberKey == "" or meal_targets.has(memberKey):
			var meal_effects: Dictionary = activeMeal.get("effects", {}) if activeMeal.get("effects", {}) is Dictionary else {}
			for statKeyValue in meal_effects:
				var statKey := str(statKeyValue)
				var rawAmount = meal_effects[statKeyValue]
				if SupplyBalanceScript.RESISTANCE_STATS.has(statKey):
					var amount := float(rawAmount)
					if is_zero_approx(amount):
						continue
					entries.append({
						"stat": statKey,
						"amount": amount,
						"definition_id": "supply_meal",
						"instance_id": str(activeMeal.get("sourceId", "supply_meal")),
						"scope": "party",
						"member": "",
						"remaining_shootouts": int(activeMeal.get("remainingShootouts", 0)),
						"remaining_tiles": float(activeMeal.get("remainingTiles", 0.0)),
					})
				else:
					var amount := int(rawAmount)
					if amount == 0:
						continue
					entries.append({
						"stat": statKey,
						"amount": amount,
						"definition_id": "supply_meal",
						"instance_id": str(activeMeal.get("sourceId", "supply_meal")),
						"scope": "party",
						"member": "",
						"remaining_shootouts": int(activeMeal.get("remainingShootouts", 0)),
						"remaining_tiles": float(activeMeal.get("remainingTiles", 0.0)),
					})
	return entries


func getCylinderModifiersForMember(memberKey: String) -> Array:
	var modifiers := []
	for entryValue in activeLeisure:
		if !(entryValue is Dictionary):
			continue
		var entry: Dictionary = entryValue
		var scope := str(entry.get("targetScope", "member"))
		var member := str(entry.get("member", ""))
		if scope == "member" and member != memberKey:
			continue
		if scope == "party" and member != "":
			continue
		var cylinder = entry.get("cylinder", null)
		if !(cylinder is Dictionary) or (cylinder as Dictionary).is_empty():
			continue
		modifiers.append({
			"sourceId": str(entry.get("sourceId", "")),
			"definitionId": str(entry.get("definitionId", "")),
			"cylinder": (cylinder as Dictionary).duplicate(true),
			"cylinderResult": (entry.get("cylinderResult", {}) as Dictionary).duplicate(true) if entry.get("cylinderResult", {}) is Dictionary else {},
		})
	return modifiers


## Validated Journal Use preview for a carried Supply (Drink, Cigarette, Girlie
## or Tools). Never consumes or mutates.
func getSupplyUsePreview(instanceId: String, targetMemberKey: String = "") -> Dictionary:
	var item := _carried_supply_item(instanceId)
	if item.is_empty():
		return _use_preview_failure("unknown_item")
	var definitionId := str(item.get("definitionId", ""))
	var definition := _catalog_definition(definitionId)
	if definition.is_empty() or str(definition.get("itemType", "")) != "supply":
		return _use_preview_failure("invalid_definition")
	var kind := str(definition.get("supplyKind", ""))
	if !USE_SUPPLY_KINDS.has(kind):
		return _use_preview_failure("wrong_item_type")
	var targets := _party_member_targets()
	if kind == "tools":
		var tool_reason := _tool_context_reason()
		if tool_reason != "":
			return _use_preview_failure(tool_reason)
		if wagonDamageLevel <= 0:
			return _use_preview_failure("not_damaged")
		return {
			"success": true,
			"reason": "",
			"definitionId": definitionId,
			"itemName": str(item.get("name", definitionId)),
			"supplyKind": kind,
			"targetScope": "none",
			"requiresTarget": false,
			"targets": [],
			"selectedTarget": "",
			"effectLines": _leisure_effect_lines(definition),
			"durationText": "Repairs one wagon level.",
			"consumeText": "One copy will be consumed.",
		}
	var context_reason := _leisure_context_reason()
	if context_reason != "":
		return _use_preview_failure(context_reason, targets, targetMemberKey)
	var activation: Dictionary = definition.get("activation", {})
	var target_scope := str(activation.get("targetScope", "member"))
	var selected_target := ""
	if target_scope == "member":
		if targetMemberKey.strip_edges().is_empty():
			return _use_preview_failure("missing_target", targets, "")
		if !_party_has_member(targetMemberKey):
			return _use_preview_failure("unknown_member", targets, targetMemberKey)
		selected_target = targetMemberKey
	var preview_targets := targets if target_scope == "party" else targets
	return {
		"success": true,
		"reason": "",
		"definitionId": definitionId,
		"itemName": str(item.get("name", definitionId)),
		"supplyKind": kind,
		"targetScope": target_scope,
		"requiresTarget": target_scope == "member",
		"targets": preview_targets,
		"selectedTarget": selected_target,
		"effectLines": _leisure_effect_lines(definition),
		"durationText": "Lasts %d completed Shootout%s." % [SupplyBalanceScript.LEISURE_SHOOTOUT_DURATION, "" if SupplyBalanceScript.LEISURE_SHOOTOUT_DURATION == 1 else "s"],
		"consumeText": "One copy will be consumed.",
	}


## Journal Use dispatcher for Supplies. Returns the InventoryTab success/reason
## contract and forwards to the canonical activation/repair commands.
func useSupply(instanceId: String, targetMemberKey: String = "") -> Dictionary:
	var item := _carried_supply_item(instanceId)
	if item.is_empty():
		return { "success": false, "reason": "unknown_item" }
	var definitionId := str(item.get("definitionId", ""))
	var definition := _catalog_definition(definitionId)
	if definition.is_empty() or str(definition.get("itemType", "")) != "supply":
		return { "success": false, "reason": "invalid_definition" }
	var kind := str(definition.get("supplyKind", ""))
	if kind == "tools":
		var repaired: Dictionary = repairWithTool(instanceId)
		if bool(repaired.get("ok", false)):
			return {
				"success": true, "reason": "", "kind": kind,
				"definitionId": definitionId, "consumed": true,
				"fromLevel": repaired.get("fromLevel", 0), "toLevel": repaired.get("toLevel", 0),
			}
		return { "success": false, "reason": str(repaired.get("code", repaired.get("reason", "invalid_context"))) }
	if !LEISURE_SUPPLY_KINDS.has(kind):
		return { "success": false, "reason": "wrong_item_type" }
	var target := targetMemberKey if str(definition.get("activation", {}).get("targetScope", "member")) == "member" else ""
	var activated: Dictionary = activateLeisure(instanceId, definitionId, target)
	if bool(activated.get("ok", false)):
		return {
			"success": true,
			"reason": "",
			"kind": kind,
			"definitionId": definitionId,
			"consumed": true,
			"sourceId": activated.get("sourceId", ""),
			"member": activated.get("member", ""),
			"targets": activated.get("targets", []),
			"replaced": bool(activated.get("replaced", false)),
			"cylinderResult": activated.get("cylinderResult", {}),
		}
	return { "success": false, "reason": str(activated.get("code", activated.get("reason", "invalid_context"))) }


## Deliberate Drink/Cigarette/Girlie activation. Validates context, targets and
## item before an atomic exact consumption; recasts replace same definition/target,
## different definitions stack independently and retain source identity.
func activateLeisure(instanceId: String, definitionId: String, targetMemberKey: String = "") -> Dictionary:
	var item := _carried_supply_item(instanceId)
	if item.is_empty():
		return _leisure_failure("unknown_item")
	var actual_definition_id := str(item.get("definitionId", ""))
	if definitionId.strip_edges().is_empty():
		definitionId = actual_definition_id
	if actual_definition_id != definitionId:
		return _leisure_failure("definition_mismatch")
	var definition := _catalog_definition(definitionId)
	if definition.is_empty() or str(definition.get("itemType", "")) != "supply":
		return _leisure_failure("invalid_definition")
	var kind := str(definition.get("supplyKind", ""))
	if !LEISURE_SUPPLY_KINDS.has(kind):
		return _leisure_failure("wrong_item_type")
	var context_reason := _leisure_context_reason()
	if context_reason != "":
		return _leisure_failure(context_reason)
	var activation: Dictionary = definition.get("activation", {})
	var target_scope := str(activation.get("targetScope", "member"))
	var member := ""
	var target_keys := []
	if target_scope == "member":
		if targetMemberKey.strip_edges().is_empty():
			return _leisure_failure("missing_target")
		if !_party_has_member(targetMemberKey):
			return _leisure_failure("unknown_member")
		member = targetMemberKey
		target_keys = [member]
	else:
		target_keys = _party_member_keys()
		if target_keys.is_empty():
			return _leisure_failure("no_party")
	var effects := {}
	if kind == "drink" or kind == "girlie":
		var effect_list = activation.get("effects", [])
		if effect_list is Array:
			for effectValue in effect_list:
				if effectValue is Dictionary:
					effects[str(effectValue.get("stat", ""))] = int(effectValue.get("amount", 0))
	var next_number := rollCounter + 1
	var cylinder := {}
	var cylinder_result := {}
	if kind == "cigarette":
		var cylinder_data = activation.get("cylinder", null)
		if !(cylinder_data is Dictionary):
			return _leisure_failure("invalid_definition")
		cylinder = (cylinder_data as Dictionary).duplicate(true)
		if str(cylinder.get("kind", "")) == "numeric_roll":
			var chamber_count := _weapon_cylinder_length(member)
			var seed_text := "%s|%s|%s|%d|%s" % [definitionId, member, instanceId, next_number, str(cylinder)]
			cylinder_result = { "rolls": _roll_wild_west(seed_text, chamber_count) }
	var source_id := "leisure:%d" % next_number
	var new_entry := {
		"sourceId": source_id,
		"instanceId": instanceId,
		"definitionId": definitionId,
		"targetScope": target_scope,
		"member": member,
		"effects": effects,
		"cylinder": cylinder,
		"cylinderResult": cylinder_result,
		"remainingShootouts": int(activation.get("shootouts", SupplyBalanceScript.LEISURE_SHOOTOUT_DURATION)),
	}
	var survivors := []
	var replaced := false
	for existingValue in activeLeisure:
		if !(existingValue is Dictionary):
			continue
		var existing: Dictionary = existingValue
		var same_target := str(existing.get("definitionId", "")) == definitionId and str(existing.get("targetScope", "")) == target_scope and str(existing.get("member", "")) == member
		if same_target:
			replaced = true
			continue
		survivors.append(existing.duplicate(true))
	var candidate := survivors.duplicate(true)
	candidate.append(new_entry)
	var candidate_state := exportState()
	candidate_state["activeLeisure"] = candidate
	candidate_state["rollCounter"] = next_number
	if !bool(auditState(candidate_state).get("success", false)):
		return _leisure_failure("invalid_state")
	var party = _party()
	if party == null or !party.has_method("consumeSupplyStacks"):
		return _leisure_failure("party_unavailable")
	var consume_result: Dictionary = party.consumeSupplyStacks([{
		"instanceId": instanceId, "definitionId": definitionId, "quantity": 1,
	}])
	if !bool(consume_result.get("success", false)):
		return _leisure_failure(str(consume_result.get("reason", "consume_failed")))
	activeLeisure = candidate
	rollCounter = next_number
	_reconcile_party_hp()
	supplyChanged.emit(getSnapshot())
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"definitionId": definitionId,
		"sourceId": source_id,
		"kind": kind,
		"targetScope": target_scope,
		"member": member,
		"targets": target_keys,
		"replaced": replaced,
		"cylinderResult": cylinder_result.duplicate(true),
		"remainingShootouts": int(new_entry.remainingShootouts),
	}


func getCampAvailability() -> Dictionary:
	var count := _carried_camp_count()
	var context_reason := _camp_context_reason()
	if context_reason != "":
		return { "ok": false, "success": false, "code": context_reason, "reason": context_reason, "campsRemaining": count }
	if _campFlowActive:
		return { "ok": false, "success": false, "code": "camp_in_progress", "reason": "camp_in_progress", "campsRemaining": count }
	if !activeMeal.is_empty():
		return { "ok": false, "success": false, "code": "active_meal", "reason": "active_meal", "campsRemaining": count }
	if count <= 0:
		return { "ok": false, "success": false, "code": "no_camp", "reason": "no_camp", "campsRemaining": 0 }
	return { "ok": true, "success": true, "code": "", "reason": "", "campsRemaining": count }


## Camp button command: validates availability, immediately consumes exactly one
## Camp, and opens the camping flow. There is no cancellation/refund path.
func startCamp() -> Dictionary:
	var context_reason := _camp_context_reason()
	if context_reason != "":
		return _camp_failure(context_reason)
	if _campFlowActive:
		return _camp_failure("camp_in_progress")
	if !activeMeal.is_empty():
		return _camp_failure("active_meal")
	var party = _party()
	if party == null or !party.has_method("getInventorySnapshot") or !party.has_method("consumeSupplyStacks"):
		return _camp_failure("party_unavailable")
	var snapshot: Dictionary = _supply_inventory_snapshot(party)
	var camp_instance_id := ""
	for itemValue in snapshot.get("items", []):
		if !(itemValue is Dictionary):
			continue
		var item: Dictionary = itemValue
		if str(item.get("itemType", "")) != "supply":
			continue
		var definition := _catalog_definition(str(item.get("definitionId", "")))
		if str(definition.get("supplyKind", "")) != "camp":
			continue
		if int(item.get("quantity", 0)) > 0:
			camp_instance_id = str(item.get("instanceId", ""))
			break
	if camp_instance_id == "":
		return _camp_failure("no_camp")
	var consumed: Dictionary = party.consumeSupplyStacks([{
		"instanceId": camp_instance_id,
		"definitionId": "camp",
		"quantity": 1,
	}])
	if !bool(consumed.get("success", false)):
		return _camp_failure(str(consumed.get("reason", "consume_failed")))
	_campFlowActive = true
	var after_snapshot: Dictionary = _supply_inventory_snapshot(party)
	var remaining := 0
	for itemValue in after_snapshot.get("items", []):
		if itemValue is Dictionary:
			var definition := _catalog_definition(str(itemValue.get("definitionId", "")))
			if str(definition.get("supplyKind", "")) == "camp":
				remaining += int(itemValue.get("quantity", 0))
	supplyChanged.emit(getSnapshot())
	campOpened.emit(getSnapshot())
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"success": true,
		"consumed": consumed.get("consumed", []).duplicate(true),
		"campRemaining": remaining,
	}


func closeCampScreen() -> Dictionary:
	_campFlowActive = false
	return { "ok": true, "code": "", "reason": "", "refunded": false }


func previewMeal(selection: Array) -> Dictionary:
	return SupplyRulesScript.previewMeal(selection, _party_level(), _party_member_keys())


## Cook confirmation: validates the actual carried Chuck stacks, caps at the
## cooking-time party level, snapshots all recruited members, consumes the exact
## ingredient stacks and creates the meal atomically.
func cookMeal(selection: Array) -> Dictionary:
	if !_campFlowActive:
		return _camp_failure("camp_not_open")
	var context_reason := _camp_context_reason()
	if context_reason != "":
		return _camp_failure(context_reason)
	if !activeMeal.is_empty():
		return _camp_failure("active_meal")
	var party = _party()
	if party == null or !party.has_method("getInventorySnapshot") or !party.has_method("consumeSupplyStacks"):
		return _camp_failure("party_unavailable")
	var snapshot: Dictionary = _supply_inventory_snapshot(party)
	var normalized := _normalize_cook_selection(selection, snapshot.get("items", []))
	if !bool(normalized.get("ok", false)):
		return _camp_failure(str(normalized.get("reason", "invalid_selection")))
	var member_keys := _party_member_keys()
	if member_keys.is_empty():
		return _camp_failure("no_party")
	var level := _party_level()
	var preview: Dictionary = SupplyRulesScript.previewMeal(normalized.get("previewSelection", []), level, member_keys)
	if !bool(preview.get("ok", false)):
		return _camp_failure(str(preview.get("reason", "invalid_selection")))
	var next_number := rollCounter + 1
	var source_id := "meal:%d" % next_number
	var meal := {
		"sourceId": source_id,
		"definitionId": "camp",
		"partyLevel": level,
		"effects": (preview.get("effects", {}) as Dictionary).duplicate(true),
		"targetMemberKeys": member_keys.duplicate(),
		"remainingTiles": float(SupplyBalanceScript.MEAL_TILE_DURATION),
		"remainingShootouts": SupplyBalanceScript.MEAL_SHOOTOUT_DURATION,
	}
	var candidate_state: Dictionary = exportState()
	candidate_state["activeMeal"] = meal.duplicate(true)
	candidate_state["rollCounter"] = next_number
	if !bool(auditState(candidate_state).get("success", false)):
		return _camp_failure("invalid_state")
	var consume_stacks: Array = normalized.get("consumeStacks", [])
	if !consume_stacks.is_empty():
		var consumed: Dictionary = party.consumeSupplyStacks(consume_stacks)
		if !bool(consumed.get("success", false)):
			return _camp_failure(str(consumed.get("reason", "consume_failed")))
	activeMeal = meal
	rollCounter = next_number
	_campFlowActive = false
	_reconcile_party_hp()
	var result := {
		"ok": true,
		"code": "",
		"reason": "",
		"success": true,
		"sourceId": source_id,
		"definitionId": "camp",
		"partyLevel": level,
		"effects": (meal.get("effects", {}) as Dictionary).duplicate(true),
		"targetMemberKeys": member_keys.duplicate(),
		"duration": {
			"tiles": SupplyBalanceScript.MEAL_TILE_DURATION,
			"shootouts": SupplyBalanceScript.MEAL_SHOOTOUT_DURATION,
		},
		"consumedStacks": consume_stacks.duplicate(true),
		"meal": meal.duplicate(true),
	}
	mealCooked.emit(result.duplicate(true))
	supplyChanged.emit(getSnapshot())
	return result


## Automatic attrition entry point (Prog/Fettle/Kilter). It validates the
## trigger id, settles once, consumes planned exact stacks atomically, then
## applies any empty-stock penalty.
func consumeForTrigger(track: String, triggerId: String) -> Dictionary:
	if !SupplyBalanceScript.AUTOMATIC_TRACKS.has(track):
		return _command_failure("invalid_track")
	if triggerId.strip_edges().is_empty():
		return _command_failure("invalid_trigger")
	if !_is_on_trail():
		return _command_failure("off_trail")
	if settledTriggerIds.has(triggerId):
		return {
			"ok": true,
			"code": "already_settled",
			"reason": "",
			"triggered": false,
			"consumed": [],
			"stacks": [],
			"penalty": "",
			"feedback": [],
		}
	var party = _party()
	if party == null or !party.has_method("getInventorySnapshot"):
		return _command_failure("party_unavailable")
	var catalog = ItemCatalogScript.new()
	var snapshot: Dictionary = _supply_inventory_snapshot(party)
	var plan: Dictionary = SupplyRulesScript.planAutomaticConsumption(
		track,
		triggerId,
		snapshot.get("items", []),
		catalog.definitions
	)
	if !bool(plan.get("ok", false)):
		return _command_failure(str(plan.get("reason", "invalid_trigger")))
	if bool(plan.get("triggered", false)) and !(plan.get("stacks", []) as Array).is_empty():
		var consumeResult: Dictionary = party.consumeSupplyStacks(plan.get("stacks", []))
		if !bool(consumeResult.get("success", false)):
			return _command_failure(str(consumeResult.get("reason", "consume_failed")))
	if bool(plan.get("triggered", false)):
		var penalty := str(plan.get("penalty", ""))
		if penalty == SupplyBalanceScript.PENALTY_PROG_STARVATION:
			if party.has_method("applyStarvationInjury"):
				var injury: Dictionary = party.applyStarvationInjury(SupplyBalanceScript.EMPTY_PROG_MXHP_PENALTY)
				if !bool(injury.get("success", false)):
					return _command_failure(str(injury.get("reason", "starvation_failed")))
		elif penalty == SupplyBalanceScript.PENALTY_KILTER_DAMAGE:
			_apply_kilter_damage()
	settledTriggerIds.append(triggerId)
	_record_settled_prog_bucket(triggerId)
	if bool(plan.get("triggered", false)) and !(plan.get("feedback", []) as Array).is_empty():
		supplyConsumed.emit((plan.get("feedback", []) as Array).duplicate(true))
	supplyChanged.emit(getSnapshot())
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"triggerId": triggerId,
		"triggered": bool(plan.get("triggered", false)),
		"consumed": (plan.get("consumed", []) as Array).duplicate(true),
		"stacks": (plan.get("stacks", []) as Array).duplicate(true),
		"penalty": str(plan.get("penalty", "")),
		"feedback": (plan.get("feedback", []) as Array).duplicate(true),
	}


func onActualDistance(delta: Vector2, sourceId: String = "") -> Dictionary:
	if !_is_on_trail():
		return { "ok": false, "code": "off_trail", "reason": "off_trail", "tiles": 0.0, "triggered": 0, "results": [] }
	if _is_paused_or_modal():
		return { "ok": false, "code": "paused_or_modal", "reason": "paused_or_modal", "tiles": 0.0, "triggered": 0, "results": [] }
	var tiles: float = SupplyRulesScript.tileDistance(delta)
	if tiles <= 0.0:
		return { "ok": false, "code": "invalid_distance", "reason": "invalid_distance", "tiles": 0.0, "triggered": 0, "results": [] }
	progTravelRemainder += tiles
	var trigger_results := []
	while progTravelRemainder >= float(SupplyRulesScript.TILES_PER_SUPPLY_TRIGGER):
		progTravelRemainder -= float(SupplyRulesScript.TILES_PER_SUPPLY_TRIGGER)
		var bucket := _next_prog_bucket()
		var triggerId := "prog:%d:%d" % [trailDepartureId, bucket]
		var result := consumeForTrigger("prog", triggerId)
		trigger_results.append(result)
		if !bool(result.get("ok", false)):
			break
	var meal_expired := _advance_meal_tiles(tiles)
	if meal_expired:
		supplyChanged.emit(getSnapshot())
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"sourceId": sourceId,
		"tiles": tiles,
		"triggered": trigger_results.size(),
		"results": trigger_results,
		"mealExpired": meal_expired,
	}


func onChunkFirstDiscovered(sessionId: String, chunkId: String) -> Dictionary:
	if sessionId.strip_edges().is_empty() or chunkId.strip_edges().is_empty():
		return _command_failure("invalid_ids", "fettle")
	var triggerId := "chunk:%s:%s" % [sessionId, chunkId]
	var result := consumeForTrigger("fettle", triggerId)
	if result.has("triggerId"):
		result["triggerId"] = triggerId
	return result


func onEventSettled(settlementId: String, result: Dictionary) -> Dictionary:
	if settlementId.strip_edges().is_empty():
		return _command_failure("invalid_settlement", "kilter")
	var resolution := str(result.get("resolution", ""))
	if !bool(result.get("success", false)) or !["committed", "reward_abandoned", "encounter_launched"].has(resolution):
		return {
			"ok": true,
			"code": "ignored_resolution",
			"reason": "",
			"triggered": false,
			"consumed": [],
			"stacks": [],
			"penalty": "",
			"feedback": [],
		}
	if !_is_on_trail():
		return { "ok": true, "code": "off_trail", "reason": "off_trail", "triggered": false, "consumed": [], "stacks": [], "penalty": "", "feedback": [] }
	var triggerId := "event:%s" % settlementId
	var result_plan := consumeForTrigger("kilter", triggerId)
	if result_plan.has("triggerId"):
		result_plan["triggerId"] = triggerId
	return result_plan


func onShootoutCompleted(resultId: String, outcome: String) -> Dictionary:
	if resultId.strip_edges().is_empty():
		return { "ok": false, "code": "invalid_result", "reason": "invalid_result", "changed": false }
	if _handledShootoutResultIds.has(resultId):
		return { "ok": true, "code": "already_handled", "reason": "", "changed": false, "expiredMeal": false, "expiredLeisureIds": [] }
	if !["victory", "defeat", "fled", "vamoose"].has(outcome):
		return { "ok": true, "code": "ignored_outcome", "reason": "", "changed": false, "expiredMeal": false, "expiredLeisureIds": [] }
	_handledShootoutResultIds[resultId] = true
	var changed := false
	var expired_meal := false
	if !activeMeal.is_empty():
		var remaining_shootouts := int(activeMeal.get("remainingShootouts", 0)) - 1
		if remaining_shootouts <= 0:
			activeMeal = {}
			expired_meal = true
		else:
			activeMeal["remainingShootouts"] = remaining_shootouts
		changed = true
	var surviving_leisure := []
	var expired_leisure_ids := []
	for entryValue in activeLeisure:
		if !(entryValue is Dictionary):
			continue
		var entry: Dictionary = (entryValue as Dictionary).duplicate(true)
		var remaining := int(entry.get("remainingShootouts", 0)) - 1
		if remaining <= 0:
			expired_leisure_ids.append(str(entry.get("sourceId", "")))
		else:
			entry["remainingShootouts"] = remaining
			surviving_leisure.append(entry)
		changed = true
	if changed:
		activeLeisure = surviving_leisure
		if expired_meal or !expired_leisure_ids.is_empty():
			_reconcile_party_hp()
		supplyChanged.emit(getSnapshot())
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"resultId": resultId,
		"outcome": outcome,
		"changed": changed,
		"expiredMeal": expired_meal,
		"expiredLeisureIds": expired_leisure_ids,
	}


func repairWithTool(instanceId: String) -> Dictionary:
	var context_reason := _tool_context_reason()
	if context_reason != "":
		return _command_failure(context_reason)
	var party = _party()
	if party == null or !party.has_method("getInventorySnapshot"):
		return _command_failure("party_unavailable")
	var snapshot: Dictionary = _supply_inventory_snapshot(party)
	var items: Array = snapshot.get("items", [])
	var catalog = ItemCatalogScript.new()
	var tool_count := 0
	var selected := {}
	for itemValue in items:
		if !(itemValue is Dictionary):
			continue
		var item: Dictionary = itemValue
		var definition: Dictionary = catalog.getDefinition(str(item.get("definitionId", "")))
		var is_tool := str(definition.get("supplyKind", item.get("supplyKind", ""))) == "tools"
		if !is_tool or str(item.get("itemType", "")) != "supply":
			continue
		tool_count += int(item.get("quantity", 0))
		if str(item.get("instanceId", "")) == instanceId:
			selected = item
	if tool_count <= 0:
		return _command_failure("no_tools")
	if (selected as Dictionary).is_empty():
		return _command_failure("unknown_item")
	var preview: Dictionary = SupplyRulesScript.previewRepair(wagonDamageLevel, tool_count)
	if !bool(preview.get("ok", false)):
		return _command_failure(str(preview.get("reason", "repair_failed")))
	if !party.has_method("consumeSupplyStacks"):
		return _command_failure("party_unavailable")
	var consumed: Dictionary = party.consumeSupplyStacks([{ "instanceId": instanceId, "quantity": 1 }])
	if !bool(consumed.get("success", false)):
		return _command_failure(str(consumed.get("reason", "consume_failed")))
	var from_level := wagonDamageLevel
	wagonDamageLevel = int(preview.get("toLevel", wagonDamageLevel))
	wagonChanged.emit(wagonDamageLevel)
	_reconcile_party_hp()
	supplyChanged.emit(getSnapshot())
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"fromLevel": from_level,
		"toLevel": wagonDamageLevel,
		"toolInstanceId": instanceId,
		"toolsRemaining": int(preview.get("toolsRemaining", tool_count - 1)),
	}


func _apply_kilter_damage() -> void:
	var before := wagonDamageLevel
	wagonDamageLevel = clampi(wagonDamageLevel + SupplyBalanceScript.EMPTY_KILTER_DAMAGE, 0, SupplyBalanceScript.WAGON_MAX_LEVEL)
	if wagonDamageLevel != before:
		wagonChanged.emit(wagonDamageLevel)
		_reconcile_party_hp()


func _advance_meal_tiles(tiles: float) -> bool:
	if activeMeal.is_empty():
		return false
	var remaining := float(activeMeal.get("remainingTiles", 0.0)) - tiles
	if remaining <= 0.0:
		activeMeal = {}
		_reconcile_party_hp()
		return true
	activeMeal["remainingTiles"] = remaining
	return false


func _reset_for_town() -> void:
	var had_state := wagonDamageLevel != 0 or !activeMeal.is_empty() or !activeLeisure.is_empty() or !settledTriggerIds.is_empty() or progTravelRemainder != 0.0
	_campFlowActive = false
	wagonDamageLevel = 0
	activeMeal = {}
	activeLeisure = []
	progTravelRemainder = 0.0
	settledTriggerIds = []
	_nextProgBucketByDeparture.clear()
	if had_state:
		wagonChanged.emit(0)
		_reconcile_party_hp()
		supplyChanged.emit(getSnapshot())


func _next_prog_bucket() -> int:
	if !_nextProgBucketByDeparture.has(trailDepartureId):
		_nextProgBucketByDeparture[trailDepartureId] = _compute_next_prog_bucket_for(trailDepartureId)
	return int(_nextProgBucketByDeparture.get(trailDepartureId, 0))


func _compute_next_prog_bucket_for(departureId: int) -> int:
	var prefix := "prog:%d:" % departureId
	var highest := -1
	for triggerValue in settledTriggerIds:
		var triggerId := str(triggerValue)
		if triggerId.begins_with(prefix):
			var suffix := triggerId.substr(prefix.length())
			if suffix.is_valid_int():
				highest = maxi(highest, int(suffix))
	return highest + 1


func _record_settled_prog_bucket(triggerId: String) -> void:
	var parts := triggerId.split(":")
	if parts.size() != 3 or parts[0] != "prog" or !parts[1].is_valid_int() or !parts[2].is_valid_int():
		return
	var departureId := int(parts[1])
	if !_nextProgBucketByDeparture.has(departureId):
		_nextProgBucketByDeparture[departureId] = _compute_next_prog_bucket_for(departureId)
	_nextProgBucketByDeparture[departureId] = maxi(
		int(_nextProgBucketByDeparture[departureId]),
		int(parts[2]) + 1
	)


func _is_on_trail() -> bool:
	var locations = _locations()
	if locations == null:
		return false
	if locations.has_method("isOnTrail"):
		return bool(locations.isOnTrail())
	return bool(locations.get("onTrail"))


func _is_paused_or_modal() -> bool:
	if is_inside_tree() and get_tree().paused:
		return true
	var events = _events()
	if events != null and events.has_method("isActive") and bool(events.isActive()):
		return true
	if is_inside_tree() and get_tree().root != null:
		var sceneManager = get_tree().root.get_node_or_null("SceneManager")
		if sceneManager != null and bool(sceneManager.get("transitioning")):
			return true
	return false


func _is_repair_context_allowed() -> bool:
	return _tool_context_reason() == ""


func _camp_context_reason() -> String:
	if !_is_on_trail():
		return "off_trail"
	var events = _events()
	if events != null and events.has_method("isActive") and bool(events.isActive()):
		return "modal"
	if is_inside_tree() and get_tree().root != null:
		var sceneManager = get_tree().root.get_node_or_null("SceneManager")
		if sceneManager != null:
			if bool(sceneManager.get("transitioning")):
				return "transitioning"
			var worldKey := str(sceneManager.get("currentSceneKey"))
			if worldKey == "shootout":
				return "shootout"
			if !["overworld", "location", "pregenerated_location", "wfc_location"].has(worldKey):
				return "location_required"
	return ""


func _normalize_cook_selection(selection: Array, items: Array) -> Dictionary:
	var item_by_id := {}
	var remaining_by_id := {}
	for itemValue in items:
		if !(itemValue is Dictionary):
			continue
		var item: Dictionary = itemValue
		if str(item.get("itemType", "")) != "supply":
			continue
		var instanceId := str(item.get("instanceId", ""))
		if instanceId == "":
			continue
		item_by_id[instanceId] = item
		remaining_by_id[instanceId] = int(item.get("quantity", 0))
	var requested_by_id := {}
	var preview_selection := []
	for entryValue in selection:
		if !(entryValue is Dictionary):
			return { "ok": false, "reason": "invalid_selection" }
		var entry: Dictionary = entryValue
		for keyValue in entry:
			if !["definitionId", "quantity", "instanceId"].has(str(keyValue)):
				return { "ok": false, "reason": "invalid_selection" }
		var definitionIdValue = entry.get("definitionId", null)
		if typeof(definitionIdValue) != TYPE_STRING or str(definitionIdValue).strip_edges() == "":
			return { "ok": false, "reason": "invalid_selection" }
		var definitionId := str(definitionIdValue)
		var quantityValue = entry.get("quantity", null)
		if typeof(quantityValue) != TYPE_INT or int(quantityValue) <= 0:
			return { "ok": false, "reason": "invalid_quantity" }
		var quantity := int(quantityValue)
		var definition := _catalog_definition(definitionId)
		if definition.is_empty():
			return { "ok": false, "reason": "unknown_item" }
		if str(definition.get("itemType", "")) != "supply" or str(definition.get("supplyKind", "")) != "chuck":
			return { "ok": false, "reason": "not_ingredient" }
		var requestedInstanceId := ""
		if entry.has("instanceId"):
			if typeof(entry.get("instanceId")) != TYPE_STRING:
				return { "ok": false, "reason": "invalid_selection" }
			requestedInstanceId = str(entry.get("instanceId"))
		if requestedInstanceId != "":
			if !item_by_id.has(requestedInstanceId):
				return { "ok": false, "reason": "unknown_item" }
			var item: Dictionary = item_by_id[requestedInstanceId]
			if str(item.get("definitionId", "")) != definitionId:
				return { "ok": false, "reason": "definition_mismatch" }
			if int(remaining_by_id.get(requestedInstanceId, 0)) < quantity:
				return { "ok": false, "reason": "insufficient_quantity" }
			remaining_by_id[requestedInstanceId] = int(remaining_by_id[requestedInstanceId]) - quantity
			requested_by_id[requestedInstanceId] = int(requested_by_id.get(requestedInstanceId, 0)) + quantity
		else:
			var need := quantity
			for itemValue in items:
				if need <= 0:
					break
				if !(itemValue is Dictionary):
					continue
				var item: Dictionary = itemValue
				if str(item.get("itemType", "")) != "supply" or str(item.get("definitionId", "")) != definitionId:
					continue
				var instanceId := str(item.get("instanceId", ""))
				var available := int(remaining_by_id.get(instanceId, 0))
				if available <= 0:
					continue
				var take := mini(available, need)
				remaining_by_id[instanceId] = available - take
				requested_by_id[instanceId] = int(requested_by_id.get(instanceId, 0)) + take
				need -= take
			if need > 0:
				return { "ok": false, "reason": "insufficient_quantity" }
		preview_selection.append({ "definitionId": definitionId, "quantity": quantity })
	var consume_stacks := []
	for instanceIdValue in requested_by_id:
		var instanceId := str(instanceIdValue)
		var item: Dictionary = item_by_id[instanceId]
		consume_stacks.append({
			"instanceId": instanceId,
			"definitionId": str(item.get("definitionId", "")),
			"quantity": int(requested_by_id[instanceIdValue]),
		})
	return {
		"ok": true,
		"reason": "",
		"previewSelection": preview_selection,
		"consumeStacks": consume_stacks,
	}


func _camp_failure(code: String) -> Dictionary:
	return {
		"ok": false,
		"code": code,
		"reason": code,
		"success": false,
	}


func _party_level() -> int:
	var party = _party()
	if party == null:
		return 1
	var value = party.get("level")
	return int(value) if typeof(value) == TYPE_INT and int(value) >= 1 else 1


func _carried_camp_count() -> int:
	var party = _party()
	if party == null or !party.has_method("getInventorySnapshot"):
		return 0
	var snapshot: Dictionary = _supply_inventory_snapshot(party)
	var count := 0
	for itemValue in snapshot.get("items", []):
		if !(itemValue is Dictionary):
			continue
		var item: Dictionary = itemValue
		if str(item.get("itemType", "")) != "supply":
			continue
		var definition := _catalog_definition(str(item.get("definitionId", "")))
		if str(definition.get("supplyKind", "")) == "camp":
			count += int(item.get("quantity", 0))
	return count


func _catalog_definition(definitionId: String) -> Dictionary:
	if definitionId.strip_edges().is_empty():
		return {}
	var catalog = ItemCatalogScript.new()
	return catalog.getDefinition(definitionId)


func _carried_supply_item(instanceId: String) -> Dictionary:
	if instanceId.strip_edges().is_empty():
		return {}
	var party = _party()
	if party == null or !party.has_method("getInventorySnapshot"):
		return {}
	var snapshot: Dictionary = _supply_inventory_snapshot(party)
	for itemValue in snapshot.get("items", []):
		if itemValue is Dictionary and str(itemValue.get("instanceId", "")) == instanceId:
			return (itemValue as Dictionary).duplicate(true)
	return {}


func _party_member_targets() -> Array:
	var targets := []
	var party = _party()
	if party == null or !party.has_method("getInventorySnapshot"):
		return targets
	var snapshot: Dictionary = _supply_inventory_snapshot(party)
	for memberValue in snapshot.get("members", []):
		if !(memberValue is Dictionary):
			continue
		var key := str(memberValue.get("key", ""))
		if key.is_empty():
			continue
		targets.append({ "key": key, "name": str(memberValue.get("actorName", key)) })
	return targets


func _party_member_keys() -> Array:
	var keys := []
	for targetValue in _party_member_targets():
		if targetValue is Dictionary:
			keys.append(str(targetValue.get("key", "")))
	return keys


func _party_has_member(memberKey: String) -> bool:
	return _party_member_keys().has(memberKey)


func _current_scene_key() -> String:
	if !is_inside_tree() or get_tree().root == null:
		return ""
	var sceneManager = get_tree().root.get_node_or_null("SceneManager")
	if sceneManager == null:
		return ""
	return str(sceneManager.get("currentSceneKey"))


func _leisure_context_reason() -> String:
	if !_is_on_trail():
		return "off_trail"
	var events = _events()
	if events != null and events.has_method("isActive") and bool(events.isActive()):
		return "modal"
	if is_inside_tree() and get_tree().root != null:
		var sceneManager = get_tree().root.get_node_or_null("SceneManager")
		if sceneManager != null:
			if bool(sceneManager.get("transitioning")):
				return "transitioning"
			var worldKey := str(sceneManager.get("currentSceneKey"))
			if worldKey == "shootout":
				return "shootout"
			if worldKey == "overworld":
				return "overworld"
			if !["location", "pregenerated_location", "wfc_location"].has(worldKey):
				return "location_required"
	return ""


func _tool_context_reason() -> String:
	if !_is_on_trail():
		return "off_trail"
	var events = _events()
	if events != null and events.has_method("isActive") and bool(events.isActive()):
		return "modal"
	if is_inside_tree() and get_tree().root != null:
		var sceneManager = get_tree().root.get_node_or_null("SceneManager")
		if sceneManager != null:
			if bool(sceneManager.get("transitioning")):
				return "transitioning"
			var worldKey := str(sceneManager.get("currentSceneKey"))
			if worldKey == "shootout":
				return "shootout"
			if !["overworld", "location", "pregenerated_location", "wfc_location", "vendor_room"].has(worldKey):
				return "invalid_context"
	return ""


func _leisure_effect_lines(definition: Dictionary) -> Array:
	var lines := []
	var kind := str(definition.get("supplyKind", ""))
	var activation: Dictionary = definition.get("activation", {})
	if kind == "tools":
		return ["Repairs wagon 1 level"]
	if kind == "cigarette":
		var cylinder = activation.get("cylinder", {})
		if !(cylinder is Dictionary):
			return lines
		var cylinderKind := str(cylinder.get("kind", ""))
		match cylinderKind:
			"quality_floor":
				lines.append("Every numeric Chamber has minimum %s" % _chamber_quality_name(int(cylinder.get("floor", 1))))
			"parity_shift":
				var parity := str(cylinder.get("parity", ""))
				lines.append("%s Chambers +%d" % [parity.capitalize(), int(cylinder.get("amount", 0))])
			"indexed_shift":
				var parts := []
				for shiftValue in cylinder.get("shifts", []):
					if shiftValue is Dictionary:
						var amount := int(shiftValue.get("amount", 0))
						parts.append("%s numeric Chamber %+d" % [_ordinal(int(shiftValue.get("index", 0))), amount])
				lines.append(", ".join(parts))
			"numeric_roll":
				lines.append("Each numeric Chamber rolls 0-3 once at activation")
		lines.append("Special Chambers (Reload/Jammed) are unaffected")
		return lines
	var effects = activation.get("effects", [])
	if effects is Array:
		for effectValue in effects:
			if !(effectValue is Dictionary):
				continue
			var statKey := str(effectValue.get("stat", ""))
			lines.append("+%d %s" % [int(effectValue.get("amount", 0)), _effect_stat_name(statKey)])
	return lines


func _effect_stat_name(statKey: String) -> String:
	var key := statKey
	if key.begins_with("damage.lead."):
		return "%s Lead" % key.get_slice(".", 2).capitalize()
	if key == "style":
		return "Style"
	if key == "sand":
		return "Sand"
	return key.capitalize()


func _chamber_quality_name(quality: int) -> String:
	match quality:
		0: return "Miss"
		1: return "Graze"
		2: return "Hit"
		3: return "Critical Hit"
	return "Miss"


func _ordinal(value: int) -> String:
	match value:
		1: return "First"
		2: return "Second"
		3: return "Third"
		4: return "Fourth"
		5: return "Fifth"
		6: return "Sixth"
	return str(value)


func _weapon_cylinder_length(memberKey: String) -> int:
	var party = _party()
	var member = null
	if party != null:
		var memberStore = party.get("party")
		if memberStore is Dictionary:
			member = memberStore.get(memberKey, null)
	if !(member is Dictionary):
		return 4
	var equipment = member.get("equipment", {})
	if !(equipment is Dictionary):
		return 4
	var weapon = equipment.get("weapon", {})
	if !(weapon is Dictionary):
		return 4
	var weaponData = WeaponDataScript.new()
	var magazines = weaponData.get("magazines")
	var magazine = []
	if magazines is Dictionary:
		var definitionId := str(weapon.get("definitionId", ""))
		var family := str(weapon.get("family", ""))
		if definitionId != "" and magazines.has(definitionId):
			magazine = magazines[definitionId]
		elif family != "" and magazines.has(family):
			magazine = magazines[family]
	if magazine is Array and !(magazine as Array).is_empty():
		return clampi((magazine as Array).size(), 2, 6)
	return 4


func _roll_wild_west(seedText: String, chamberCount: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(SupplyRulesScript.deterministicHash(seedText)) & 0x7FFFFFFF
	var rolls := []
	for _index in clampi(chamberCount, 2, 6):
		rolls.append(rng.randi_range(0, 3))
	return rolls


func _use_preview_failure(code: String, targets: Array = [], selectedTarget: String = "") -> Dictionary:
	return {
		"success": false,
		"reason": code,
		"targets": targets.duplicate(true),
		"selectedTarget": selectedTarget,
	}


func _leisure_failure(code: String) -> Dictionary:
	return {
		"ok": false,
		"code": code,
		"reason": code,
		"success": false,
	}


func _reconcile_party_hp() -> void:
	var party = _party()
	if party != null and party.has_method("reconcileHpToEffectiveMax"):
		party.reconcileHpToEffectiveMax()


func _command_failure(code: String, track: String = "") -> Dictionary:
	return {
		"ok": false,
		"code": code,
		"reason": code,
		"track": track,
		"triggered": false,
		"consumed": [],
		"stacks": [],
		"penalty": "",
		"feedback": [],
	}


static func auditState(state) -> Dictionary:
	if !(state is Dictionary):
		return _fail()
	var data: Dictionary = state
	if typeof(data.get("formatVersion", null)) != TYPE_INT or int(data.formatVersion) != STATE_FORMAT_VERSION:
		return _fail()
	if data.size() != STATE_KEYS.size():
		return _fail()
	for keyValue in data:
		if !STATE_KEYS.has(str(keyValue)):
			return _fail()
	if typeof(data.get("trailDepartureId", null)) != TYPE_INT or int(data.trailDepartureId) < 0:
		return _fail()
	if typeof(data.get("wagonDamageLevel", null)) != TYPE_INT or int(data.wagonDamageLevel) < 0 or int(data.wagonDamageLevel) > SupplyBalanceScript.WAGON_MAX_LEVEL:
		return _fail()
	var remainder = data.get("progTravelRemainder", null)
	if !_isFiniteNumber(remainder) or float(remainder) < 0.0 or float(remainder) >= float(SupplyBalanceScript.PROG_TILES_PER_TRIGGER):
		return _fail()
	if typeof(data.get("rollCounter", null)) != TYPE_INT or int(data.rollCounter) < 0:
		return _fail()
	if !_auditSettledTriggers(data.get("settledTriggerIds", null)):
		return _fail()
	if !_auditActiveMeal(data.get("activeMeal", null)):
		return _fail()
	if !_auditActiveLeisure(data.get("activeLeisure", null)):
		return _fail()
	return { "success": true, "reason": "" }


static func _auditSettledTriggers(value) -> bool:
	if !(value is Array):
		return false
	var seen := {}
	for entryValue in value:
		if typeof(entryValue) != TYPE_STRING:
			return false
		var triggerId := str(entryValue).strip_edges()
		if triggerId.is_empty() or seen.has(triggerId):
			return false
		seen[triggerId] = true
	return true


static func _auditActiveMeal(value) -> bool:
	if !(value is Dictionary):
		return false
	var meal: Dictionary = value
	if meal.is_empty():
		return true
	if meal.size() != ACTIVE_MEAL_KEYS.size():
		return false
	for keyValue in meal:
		if !ACTIVE_MEAL_KEYS.has(str(keyValue)):
			return false
	if typeof(meal.get("sourceId", null)) != TYPE_STRING or str(meal.sourceId).strip_edges().is_empty():
		return false
	if typeof(meal.get("definitionId", null)) != TYPE_STRING or str(meal.definitionId).strip_edges().is_empty():
		return false
	if typeof(meal.get("partyLevel", null)) != TYPE_INT or int(meal.partyLevel) < 1:
		return false
	var catalog := ItemCatalogScript.new()
	var mealDefinition := catalog.getDefinition(str(meal.definitionId))
	if mealDefinition.is_empty() or str(mealDefinition.get("supplyKind", "")) != "camp":
		return false
	if !_auditMealEffects(meal.get("effects", null), int(meal.partyLevel)):
		return false
	var memberKeys = meal.get("targetMemberKeys", null)
	if !(memberKeys is Array) or (memberKeys as Array).is_empty():
		return false
	var seenMembers := {}
	for memberValue in memberKeys:
		if typeof(memberValue) != TYPE_STRING or str(memberValue).strip_edges().is_empty() or seenMembers.has(str(memberValue)):
			return false
		seenMembers[str(memberValue)] = true
	var tiles = meal.get("remainingTiles", null)
	if !_isFiniteNumber(tiles) or float(tiles) <= 0.0 or float(tiles) > float(SupplyBalanceScript.MEAL_TILE_DURATION):
		return false
	var shootouts = meal.get("remainingShootouts", null)
	if typeof(shootouts) != TYPE_INT or int(shootouts) <= 0 or int(shootouts) > SupplyBalanceScript.MEAL_SHOOTOUT_DURATION:
		return false
	return true


static func _auditMealEffects(value, partyLevel: int = 1) -> bool:
	if !(value is Dictionary):
		return false
	var caps: Dictionary = SupplyBalanceScript.mealCapsForLevel(partyLevel)
	for keyValue in value:
		var statKey := str(keyValue)
		if !SupplyBalanceScript.MEAL_STAT_KEYS.has(statKey):
			return false
		var amount = value[keyValue]
		if !_isFiniteNumber(amount) or float(amount) < 0.0:
			return false
		if SupplyBalanceScript.RESISTANCE_STATS.has(statKey):
			if typeof(amount) != TYPE_FLOAT and typeof(amount) != TYPE_INT:
				return false
			var normalizedCap := float(caps.get(statKey, 0)) / 100.0
			if float(amount) > normalizedCap + 0.000001:
				return false
		elif typeof(amount) != TYPE_INT:
			return false
		elif int(amount) > int(caps.get(statKey, 0)):
			return false
	return true


static func _auditActiveLeisure(value) -> bool:
	if !(value is Array):
		return false
	var catalog := ItemCatalogScript.new()
	var seenSources := {}
	var seenTargets := {}
	for entryValue in value:
		if !(entryValue is Dictionary):
			return false
		var entry: Dictionary = entryValue
		if entry.size() != ACTIVE_LEISURE_KEYS.size():
			return false
		for keyValue in entry:
			if !ACTIVE_LEISURE_KEYS.has(str(keyValue)):
				return false
		var sourceId := str(entry.get("sourceId", ""))
		var instanceId := str(entry.get("instanceId", ""))
		var definitionId := str(entry.get("definitionId", ""))
		if sourceId.strip_edges().is_empty() or instanceId.strip_edges().is_empty() or seenSources.has(sourceId):
			return false
		seenSources[sourceId] = true
		var definition: Dictionary = catalog.getDefinition(definitionId)
		if definition.is_empty() or str(definition.get("itemType", "")) != "supply":
			return false
		var kind := str(definition.get("supplyKind", ""))
		if !["drink", "cigarette", "girlie"].has(kind):
			return false
		var activation: Dictionary = definition.get("activation", {})
		var expectedScope := str(activation.get("targetScope", ""))
		var scope := str(entry.get("targetScope", ""))
		if scope != expectedScope or scope.is_empty():
			return false
		var member := str(entry.get("member", ""))
		if scope == "member":
			if member.strip_edges().is_empty():
				return false
		elif member != "":
			return false
		var targetKey := "%s|%s|%s" % [definitionId, scope, member]
		if seenTargets.has(targetKey):
			return false
		seenTargets[targetKey] = true
		if !_auditLeisureEffects(entry.get("effects", null), kind, definition):
			return false
		var cylinder = entry.get("cylinder", null)
		if !(cylinder is Dictionary):
			return false
		var cylinderResult = entry.get("cylinderResult", null)
		if !(cylinderResult is Dictionary):
			return false
		if kind == "cigarette":
			var expectedCylinder: Dictionary = activation.get("cylinder", {})
			if (cylinder as Dictionary) != expectedCylinder:
				return false
			if str(expectedCylinder.get("kind", "")) == "numeric_roll":
				var rolls = (cylinderResult as Dictionary).get("rolls", null)
				if !(rolls is Array) or (rolls as Array).size() < 2 or (rolls as Array).size() > 6:
					return false
				for rollValue in rolls:
					if typeof(rollValue) != TYPE_INT or int(rollValue) < 0 or int(rollValue) > 3:
						return false
			elif !(cylinderResult as Dictionary).is_empty():
				return false
		elif !(cylinder as Dictionary).is_empty() or !(cylinderResult as Dictionary).is_empty():
			return false
		var shootouts = entry.get("remainingShootouts", null)
		var maxShootouts := int(activation.get("shootouts", SupplyBalanceScript.LEISURE_SHOOTOUT_DURATION))
		if typeof(shootouts) != TYPE_INT or int(shootouts) <= 0 or int(shootouts) > maxShootouts:
			return false
	return true


static func _auditLeisureEffects(value, kind: String, definition: Dictionary = {}) -> bool:
	if !(value is Dictionary):
		return false
	var effects: Dictionary = value
	if kind == "cigarette":
		return effects.is_empty()
	var activation: Dictionary = definition.get("activation", {}) if definition.get("activation", {}) is Dictionary else {}
	var expected := {}
	var effectList = activation.get("effects", [])
	if effectList is Array:
		for effectValue in effectList:
			if effectValue is Dictionary:
				expected[str(effectValue.get("stat", ""))] = int(effectValue.get("amount", 0))
	return effects == expected


static func _isFiniteNumber(value) -> bool:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return false
	return is_finite(float(value))


static func _fail() -> Dictionary:
	return { "success": false, "reason": "invalid_state" }
