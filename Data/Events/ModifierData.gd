class_name ModifierData
extends RefCounted

## Immutable journey-modifier definitions shared by resolution, Party state and
## combat projection.

const CombatStatRegistryScript = preload("res://Globals/CombatStatRegistry.gd")

const DEFINITIONS := {
	"steady_hands":
	{
		"display_name": "Steady Hands",
		"description": "+1 revolver damage.",
		"replaces": "",
		"modifiers":
		[
			{"stat": "damage.lead.revolver", "amount": 1},
		],
	},
	"shaken":
	{
		"display_name": "Shaken",
		"description": "-2 High Tailin'.",
		"replaces": "",
		"modifiers":
		[
			{"stat": "highTailin", "amount": -2},
		],
	},
	"shaken_less":
	{
		"display_name": "Steadied",
		"description": "-1 High Tailin' instead of -2.",
		"replaces": "shaken",
		"modifiers":
		[
			{"stat": "highTailin", "amount": -1},
		],
	},
	"stung":
	{
		"display_name": "Stung",
		"description": "Stung by many nettles.",
		"replaces": "",
		"modifiers":
		[
			{"stat": "sixShootin", "amount": -3},
		],
	},
	"wounded":
	{
		"display_name": "Wounded",
		"description": "Wounded by a nasty cut.",
		"replaces": "",
		"modifiers":
		[
			{"stat": "highTailin", "amount": -2},
		],
	},
	"reinvigorated":
	{
		"display_name": "Reinvigorated",
		"description": "Feeling refreshed and ready to go.",
		"replaces": "",
		"modifiers":
		[
			{"stat": "highTailin", "amount": 3},
		],
	},
	"drained":
	{
		"display_name": "Drained",
		"description": "Feeling drained and sluggish.",
		"replaces": "",
		"modifiers":
		[
			{"stat": "sixShootin", "amount": -3},
		],
	},
}


static func getDefinition(modifierId: String) -> Dictionary:
	var definition = DEFINITIONS.get(modifierId, null)
	return (definition as Dictionary).duplicate(true) if definition is Dictionary else {}


static func hasDefinition(modifierId: String) -> bool:
	return DEFINITIONS.has(modifierId)


static func displayName(modifierId: String) -> String:
	var definition: Dictionary = getDefinition(modifierId)
	return str(definition.get("display_name", modifierId))


static func validateAll() -> Array[String]:
	var errors: Array[String] = []
	for modifierIdValue in DEFINITIONS:
		var modifierId := str(modifierIdValue)
		var definition = DEFINITIONS[modifierIdValue]
		if !(definition is Dictionary):
			errors.append("modifier '%s' must be a Dictionary" % modifierId)
			continue
		for error in validateDefinition(modifierId, definition):
			errors.append("modifier '%s': %s" % [modifierId, error])
		var replaces := str((definition as Dictionary).get("replaces", ""))
		if replaces != "":
			if replaces == modifierId or !DEFINITIONS.has(replaces):
				errors.append(
					(
						"modifier '%s': replaces references unknown modifier '%s'"
						% [modifierId, replaces]
					)
				)
			else:
				var target = DEFINITIONS[replaces]
				if target is Dictionary and str((target as Dictionary).get("replaces", "")) != "":
					errors.append(
						(
							"modifier '%s': replacement target '%s' cannot itself be a replacement"
							% [modifierId, replaces]
						)
					)
	return errors


static func validateDefinition(modifierId: String, definition: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if modifierId == "" or !modifierId.is_valid_identifier():
		errors.append("id must be a valid identifier")
	var allowed := ["display_name", "description", "replaces", "modifiers"]
	for keyValue in definition:
		if !allowed.has(str(keyValue)):
			errors.append("unknown key '%s'" % str(keyValue))
	if (
		typeof(definition.get("display_name", null)) != TYPE_STRING
		or str(definition.get("display_name", "")).strip_edges() == ""
	):
		errors.append("display_name must be a non-empty String")
	if (
		typeof(definition.get("description", null)) != TYPE_STRING
		or str(definition.get("description", "")).strip_edges() == ""
	):
		errors.append("description must be a non-empty String")
	if typeof(definition.get("replaces", null)) != TYPE_STRING:
		errors.append("replaces must be a String")
	var modifiers = definition.get("modifiers", null)
	if !(modifiers is Array) or (modifiers as Array).is_empty():
		errors.append("modifiers must be a non-empty Array")
		return errors
	var seenStats := {}
	for entryValue in modifiers:
		if !(entryValue is Dictionary):
			errors.append("modifier entry must be a Dictionary")
			continue
		var entry: Dictionary = entryValue
		for keyValue in entry:
			if !["stat", "amount"].has(str(keyValue)):
				errors.append("modifier entry has unknown key '%s'" % str(keyValue))
		var statPath := str(entry.get("stat", ""))
		var statError := CombatStatRegistryScript.validateStatModifierPath(statPath)
		if statError != "":
			errors.append(statError)
		elif seenStats.has(statPath):
			errors.append("duplicate stat path '%s'" % statPath)
		seenStats[statPath] = true
		var amount = entry.get("amount", null)
		if typeof(amount) != TYPE_INT or int(amount) == 0:
			errors.append("modifier amount for '%s' must be a non-zero integer" % statPath)
	var replaces := str(definition.get("replaces", ""))
	if replaces != "":
		if replaces == modifierId or !DEFINITIONS.has(replaces):
			errors.append("replaces references unknown modifier '%s'" % replaces)
		else:
			var target = DEFINITIONS[replaces]
			if target is Dictionary:
				if str((target as Dictionary).get("replaces", "")) != "":
					errors.append(
						"replacement target '%s' cannot itself be a replacement" % replaces
					)
				var hasNegative := false
				for targetEntry in (target as Dictionary).get("modifiers", []):
					if (
						targetEntry is Dictionary
						and int((targetEntry as Dictionary).get("amount", 0)) < 0
					):
						hasNegative = true
				if !hasNegative:
					errors.append("replacement target '%s' must be a negative modifier" % replaces)
	return errors
