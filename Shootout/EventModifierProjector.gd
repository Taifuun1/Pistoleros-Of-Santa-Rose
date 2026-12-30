class_name EventModifierProjector
extends RefCounted

const ModifierDataScript = preload("res://Data/Events/ModifierData.gd")

const SCOPE_MEMBER := "member"
const SCOPE_PARTY := "party"


static func project(memberKey: String, modifiers: Array) -> Array[Dictionary]:
	var projected: Array[Dictionary] = []
	if memberKey == "":
		return projected
	for modifierValue in modifiers:
		if !(modifierValue is Dictionary):
			continue
		var modifier: Dictionary = modifierValue
		if int(modifier.get("remaining_shootouts", 0)) <= 0:
			continue
		var scope := str(modifier.get("scope", ""))
		if scope == SCOPE_MEMBER and str(modifier.get("member", "")) != memberKey:
			continue
		if scope != SCOPE_MEMBER and scope != SCOPE_PARTY:
			continue
		var definition: Dictionary = ModifierDataScript.getDefinition(str(modifier.get("definition_id", "")))
		if definition.is_empty():
			continue
		var instanceId := str(modifier.get("instance_id", ""))
		var remainingShootouts := int(modifier.get("remaining_shootouts", 0))
		for entryValue in definition.get("modifiers", []):
			if !(entryValue is Dictionary):
				continue
			var entry: Dictionary = entryValue
			projected.append({
				"stat": str(entry.get("stat", "")),
				"amount": int(entry.get("amount", 0)),
				"definition_id": str(modifier.get("definition_id", "")),
				"instance_id": instanceId,
				"remaining_shootouts": remainingShootouts,
			})
	return projected


static func totalFor(eventStatModifiers: Array, statPath: String) -> int:
	var total := 0
	for entryValue in eventStatModifiers:
		if !(entryValue is Dictionary):
			continue
		var entry: Dictionary = entryValue
		if str(entry.get("stat", "")) == statPath:
			total += int(entry.get("amount", 0))
	return total
