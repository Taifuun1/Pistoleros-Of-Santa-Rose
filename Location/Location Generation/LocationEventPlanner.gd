class_name LocationEventPlanner
extends RefCounted

## Pure generated-Location event planning (Events Implementation Plan §11.1).
## Deterministic per session/chunk; never touches global RNG, UI or persistence.

const PURPOSE := "location-event-v1"
const RULE_KEYS := ["chance", "shootoutChance"]
const ZoneCatalogScript = preload("res://Overworld/OverworldZoneCatalog.gd")


## Validates authored `generationVariables.events`. Missing rules are valid and
## disabled (0/0).
static func validateRules(rules) -> Dictionary:
	if rules == null:
		return { "success": true, "reason": "", "chance": 0, "shootoutChance": 0 }
	if !(rules is Dictionary):
		return { "success": false, "reason": "invalid_rules", "chance": 0, "shootoutChance": 0 }
	var value: Dictionary = rules
	for keyValue in value:
		if !RULE_KEYS.has(str(keyValue)):
			return { "success": false, "reason": "invalid_rules", "chance": 0, "shootoutChance": 0 }
	if value.is_empty():
		return { "success": true, "reason": "", "chance": 0, "shootoutChance": 0 }
	if !value.has("chance") or !value.has("shootoutChance"):
		return { "success": false, "reason": "invalid_rules", "chance": 0, "shootoutChance": 0 }
	var chance = value.get("chance", null)
	var shootoutChance = value.get("shootoutChance", null)
	if typeof(chance) != TYPE_INT or typeof(shootoutChance) != TYPE_INT:
		return { "success": false, "reason": "invalid_rules", "chance": 0, "shootoutChance": 0 }
	if int(chance) < 0 or int(chance) > 100 or int(shootoutChance) < 0 or int(shootoutChance) > 100:
		return { "success": false, "reason": "invalid_rules", "chance": 0, "shootoutChance": 0 }
	return { "success": true, "reason": "", "chance": int(chance), "shootoutChance": int(shootoutChance) }


## Plans one chunk. Success returns only `{event_id, allows_shootout}` (empty
## event_id means deliberately no event). Errors add `reason` and leave the
## event id empty so callers never persist a content error as a no-event plan.
static func plan(session, chunk: Vector2i, rules: Dictionary, pool: Dictionary, zoneId: String) -> Dictionary:
	var zone := zoneId.strip_edges()
	var zoneCatalog = ZoneCatalogScript.new()
	if zone.is_empty() or !zoneCatalog.hasZone(zone):
		return _failure("zone_unavailable")
	if session == null or !bool(session.hasChunk(chunk)):
		return _failure("invalid_chunk")
	var validated := validateRules(rules)
	if !bool(validated.get("success", false)):
		return _failure(str(validated.get("reason", "invalid_rules")))
	if chunk == session.entryChunk:
		return { "event_id": "", "allows_shootout": false }
	var chance := int(validated.chance)
	if chance <= 0:
		return { "event_id": "", "allows_shootout": false }
	var rng: RandomNumberGenerator = session.rngFor(PURPOSE, chunk)
	if rng.randf() * 100.0 >= float(chance):
		return { "event_id": "", "allows_shootout": false }
	var allowsShootout := rng.randf() * 100.0 < float(validated.shootoutChance)
	var candidates := _candidateIds(pool, allowsShootout)
	if allowsShootout and !_hasEncounterCandidate(pool):
		return _failure("missing_encounter_candidate")
	if candidates.is_empty():
		return _failure("empty_pool")
	var totalWeight := 0
	for eventId in candidates:
		totalWeight += int((pool[eventId] as Dictionary).get("weight", 1))
	var target := rng.randi_range(1, totalWeight)
	var selected := str(candidates[0])
	for eventId in candidates:
		target -= int((pool[eventId] as Dictionary).get("weight", 1))
		if target <= 0:
			selected = str(eventId)
			break
	return { "event_id": selected, "allows_shootout": allowsShootout }


static func containsEncounter(definition: Dictionary) -> bool:
	var stepsValue = definition.get("steps", null)
	if !(stepsValue is Dictionary):
		return false
	var steps: Dictionary = stepsValue
	for stepIdValue in steps:
		var stepValue = steps[stepIdValue]
		if !(stepValue is Dictionary):
			continue
		var choicesValue = (stepValue as Dictionary).get("choices", null)
		if !(choicesValue is Array):
			continue
		for choiceValue in choicesValue:
			if !(choiceValue is Dictionary):
				continue
			var choice: Dictionary = choiceValue
			if choice.has("next_step"):
				continue
			var outcomeValue = choice.get("outcome", null)
			if outcomeValue is Dictionary and str((outcomeValue as Dictionary).get("kind", "")) == "encounter":
				return true
	return false


static func _candidateIds(pool: Dictionary, allowsShootout: bool) -> Array[String]:
	var ids: Array[String] = []
	for eventIdValue in pool:
		if typeof(eventIdValue) != TYPE_STRING:
			continue
		var eventId := str(eventIdValue)
		var definitionValue = pool[eventIdValue]
		if eventId.strip_edges().is_empty() or !(definitionValue is Dictionary):
			continue
		var definition: Dictionary = definitionValue
		var weight = definition.get("weight", null)
		if typeof(weight) != TYPE_INT or int(weight) <= 0:
			continue
		if !allowsShootout and containsEncounter(definition):
			continue
		ids.append(eventId)
	ids.sort()
	return ids


static func _hasEncounterCandidate(pool: Dictionary) -> bool:
	for eventIdValue in pool:
		if typeof(eventIdValue) != TYPE_STRING:
			continue
		var eventId := str(eventIdValue)
		var definitionValue = pool[eventIdValue]
		if eventId.strip_edges().is_empty() or !(definitionValue is Dictionary):
			continue
		var definition: Dictionary = definitionValue
		var weight = definition.get("weight", null)
		if typeof(weight) != TYPE_INT or int(weight) <= 0:
			continue
		if containsEncounter(definition):
			return true
	return false


static func _failure(reason: String) -> Dictionary:
	return { "event_id": "", "allows_shootout": false, "reason": reason }
