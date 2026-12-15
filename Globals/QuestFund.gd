extends Node

## Dedicated quest-fund owner (Docs/System Design/Iterative/Bank Robbery Implementation
## Plan.md). A quest fund is not Party money: it is raised only from that quest's
## own trail/minigame loot, it cannot be spent through vendors, and it is saved
## and reset with the session. Quests author the target
## (QuestDefinition.fund_target); this service owns only balances and their
## save snapshot.

signal fundChanged(questId: String)

## Save snapshot format for exportState()/importState().
const STATE_FORMAT_VERSION := 1

## Test/headless seam: an injected Locations service. Null resolves the autoload.
var locationsProvider: Node = null

## quest_id -> fund units. Balances are never negative.
var _funds: Dictionary = {}


## Current balance of one quest fund, or 0 when the quest has no fund yet.
func getFund(questId: String) -> int:
	return int(_funds.get(questId, 0))


## Defensive copy of every balance, for debug/Journal projections.
func getFunds() -> Dictionary:
	return _funds.duplicate(true)


## Adds trail/herb loot to a quest fund. The fund is a reward producer, so an
## Off-Trail call is rejected instead of paid. `amount` is a positive loot unit
## count; the first pass converts one loot unit to one fund unit. `sourceId`
## records which minigame or content produced the units.
func addFromTrailLoot(questId: String, amount: int, sourceId: String) -> Dictionary:
	if !questId.is_valid_identifier():
		return _failure("invalid_quest")
	if amount <= 0:
		return _failure("invalid_amount")
	if sourceId.strip_edges().is_empty():
		return _failure("invalid_source")
	var locations := _resolveLocations()
	if locations == null or !locations.has_method("canGrantLoot"):
		return _failure("locations_unavailable")
	if !bool(locations.canGrantLoot()):
		return _failure("off_trail")
	_funds[questId] = getFund(questId) + amount
	fundChanged.emit(questId)
	return {
		"success": true,
		"reason": "",
		"questId": questId,
		"amount": amount,
		"sourceId": sourceId,
		"fund": getFund(questId),
	}


## Debug-only balance override (Docs/System Design/Iterative/Debug Quest State.md).
## Production has no writer other than trail loot and spending; milestones need
## an exact balance without faking a Trail history.
func debugSetFund(questId: String, amount: int) -> Dictionary:
	if !OS.is_debug_build():
		return _failure("disabled")
	if !questId.is_valid_identifier():
		return _failure("invalid_quest")
	if amount < 0:
		return _failure("invalid_amount")
	_funds[questId] = amount
	fundChanged.emit(questId)
	return { "success": true, "reason": "", "questId": questId, "fund": amount }


## Spends fund units for one quest. Spending is not a payout, so it is allowed
## Off Trail; it fails closed when the balance is insufficient.
func spend(questId: String, amount: int) -> Dictionary:
	if !questId.is_valid_identifier():
		return _failure("invalid_quest")
	if amount <= 0:
		return _failure("invalid_amount")
	if getFund(questId) < amount:
		return _failure("insufficient_fund")
	_funds[questId] = getFund(questId) - amount
	fundChanged.emit(questId)
	return { "success": true, "reason": "", "questId": questId, "amount": amount, "fund": getFund(questId) }


## Versioned snapshot: quest id -> non-negative balance. Sorted keys keep the
## serialized payload stable across saves.
func exportState() -> Dictionary:
	var funds := {}
	var questIds: Array = _funds.keys()
	questIds.sort()
	for questIdValue in questIds:
		var questId := str(questIdValue)
		var amount := int(_funds[questIdValue])
		if amount < 0:
			push_warning("QuestFund: skipped negative balance for '%s'." % questId)
			continue
		funds[questId] = amount
	return { "formatVersion": STATE_FORMAT_VERSION, "funds": funds }


## Validates the whole payload before committing; a rejected import leaves live
## balances untouched. Quest ids must be identifiers and balances non-negative
## integers, so a malformed file cannot invent a negative fund.
func importState(state) -> Dictionary:
	if !(state is Dictionary):
		return _failure("invalid_state")
	if !_hasOnlyKeys(state, ["formatVersion", "funds"]):
		return _failure("invalid_state")
	if typeof(state.get("formatVersion", null)) != TYPE_INT or int(state.formatVersion) != STATE_FORMAT_VERSION:
		return _failure("invalid_state")
	var fundsValue = state.get("funds", null)
	if !(fundsValue is Dictionary):
		return _failure("invalid_state")
	var validated := {}
	for questIdValue in fundsValue:
		if typeof(questIdValue) != TYPE_STRING:
			return _failure("invalid_state")
		var questId := str(questIdValue)
		if !questId.is_valid_identifier():
			return _failure("invalid_state")
		var amountValue = fundsValue[questIdValue]
		if typeof(amountValue) != TYPE_INT or int(amountValue) < 0:
			return _failure("invalid_state")
		validated[questId] = int(amountValue)

	var previous: Array = _funds.keys()
	_funds = validated
	for questIdValue in previous:
		if !validated.has(str(questIdValue)):
			fundChanged.emit(str(questIdValue))
	for questIdValue in validated:
		fundChanged.emit(str(questIdValue))
	return { "success": true, "reason": "" }


## New Game clears every quest fund.
func resetForNewGame() -> void:
	var cleared: Array = _funds.keys()
	_funds = {}
	for questIdValue in cleared:
		fundChanged.emit(str(questIdValue))


func _resolveLocations() -> Node:
	if locationsProvider != null:
		return locationsProvider
	if !is_inside_tree():
		return null
	return get_tree().root.get_node_or_null("Locations")


func _hasOnlyKeys(entry: Dictionary, allowedKeys: Array) -> bool:
	for keyValue in entry:
		if !allowedKeys.has(str(keyValue)):
			return false
	return true


func _failure(reason: String) -> Dictionary:
	return { "success": false, "reason": reason }
