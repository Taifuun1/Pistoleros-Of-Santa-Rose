extends Node

## Active Trail expedition owner (Docs/System Design/Bank Robbery Implementation
## Plan.md, herb trail loop). An expedition is the trail-scoped world state for a
## quest fund: its deterministic seed, the generated Location ids it seeded, the
## visited/cleared flags and the pending Trail Return loot. All of it exists only
## while the Trail is active, is saved with the session and is discarded when the
## Trail ends, so a new expedition can never reuse a cleared Location.

signal expeditionChanged

## Save snapshot format for exportState()/importState().
const STATE_FORMAT_VERSION := 1
## Save-safety bound on one expedition's generated Location ids.
const MAX_LOCATION_IDS := 8

## Test/headless seams. Null resolves the autoloads by name.
var locationsProvider: Node = null
var fundProvider: Node = null
var partyProvider: Node = null

## null while no expedition is active, otherwise:
## { quest_id, return_town_id, seed, location_ids, visited, cleared, loot }.
var _expedition = null
var _boundLocations: Node = null


func _ready() -> void:
	bindLocations(_resolveLocations())


func _exit_tree() -> void:
	bindLocations(null)


## Connects the authoritative Trail lifecycle so ending the Trail discards the
## expedition. Returns false when the provider cannot report Trail state.
func bindLocations(provider: Node) -> bool:
	if provider == _boundLocations:
		return provider != null
	if _boundLocations != null and is_instance_valid(_boundLocations) and _boundLocations.has_signal("trailStateChanged"):
		var oldCallback := Callable(self, "_onTrailStateChanged")
		if _boundLocations.is_connected("trailStateChanged", oldCallback):
			_boundLocations.disconnect("trailStateChanged", oldCallback)
	_boundLocations = provider
	if provider == null or !provider.has_signal("trailStateChanged"):
		return false
	var callback := Callable(self, "_onTrailStateChanged")
	if !provider.is_connected("trailStateChanged", callback):
		provider.connect("trailStateChanged", callback)
	return true



## Seeds one expedition for a quest fund. Only a Town departure can start it, the
## generated ids must be unique and the quest already owns the fund. The return
## Town is the last Town entered, so the Trail Return trigger can recognize its
## own return.
## param: Array[String]
func startExpedition(questId: String, seedValue: int, locationIds: Array) -> Dictionary:
	if !questId.is_valid_identifier():
		return _failure("invalid_quest")
	if seedValue < 0:
		return _failure("invalid_seed")
	var ids := _normalizedIds(locationIds)
	if ids.is_empty() or ids.size() != locationIds.size() or ids.size() > MAX_LOCATION_IDS:
		return _failure("invalid_locations")
	if _expedition != null:
		return _failure("already_active")
	if !_trailActive():
		return _failure("off_trail")
	_expedition = {
		"quest_id": questId,
		"return_town_id": _lastTownId(),
		"seed": seedValue,
		"location_ids": ids,
		"visited": [],
		"cleared": [],
		"loot": [],
	}
	expeditionChanged.emit()
	return { "success": true, "reason": "", "expedition": getExpedition() }


func hasExpedition() -> bool:
	return _expedition != null


## Defensive copy of the active expedition, or {} when there is none.
func getExpedition() -> Dictionary:
	return (_expedition as Dictionary).duplicate(true) if _expedition != null else {}


## Deterministic seed of the active expedition, or -1 when there is none.
func getExpeditionSeed() -> int:
	return int(_expedition.get("seed", -1)) if _expedition != null else -1


## The Town the expedition departed from and returns to, or "" when inactive.
func getReturnTownId() -> String:
	return str(_expedition.get("return_town_id", "")) if _expedition != null else ""


## param: Array[String]
func getExpeditionLocationIds() -> Array[String]:
	var ids: Array[String] = []
	if _expedition == null:
		return ids
	for idValue in _expedition.get("location_ids", []):
		ids.append(str(idValue))
	return ids


func hasLocation(locationId: String) -> bool:
	return _expedition != null and (_expedition.get("location_ids", []) as Array).has(locationId.strip_edges())


## Records one generated Location as entered. Idempotent.
func markLocationVisited(locationId: String) -> Dictionary:
	var id := locationId.strip_edges()
	var check := _locationCheck(id)
	if !bool(check.get("success", false)):
		return check
	var visited: Array = _expedition.visited
	if visited.has(id):
		return { "success": true, "reason": "", "changed": false }
	visited.append(id)
	expeditionChanged.emit()
	return { "success": true, "reason": "", "changed": true }


## Records one generated Location as fully explored. A cleared Location is always
## visited too. Idempotent.
func markLocationCleared(locationId: String) -> Dictionary:
	var id := locationId.strip_edges()
	var check := _locationCheck(id)
	if !bool(check.get("success", false)):
		return check
	var changed := false
	var visited: Array = _expedition.visited
	if !visited.has(id):
		visited.append(id)
		changed = true
	var cleared: Array = _expedition.cleared
	if !cleared.has(id):
		cleared.append(id)
		changed = true
	if changed:
		expeditionChanged.emit()
	return { "success": true, "reason": "", "changed": changed }


func isLocationVisited(locationId: String) -> bool:
	return _expedition != null and (_expedition.get("visited", []) as Array).has(locationId.strip_edges())


func isLocationCleared(locationId: String) -> bool:
	return _expedition != null and (_expedition.get("cleared", []) as Array).has(locationId.strip_edges())


## Queues one loot unit count for the Trail Return. `questId` is the expedition's
## quest for quest-specific loot, or "" for normal loot that stays Party money.
## The Trail gate blocks payouts recorded Off Trail.
func recordLoot(questId: String, amount: int, sourceId: String) -> Dictionary:
	if _expedition == null:
		return _failure("no_expedition")
	if !questId.is_empty() and !questId.is_valid_identifier():
		return _failure("invalid_quest")
	if !questId.is_empty() and questId != str(_expedition.get("quest_id", "")):
		return _failure("wrong_quest")
	if amount <= 0:
		return _failure("invalid_amount")
	if sourceId.strip_edges().is_empty():
		return _failure("invalid_source")
	if !_trailGateOpen():
		return _failure("off_trail")
	(_expedition.loot as Array).append({
		"quest_id": questId,
		"amount": amount,
		"source_id": sourceId.strip_edges(),
	})
	expeditionChanged.emit()
	return {
		"success": true,
		"reason": "",
		"quest_id": questId,
		"amount": amount,
		"total": getPendingLootTotal(questId),
	}


## Defensive copy of the pending Trail Return loot, in recording order.
func getPendingLoot() -> Array[Dictionary]:
	var loot: Array[Dictionary] = []
	if _expedition == null:
		return loot
	for entryValue in _expedition.get("loot", []):
		loot.append((entryValue as Dictionary).duplicate(true))
	return loot


## True when the active expedition has loot waiting for the Trail Return screen.
func hasPendingLoot() -> bool:
	if _expedition == null:
		return false
	return !(_expedition.get("loot", []) as Array).is_empty()


## Pending loot units for one bucket: the expedition quest id, or "" for Party
## loot.
func getPendingLootTotal(questId: String) -> int:
	var total := 0
	if _expedition == null:
		return total
	for entryValue in _expedition.get("loot", []):
		var entry: Dictionary = entryValue
		if str(entry.get("quest_id", "")) == questId:
			total += int(entry.get("amount", 0))
	return total




## Confirms the Trail Return exactly once: quest-tagged loot converts to that
## quest's fund, untagged loot becomes Party money, and the expedition ends. The
## conversion runs while the Trail gate is open, so a payout recorded Off Trail
## cannot exist and one confirmed return cannot be reopened as a second payout.
## `options.townId`, when given, must be the expedition's return Town.
func confirmTrailReturn(options := {}) -> Dictionary:
	var opts: Dictionary = options if options is Dictionary else {}
	if _expedition == null:
		return _failure("no_expedition")
	# The same Trail reward gate as every other payout: a conversion only runs
	# while the Trail allows loot, so recorded units cannot be paid out later.
	var locations := _resolveLocations()
	if locations == null or !locations.has_method("canGrantLoot") or !bool(locations.canGrantLoot()):
		return _failure("off_trail")
	var townId := str(opts.get("townId", "")).strip_edges()
	var returnTownId := getReturnTownId()
	if !townId.is_empty() and !returnTownId.is_empty() and townId != returnTownId:
		return _failure("wrong_town")
	var loot := getPendingLoot()
	if loot.is_empty():
		return _failure("no_loot")

	var questTotals := {}
	var partyTotal := 0
	for entry in loot:
		var entryQuestId := str(entry.get("quest_id", ""))
		if entryQuestId.is_empty():
			partyTotal += int(entry.get("amount", 0))
		else:
			questTotals[entryQuestId] = int(questTotals.get(entryQuestId, 0)) + int(entry.get("amount", 0))

	var party := _resolveParty()
	var fund := _resolveFund()
	if partyTotal > 0 and (party == null or !party.has_method("applyLoot")):
		return _failure("party_unavailable")
	if !questTotals.is_empty() and (fund == null or !fund.has_method("addFromTrailLoot")):
		return _failure("fund_unavailable")

	var fundedQuestIds: Array = questTotals.keys()
	fundedQuestIds.sort()
	var appliedFunds := {}
	for questIdValue in fundedQuestIds:
		var questId := str(questIdValue)
		var amount := int(questTotals[questId])
		var added: Dictionary = fund.addFromTrailLoot(questId, amount, "trail_return")
		if !bool(added.get("success", false)):
			_rollbackFunds(fund, appliedFunds)
			return _failure(str(added.get("reason", "fund_rejected")))
		appliedFunds[questId] = amount

	var partyResult := { "success": true, "reason": "" }
	if partyTotal > 0:
		var applied = party.applyLoot({ "money": partyTotal })
		if applied is Dictionary:
			partyResult = applied
		if !bool(partyResult.get("success", true)):
			_rollbackFunds(fund, appliedFunds)
			return _failure(str(partyResult.get("reason", "party_rejected")))

	var expeditionQuestId := str(_expedition.get("quest_id", ""))
	_expedition = null
	expeditionChanged.emit()
	return {
		"success": true,
		"reason": "",
		"quest_id": expeditionQuestId,
		"return_town_id": returnTownId,
		"funds": appliedFunds,
		"party_money": partyTotal,
		"loot": loot,
	}


## Ends the active expedition and discards its ids, flags and pending loot. The
## Trail lifecycle calls this when the Trail ends; it is also the New Game path.
func finishExpedition(reason := "") -> Dictionary:
	if _expedition == null:
		return _failure("no_expedition")
	var discarded: Dictionary = _expedition.duplicate(true)
	_expedition = null
	expeditionChanged.emit()
	return { "success": true, "reason": reason, "discarded": discarded }


## Versioned snapshot of the single active expedition.
func exportState() -> Dictionary:
	return {
		"formatVersion": STATE_FORMAT_VERSION,
		"expedition": (_expedition as Dictionary).duplicate(true) if _expedition != null else null,
	}


## Validates the whole payload before committing; a rejected import leaves the
## live expedition untouched. The Trail/expedition coherence check lives in the
## save service audit, because this domain must stay importable on its own.
func importState(state) -> Dictionary:
	if !(state is Dictionary):
		return _failure("invalid_state")
	if !_hasOnlyKeys(state, ["formatVersion", "expedition"]):
		return _failure("invalid_state")
	if typeof(state.get("formatVersion", null)) != TYPE_INT or int(state.formatVersion) != STATE_FORMAT_VERSION:
		return _failure("invalid_state")
	if !state.has("expedition"):
		return _failure("invalid_state")
	var value = state.get("expedition")
	var validated = null
	if value != null:
		validated = _validatedExpedition(value)
		if validated.is_empty():
			return _failure("invalid_state")
	_expedition = validated
	expeditionChanged.emit()
	return { "success": true, "reason": "" }


## New Game clears the expedition without a payout.
func resetForNewGame() -> void:
	if _expedition == null:
		return
	_expedition = null
	expeditionChanged.emit()




func _onTrailStateChanged(onTrail: bool) -> void:
	if !onTrail:
		finishExpedition("trail_ended")


func _locationCheck(locationId: String) -> Dictionary:
	if _expedition == null:
		return _failure("no_expedition")
	if locationId.is_empty() or !hasLocation(locationId):
		return _failure("unknown_location")
	return { "success": true, "reason": "", "changed": false }


func _rollbackFunds(fund: Node, applied: Dictionary) -> void:
	if fund == null or !fund.has_method("spend"):
		return
	for questIdValue in applied:
		fund.spend(str(questIdValue), int(applied[questIdValue]))


## Normalizes generated ids: trimmed, non-empty, duplicate-free, in authored
## order. A caller that passed duplicates or blanks sees a shorter array and is
## rejected by startExpedition().
## param: Array[String]
func _normalizedIds(locationIds: Array) -> Array[String]:
	var ids: Array[String] = []
	if !(locationIds is Array):
		return ids
	for idValue in locationIds:
		var id := str(idValue).strip_edges()
		if id.is_empty() or ids.has(id):
			continue
		ids.append(id)
	return ids


func _validatedExpedition(value) -> Dictionary:
	if !(value is Dictionary):
		return {}
	var entry: Dictionary = value
	if !_hasOnlyKeys(entry, ["quest_id", "return_town_id", "seed", "location_ids", "visited", "cleared", "loot"]):
		return {}
	var questId := str(entry.get("quest_id", ""))
	if !questId.is_valid_identifier():
		return {}
	var returnTownId = entry.get("return_town_id", null)
	if typeof(returnTownId) != TYPE_STRING or str(returnTownId).strip_edges().is_empty():
		return {}
	if typeof(entry.get("seed", null)) != TYPE_INT or int(entry.seed) < 0:
		return {}
	var idsValue = entry.get("location_ids", null)
	if !(idsValue is Array) or (idsValue as Array).is_empty() or (idsValue as Array).size() > MAX_LOCATION_IDS:
		return {}
	var ids: Array[String] = []
	for idValue in idsValue:
		if typeof(idValue) != TYPE_STRING:
			return {}
		var id := str(idValue)
		if id.strip_edges().is_empty() or ids.has(id):
			return {}
		ids.append(id)
	var visited = _validatedSubset(entry.get("visited", null), ids)
	if visited == null:
		return {}
	var cleared = _validatedSubset(entry.get("cleared", null), ids)
	if cleared == null:
		return {}
	for clearedId in cleared:
		if !(visited as Array).has(clearedId):
			return {}
	var lootValue = entry.get("loot", null)
	if !(lootValue is Array):
		return {}
	var loot := []
	for lootEntryValue in lootValue:
		if !(lootEntryValue is Dictionary):
			return {}
		var lootEntry: Dictionary = lootEntryValue
		if !_hasOnlyKeys(lootEntry, ["quest_id", "amount", "source_id"]):
			return {}
		var lootQuestId := str(lootEntry.get("quest_id", ""))
		if !lootQuestId.is_empty() and (!lootQuestId.is_valid_identifier() or lootQuestId != questId):
			return {}
		if typeof(lootEntry.get("amount", null)) != TYPE_INT or int(lootEntry.amount) <= 0:
			return {}
		var sourceId = lootEntry.get("source_id", null)
		if typeof(sourceId) != TYPE_STRING or str(sourceId).strip_edges().is_empty():
			return {}
		loot.append({ "quest_id": lootQuestId, "amount": int(lootEntry.amount), "source_id": str(sourceId) })
	return {
		"quest_id": questId,
		"return_town_id": str(returnTownId),
		"seed": int(entry.seed),
		"location_ids": ids,
		"visited": visited,
		"cleared": cleared,
		"loot": loot,
	}


## Unique subset of the authored ids, or null when the value is malformed.
func _validatedSubset(value, ids: Array[String]):
	if !(value is Array):
		return null
	var subset: Array[String] = []
	for idValue in value:
		if typeof(idValue) != TYPE_STRING:
			return null
		var id := str(idValue)
		if !ids.has(id) or subset.has(id):
			return null
		subset.append(id)
	return subset


func _resolveLocations() -> Node:
	if locationsProvider != null:
		return locationsProvider
	if !is_inside_tree():
		return null
	return get_tree().root.get_node_or_null("Locations")


func _resolveFund() -> Node:
	if fundProvider != null:
		return fundProvider
	if !is_inside_tree():
		return null
	return get_tree().root.get_node_or_null("QuestFund")


func _resolveParty() -> Node:
	if partyProvider != null:
		return partyProvider
	if !is_inside_tree():
		return null
	return get_tree().root.get_node_or_null("Party")


func _trailActive() -> bool:
	var locations := _resolveLocations()
	return locations != null and locations.has_method("isOnTrail") and bool(locations.isOnTrail())


func _trailGateOpen() -> bool:
	var locations := _resolveLocations()
	return locations != null and locations.has_method("canGrantLoot") and bool(locations.canGrantLoot())


func _lastTownId() -> String:
	var locations := _resolveLocations()
	if locations != null and locations.has_method("getLastTownId"):
		return str(locations.getLastTownId())
	return ""


func _hasOnlyKeys(entry: Dictionary, allowedKeys: Array) -> bool:
	for keyValue in entry:
		if !allowedKeys.has(str(keyValue)):
			return false
	return true


func _failure(reason: String) -> Dictionary:
	return { "success": false, "reason": reason }
