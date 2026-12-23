extends Node

## Active Trail expedition owner (Docs/System Design/Iterative/Bank Robbery Implementation
## Plan.md, Clearwater Grove expedition loop). An expedition is the trail-scoped world state for a
## quest fund: its deterministic seed, the generated Location ids it seeded, the
## visited/cleared flags and the pending Trail Return loot. All of it exists only
## while the Trail is active, is saved with the session and is discarded when the
## Trail ends, so a new expedition can never reuse a cleared Location.

signal expeditionChanged

const HerbDataScript = preload("res://Data/Herbs/HerbData.gd")
const LayoutGenerationScript = preload("res://Location/Location Generation/LocationMapLayoutGeneration.gd")
const HERB_RESULT_KEYS := [
	"sourceId", "sessionId", "herbId", "questId",
	"quality", "quantity", "resultSeed",
]

## Save snapshot format for exportState()/importState(). Version 2 adds saved
## generated Location descriptors (runtime id, definition/input-set identity,
## session id, Overworld anchor, scene path) and their session snapshots.
const STATE_FORMAT_VERSION := 2
## Save-safety bound on one expedition's generated Location ids.
const MAX_LOCATION_IDS := 8
const DESCRIPTOR_KEYS := [
	"location_id", "definition_id", "input_set_id", "session_id",
	"anchor_chunk", "anchor_tile", "scene_path",
]

## Test/headless seams. Null resolves the autoloads by name.
var locationsProvider: Node = null
var fundProvider: Node = null
var partyProvider: Node = null
var questsProvider: Node = null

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
##
## @param entries descriptor Dictionaries (production) or plain String ids
## (legacy/domain-only). Descriptors carry the generated definition/input-set
## identity, the owning session id and the Overworld anchor; their sessions are
## created here from the expedition seed and belong exclusively to this domain.
func startExpedition(questId: String, seedValue: int, entries: Array) -> Dictionary:
	if !questId.is_valid_identifier():
		return _failure("invalid_quest")
	if seedValue < 0:
		return _failure("invalid_seed")
	var parsed := _parseEntries(entries, seedValue)
	if !bool(parsed.get("success", false)):
		return _failure(str(parsed.get("reason", "invalid_locations")))
	if (parsed.ids as Array).is_empty():
		return _failure("invalid_locations")
	if _expedition != null:
		return _failure("already_active")
	if !_trailActive():
		return _failure("off_trail")
	var descriptors: Array = parsed.descriptors
	var sessions: Dictionary = parsed.sessions
	_expedition = {
		"quest_id": questId,
		"return_town_id": _lastTownId(),
		"seed": seedValue,
		"location_ids": parsed.ids,
		"locations": descriptors,
		"sessions": sessions,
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


## Defensive copy of the saved generated Location descriptors, in authored order.
func getLocationDescriptors() -> Array:
	if _expedition == null:
		return []
	return (_expedition.get("locations", []) as Array).duplicate(true)


## The saved descriptor for one runtime Location id, or {}.
func getLocationDescriptor(locationId: String) -> Dictionary:
	var id := locationId.strip_edges()
	if _expedition == null or id.is_empty():
		return {}
	for value in _expedition.get("locations", []):
		if str((value as Dictionary).get("location_id", "")) == id:
			return (value as Dictionary).duplicate(true)
	return {}


## The expedition-owned generated session for one runtime Location id, or null.
func getSession(locationId: String):
	if _expedition == null:
		return null
	return (_expedition.get("sessions", {}) as Dictionary).get(locationId.strip_edges(), null)


## Resume metadata for Locations.captureResumeCheckpoint: the expedition-owned
## session id and the chunk the player is standing in. Empty when unavailable.
func getResumeMetadata(locationId: String) -> Dictionary:
	var session = getSession(locationId)
	if session == null:
		return {}
	return {
		"sessionId": session.instanceId,
		"currentChunk": session.currentChunk,
		"definitionId": session.definitionId,
		"inputSetId": session.inputSetId,
	}


func getExpeditionQuestId() -> String:
	return str(_expedition.get("quest_id", "")) if _expedition != null else ""


## One synchronous, idempotent harvest command: either the complete generated
## source is validated, depleted and queued, or nothing changes. A repeated
## result for an already-harvested source pays nothing.
func commitHerbHarvest(locationId: String, result: Dictionary) -> Dictionary:
	var id := locationId.strip_edges()
	if _expedition == null:
		return _failure("no_expedition")
	if !hasLocation(id):
		return _failure("unknown_location")
	var session = getSession(id)
	if session == null:
		return _failure("no_session")
	if !_trailGateOpen():
		return _failure("off_trail")
	var validated := _validatedHerbResult(session, result)
	if !bool(validated.get("success", false)):
		return _failure(str(validated.get("reason", "invalid_result")))
	var source := str(validated.source)
	if session.isHarvested(source):
		return { "success": false, "reason": "already_harvested" }
	if !session.markHarvested(source):
		return { "success": false, "reason": "already_harvested" }
	var quality := int(validated.quality)
	var quantity := int(validated.quantity)
	(_expedition.loot as Array).append({
		"quest_id": str(validated.quest_id),
		"definition_id": str(validated.herb_id),
		"amount": quantity,
		"source_id": source,
	})
	expeditionChanged.emit()
	return {
		"success": true,
		"reason": "",
		"quest_id": str(validated.quest_id),
		"herb_id": str(validated.herb_id),
		"quality": quality,
		"quantity": quantity,
		"amount": quantity,
		"total": getPendingLootTotal(str(validated.quest_id)),
	}


func _validatedHerbResult(session, result: Dictionary) -> Dictionary:
	if !_hasOnlyKeys(result, HERB_RESULT_KEYS):
		return _failure("invalid_result")
	var sourceValue = result.get("sourceId", null)
	var sessionValue = result.get("sessionId", null)
	var herbValue = result.get("herbId", null)
	var questValue = result.get("questId", null)
	if typeof(sourceValue) != TYPE_STRING or typeof(sessionValue) != TYPE_STRING \
			or typeof(herbValue) != TYPE_STRING or typeof(questValue) != TYPE_STRING:
		return _failure("invalid_result")
	var source := str(sourceValue).strip_edges()
	var resultSession := str(sessionValue).strip_edges()
	var herbId := str(herbValue).strip_edges()
	var questId := str(questValue).strip_edges()
	if source.is_empty():
		return _failure("invalid_source")
	if resultSession != str(session.instanceId):
		return _failure("wrong_session")
	if questId != str(_expedition.get("quest_id", "")) or !questId.is_valid_identifier():
		return _failure("wrong_quest")
	var sourceParts := source.split("|", false)
	if sourceParts.size() != 3 or str(sourceParts[0]) != str(session.instanceId):
		return _failure("invalid_source")
	var sourceChunk = GeneratedLocationSession.parseCell(str(sourceParts[1]))
	var sourceTile = GeneratedLocationSession.parseCell(str(sourceParts[2]))
	if sourceChunk == null or sourceTile == null:
		return _failure("invalid_source")
	var entry: Dictionary = session.findInteractable(source)
	if entry.is_empty():
		return _failure("unknown_source")
	if entry.get("chunk", null) != sourceChunk or entry.get("tile", null) != sourceTile:
		return _failure("invalid_source")
	if str(entry.get("type", "")) != "Herbs":
		return _failure("not_herb")
	if str(entry.get("herbId", "")) != herbId:
		return _failure("source_herb_mismatch")
	var herb: Dictionary = HerbDataScript.getHerb(herbId)
	if herb.is_empty():
		return _failure("unknown_herb")
	var qualityValue = result.get("quality", null)
	var quantityValue = result.get("quantity", null)
	var seedResultValue = result.get("resultSeed", null)
	if typeof(qualityValue) != TYPE_INT or typeof(quantityValue) != TYPE_INT or typeof(seedResultValue) != TYPE_INT:
		return _failure("invalid_result")
	var quality := int(qualityValue)
	var quantity := int(quantityValue)
	var resultSeed := int(seedResultValue)
	var maximumBonus := int(herb.get("maximumQualityBonus", 8))
	if quality < 0 or quality > maximumBonus:
		return _failure("invalid_quality")
	if quantity != int(herb.get("baseYield", 4)) + quality:
		return _failure("invalid_quantity")
	if resultSeed != HerbDataScript.sourceSeed(str(session.instanceId), source):
		return _failure("invalid_result_seed")
	return {
		"success": true,
		"reason": "",
		"source": source,
		"herb_id": herbId,
		"quest_id": questId,
		"quality": quality,
		"quantity": quantity,
	}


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




## Read-only Party resource projection for the Trail Return rewards screen.
## Rock/soil appear with value zero so the return can remove them without reward.
func getPartyResourceSummary() -> Dictionary:
	var party := _resolveParty()
	if party == null or !party.has_method("getTrailResourceSummary"):
		return { "success": true, "reason": "", "hasResources": false, "money": 0, "resources": [] }
	var summary = party.getTrailResourceSummary()
	if !(summary is Dictionary):
		return { "success": false, "reason": "party_unavailable", "hasResources": false, "money": 0, "resources": [] }
	return summary


## True when carried Party resources are waiting for Trail Return conversion.
func hasPartyResources() -> bool:
	var summary := getPartyResourceSummary()
	return bool(summary.get("success", false)) and bool(summary.get("hasResources", false))


## Confirms the Trail Return exactly once: quest-tagged loot converts to that
## quest's fund, untagged loot becomes Party money, and carried Party resources
## convert at one money per convertible unit. Rock/soil are removed with zero
## reward. The conversion runs while the Trail gate is open, so a payout recorded
## Off Trail cannot exist and one confirmed return cannot be reopened as a second
## payout. `options.townId`, when given, must be the expedition's return Town when
## expedition loot is pending.
func confirmTrailReturn(options := {}) -> Dictionary:
	var opts: Dictionary = options if options is Dictionary else {}
	var locations := _resolveLocations()
	var party := _resolveParty()
	var resourceSummary := { "success": true, "reason": "", "hasResources": false, "money": 0, "resources": [] }
	if party != null and party.has_method("getTrailResourceSummary"):
		var summaryValue = party.getTrailResourceSummary()
		if !(summaryValue is Dictionary):
			return _failure("party_unavailable")
		resourceSummary = summaryValue
		if !bool(resourceSummary.get("success", false)):
			return _failure(str(resourceSummary.get("reason", "data_unavailable")))
	var hasResources := bool(resourceSummary.get("hasResources", false))
	var hasExpedition := _expedition != null
	if !hasExpedition and !hasResources:
		return _failure("no_expedition")
	# The same Trail reward gate as every other payout: a conversion only runs
	# while the Trail allows loot, so recorded units cannot be paid out later.
	if locations == null or !locations.has_method("canGrantLoot") or !bool(locations.canGrantLoot()):
		return _failure("off_trail")
	var townId := str(opts.get("townId", "")).strip_edges()
	var returnTownId := getReturnTownId()
	var loot := getPendingLoot()
	if !townId.is_empty() and !returnTownId.is_empty() and townId != returnTownId and !loot.is_empty():
		return _failure("wrong_town")
	if loot.is_empty() and !hasResources:
		return _failure("no_loot")

	var questTotals := {}
	var partyTotal := 0
	for entry in loot:
		var entryQuestId := str(entry.get("quest_id", ""))
		if entryQuestId.is_empty():
			partyTotal += int(entry.get("amount", 0))
		else:
			questTotals[entryQuestId] = int(questTotals.get(entryQuestId, 0)) + int(entry.get("amount", 0))

	var fund := _resolveFund()
	if (partyTotal > 0 or hasResources) and (party == null or !party.has_method("applyLoot")):
		return _failure("party_unavailable")
	if hasResources and !party.has_method("convertTrailResources"):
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

	var resourceMoney := 0
	if hasResources:
		var convertedValue = party.convertTrailResources()
		var converted: Dictionary = convertedValue if convertedValue is Dictionary else {}
		if !bool(converted.get("success", false)):
			_rollbackFunds(fund, appliedFunds)
			if partyTotal > 0:
				party.applyLoot({ "money": -partyTotal })
			return _failure(str(converted.get("reason", "party_rejected")))
		resourceMoney = int(converted.get("money", 0))

	var expeditionQuestId := str(_expedition.get("quest_id", "")) if hasExpedition else ""
	# A confirmed conversion completes the authored fund objective when the
	# separate fund reached its target; the command is idempotent and only runs
	# after every payout above was accepted.
	var completedFundObjectives := []
	var quests := _resolveQuests()
	if quests != null and quests.has_method("tryCompleteFundObjective"):
		for questIdValue in fundedQuestIds:
			var completed: Dictionary = quests.tryCompleteFundObjective(str(questIdValue))
			if bool(completed.get("success", false)):
				completedFundObjectives.append(str(questIdValue))
	if hasExpedition:
		_expedition = null
		expeditionChanged.emit()
	return {
		"success": true,
		"reason": "",
		"quest_id": expeditionQuestId,
		"return_town_id": returnTownId,
		"funds": appliedFunds,
		"fund_objectives": completedFundObjectives,
		"party_money": partyTotal + resourceMoney,
		"party_loot_money": partyTotal,
		"resource_money": resourceMoney,
		"resources": (resourceSummary.get("resources", []) as Array).duplicate(true),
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


## Versioned snapshot of the single active expedition. Session objects are
## exported as their versioned snapshots; nothing scene-bound is serialized.
func exportState() -> Dictionary:
	if _expedition == null:
		return { "formatVersion": STATE_FORMAT_VERSION, "expedition": null }
	var expedition: Dictionary = _expedition.duplicate(true)
	expedition["locations"] = _exportDescriptors(_expedition.get("locations", []))
	expedition["sessions"] = _exportSessions(_expedition.get("sessions", {}))
	return { "formatVersion": STATE_FORMAT_VERSION, "expedition": expedition }


## Validates the whole payload before committing; a rejected import leaves the
## live expedition untouched. Version 1 (no descriptors/sessions) is accepted and
## upgraded in memory; version 2 must satisfy the descriptor/session contract.
func importState(state) -> Dictionary:
	var parsed := parseState(state)
	if !bool(parsed.get("success", false)):
		return _failure(str(parsed.get("reason", "invalid_state")))
	if parsed.expedition == null:
		_expedition = null
		expeditionChanged.emit()
		return { "success": true, "reason": "" }
	var validated: Dictionary = (parsed.expedition as Dictionary).duplicate(true)
	validated["sessions"] = _hydrateSessions(validated.get("sessions", {}))
	_expedition = validated
	expeditionChanged.emit()
	return { "success": true, "reason": "" }


## Pure audit of an expedition payload. Returns
## { success, reason, expedition } where `expedition` is null or a normalized raw
## snapshot (sessions still serialized) so save audits can cross-reference it.
static func parseState(state) -> Dictionary:
	if !(state is Dictionary):
		return { "success": false, "reason": "invalid_state" }
	var payload: Dictionary = state
	if !_hasOnlyKeys(payload, ["formatVersion", "expedition"]):
		return { "success": false, "reason": "invalid_state" }
	if typeof(payload.get("formatVersion", null)) != TYPE_INT:
		return { "success": false, "reason": "invalid_state" }
	var version := int(payload.formatVersion)
	if version != 1 and version != STATE_FORMAT_VERSION:
		return { "success": false, "reason": "invalid_state" }
	if !payload.has("expedition"):
		return { "success": false, "reason": "invalid_state" }
	var value = payload.get("expedition")
	if value == null:
		return { "success": true, "reason": "", "expedition": null }
	var validated := _validatedExpedition(value, version)
	if validated.is_empty():
		return { "success": false, "reason": "invalid_state" }
	return { "success": true, "reason": "", "expedition": validated }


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


## Parses startExpedition entries into ids, normalized descriptors and hydrated
## sessions. Legacy String entries produce ids without descriptors.
func _parseEntries(entries: Array, seedValue: int) -> Dictionary:
	var ids: Array[String] = []
	var descriptors := []
	var sessions := {}
	for value in entries:
		if value is String:
			var id := str(value).strip_edges()
			if id.is_empty() or ids.has(id):
				return { "success": false, "reason": "invalid_locations" }
			ids.append(id)
			continue
		if !(value is Dictionary):
			return { "success": false, "reason": "invalid_locations" }
		var descriptor := _normalizedDescriptor(value)
		if descriptor.is_empty():
			return { "success": false, "reason": "invalid_descriptor" }
		var locationId := str(descriptor.location_id)
		if ids.has(locationId):
			return { "success": false, "reason": "invalid_locations" }
		var authored := _definitionData(str(descriptor.definition_id))
		if authored.is_empty():
			return { "success": false, "reason": "missing_definition" }
		var layout: Array = authored.layout
		var session = GeneratedLocationSession.create(
			locationId, str(descriptor.definition_id), str(descriptor.input_set_id), authored.chunkSize)
		session.instanceId = str(descriptor.session_id)
		session.sessionSeed = hash([seedValue, locationId, str(descriptor.definition_id)])
		session.entryChunk = authored.entryChunk
		if layout.is_empty():
			layout = LayoutGenerationScript.generateLayoutForDefinition(
				str(descriptor.definition_id), session.rngFor("layout", Vector2i.ZERO))
		if layout.is_empty():
			return { "success": false, "reason": "missing_definition" }
		session.setLayout(layout)
		session.currentChunk = session.entryChunk
		ids.append(locationId)
		descriptors.append(descriptor)
		sessions[locationId] = session
	if ids.is_empty() or ids.size() > MAX_LOCATION_IDS:
		return { "success": false, "reason": "invalid_locations" }
	return { "success": true, "reason": "", "ids": ids, "descriptors": descriptors, "sessions": sessions }


## Typed descriptor copy (Vector2i anchors), or {} for a malformed entry.
static func _normalizedDescriptor(value) -> Dictionary:
	var entry: Dictionary = value
	if !_hasOnlyKeys(entry, DESCRIPTOR_KEYS):
		return {}
	var locationId := str(entry.get("location_id", "")).strip_edges()
	var definitionId := str(entry.get("definition_id", "")).strip_edges()
	var inputSetId := str(entry.get("input_set_id", "")).strip_edges()
	var sessionId := str(entry.get("session_id", "")).strip_edges()
	var scenePath := str(entry.get("scene_path", "")).strip_edges()
	var anchorChunk = _vector2iFrom(entry.get("anchor_chunk", null))
	var anchorTile = _vector2iFrom(entry.get("anchor_tile", null))
	if locationId.is_empty() or definitionId.is_empty() or inputSetId.is_empty() or sessionId.is_empty() or scenePath.is_empty():
		return {}
	if anchorChunk == null or anchorTile == null:
		return {}
	return {
		"location_id": locationId,
		"definition_id": definitionId,
		"input_set_id": inputSetId,
		"session_id": sessionId,
		"anchor_chunk": anchorChunk,
		"anchor_tile": anchorTile,
		"scene_path": scenePath,
	}


## Authored generation data needed to seed one session: chunk dimensions, the
## optional authored layout and the entry chunk. Empty for a missing definition.
func _definitionData(definitionId: String) -> Dictionary:
	var path := "res://Data/Location Generation/%s.gd" % definitionId
	if !ResourceLoader.exists(path):
		return {}
	var definition = load(path).new()
	var variables = definition.get("generationVariables")
	var data := {}
	if variables is Dictionary:
		var layoutValue = variables.get("layout", [])
		var layout: Array = layoutValue.duplicate() if layoutValue is Array else []
		var chunkSize = variables.get("chunkSize", null)
		var entryChunk = variables.get("entryChunk", layout[0] if !layout.is_empty() else Vector2i.ZERO)
		if chunkSize is Vector2i and chunkSize.x > 0 and chunkSize.y > 0 and entryChunk is Vector2i:
			data = {
				"chunkSize": chunkSize,
				"layout": layout,
				"entryChunk": entryChunk,
			}
	if definition is Node:
		definition.free()
	return data


## Validates one expedition value. Version 1 payloads upgrade to the version-2
## shape with no descriptors/sessions; version 2 requires descriptors matching
## the ids and their session snapshots to agree with the descriptors.
static func _validatedExpedition(value, version: int = STATE_FORMAT_VERSION) -> Dictionary:
	if !(value is Dictionary):
		return {}
	var entry: Dictionary = value
	var baseKeys := ["quest_id", "return_town_id", "seed", "location_ids", "visited", "cleared", "loot"]
	var expectedKeys := baseKeys.duplicate()
	if version >= 2:
		expectedKeys.append_array(["locations", "sessions"])
	if !_hasOnlyKeys(entry, expectedKeys):
		return {}
	for key in baseKeys:
		if !entry.has(key):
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
		if !_hasOnlyKeys(lootEntry, ["quest_id", "amount", "source_id", "definition_id"]):
			return {}
		var lootQuestId := str(lootEntry.get("quest_id", ""))
		if !lootQuestId.is_empty() and (!lootQuestId.is_valid_identifier() or lootQuestId != questId):
			return {}
		if typeof(lootEntry.get("amount", null)) != TYPE_INT or int(lootEntry.amount) <= 0:
			return {}
		var sourceId = lootEntry.get("source_id", null)
		if typeof(sourceId) != TYPE_STRING or str(sourceId).strip_edges().is_empty():
			return {}
		var normalizedLoot := { "quest_id": lootQuestId, "amount": int(lootEntry.amount), "source_id": str(sourceId) }
		if lootEntry.has("definition_id"):
			var definitionValue = lootEntry.get("definition_id", null)
			if typeof(definitionValue) != TYPE_STRING or str(definitionValue).strip_edges().is_empty():
				return {}
			normalizedLoot["definition_id"] = str(definitionValue).strip_edges()
		loot.append(normalizedLoot)
	var descriptors := []
	var sessions := {}
	if version >= 2:
		var descriptorsValue = entry.get("locations", null)
		if !(descriptorsValue is Array):
			return {}
		if !(descriptorsValue as Array).is_empty() and (descriptorsValue as Array).size() != ids.size():
			return {}
		for index in (descriptorsValue as Array).size():
			var descriptor := _normalizedDescriptor((descriptorsValue as Array)[index])
			if descriptor.is_empty() or str(descriptor.location_id) != ids[index]:
				return {}
			descriptors.append(descriptor)
		var sessionsValue = entry.get("sessions", null)
		if !(sessionsValue is Dictionary):
			return {}
		if descriptors.is_empty():
			# Legacy domain-only expedition: ids without descriptors/sessions.
			if !(sessionsValue as Dictionary).is_empty():
				return {}
		else:
			for locationId in ids:
				if !(sessionsValue as Dictionary).has(locationId):
					return {}
				var snapshot = (sessionsValue as Dictionary)[locationId]
				var check := GeneratedLocationSession.parseSnapshot(snapshot)
				if !bool(check.get("success", false)):
					return {}
				var parsedSession: Dictionary = check.snapshot
				var descriptor: Dictionary = descriptors[ids.find(locationId)]
				if parsedSession.locationId != locationId:
					return {}
				if parsedSession.instanceId != str(descriptor.session_id):
					return {}
				if parsedSession.definitionId != str(descriptor.definition_id) or parsedSession.inputSetId != str(descriptor.input_set_id):
					return {}
				sessions[locationId] = snapshot
			for keyValue in sessionsValue:
				if !ids.has(str(keyValue)):
					return {}
	return {
		"quest_id": questId,
		"return_town_id": str(returnTownId),
		"seed": int(entry.seed),
		"location_ids": ids,
		"locations": descriptors,
		"sessions": sessions,
		"visited": visited,
		"cleared": cleared,
		"loot": loot,
	}


## Unique subset of the authored ids, or null when the value is malformed.
static func _validatedSubset(value, ids: Array[String]):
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


## Descriptors -> JSON-safe plain data for the save payload.
func _exportDescriptors(descriptors: Array) -> Array:
	var exported := []
	for value in descriptors:
		var descriptor: Dictionary = value
		var chunk: Vector2i = descriptor.get("anchor_chunk", Vector2i.ZERO)
		var tile: Vector2i = descriptor.get("anchor_tile", Vector2i.ZERO)
		exported.append({
			"location_id": str(descriptor.get("location_id", "")),
			"definition_id": str(descriptor.get("definition_id", "")),
			"input_set_id": str(descriptor.get("input_set_id", "")),
			"session_id": str(descriptor.get("session_id", "")),
			"anchor_chunk": { "x": chunk.x, "y": chunk.y },
			"anchor_tile": { "x": tile.x, "y": tile.y },
			"scene_path": str(descriptor.get("scene_path", "")),
		})
	return exported


## Session objects -> versioned snapshots for the save payload.
func _exportSessions(sessions: Dictionary) -> Dictionary:
	var exported := {}
	for locationId in sessions:
		var session = sessions[locationId]
		if session != null and session.has_method("exportState"):
			exported[str(locationId)] = session.exportState()
	return exported


## Validated snapshots -> live session objects. Only called after parseState()
## accepted the payload, so a malformed snapshot cannot reach this point.
func _hydrateSessions(snapshots: Dictionary) -> Dictionary:
	var hydrated := {}
	for locationIdValue in snapshots:
		var locationId := str(locationIdValue)
		var parsed := GeneratedLocationSession.parseSnapshot(snapshots[locationIdValue])
		if !bool(parsed.get("success", false)):
			continue
		var typed: Dictionary = parsed.snapshot
		var session = GeneratedLocationSession.create(locationId, typed.definitionId, typed.inputSetId, typed.chunkSize)
		session.importState(snapshots[locationIdValue])
		hydrated[locationId] = session
	return hydrated


## @return Vector2i, or null for anything that is not an integral cell pair.
static func _vector2iFrom(value):
	if value is Vector2i:
		return value
	if value is Vector2:
		if is_equal_approx(value.x, roundf(value.x)) and is_equal_approx(value.y, roundf(value.y)):
			return Vector2i(roundi(value.x), roundi(value.y))
		return null
	if value is Dictionary:
		var x = value.get("x", null)
		var y = value.get("y", null)
		if typeof(x) in [TYPE_INT, TYPE_FLOAT] and typeof(y) in [TYPE_INT, TYPE_FLOAT]:
			return Vector2i(roundi(float(x)), roundi(float(y)))
	return null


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


func _resolveQuests() -> Node:
	if questsProvider != null:
		return questsProvider
	if !is_inside_tree():
		return null
	return get_tree().root.get_node_or_null("Quests")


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


static func _hasOnlyKeys(entry: Dictionary, allowedKeys: Array) -> bool:
	for keyValue in entry:
		if !allowedKeys.has(str(keyValue)):
			return false
	return true


func _failure(reason: String) -> Dictionary:
	return { "success": false, "reason": reason }
