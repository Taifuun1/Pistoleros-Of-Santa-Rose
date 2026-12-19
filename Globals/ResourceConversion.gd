extends RefCounted
class_name ResourceConversion

## Minigame attempt ids, output normalization and pure attempt/input validation.
## @param attempt Dictionary: { attempt_id: String, source: String,
##   outputs: Array[{ definition_id: String, quantity: int }] }
## @param inputs Array[{ definition_id: String, quantity: int }]

static var _nextAttemptNumber := 0
const TRAIL_RETURN_VALUE_PER_UNIT := 1
const ZERO_REWARD_RESOURCES := ["rock", "soil"]


static func newAttemptId(source: String) -> String:
	_nextAttemptNumber += 1
	return "%s:%d" % [source.strip_edges(), _nextAttemptNumber]


## Converts a { resourceId: collectedCount } map to the attempt output shape.
static func outputsFromCounts(counts: Dictionary) -> Array:
	var ids := counts.keys()
	ids.sort()
	var outputs := []
	for idValue in ids:
		if int(counts[idValue]) > 0:
			outputs.append({ "definition_id": str(idValue), "quantity": int(counts[idValue]) })
	return outputs


## @param itemCatalog Data/Items/ItemCatalog.gd instance
## @return Array of error strings; empty means the attempt is well formed
static func validateAttempt(attempt, itemCatalog) -> Array:
	if !(attempt is Dictionary):
		return ["invalid_output: attempt must be a Dictionary"]
	if itemCatalog == null:
		return ["data_unavailable: no item catalog"]
	var errors := []
	for keyValue in attempt:
		if !["attempt_id", "source", "outputs"].has(str(keyValue)):
			errors.append("invalid_output: unknown key '%s'" % str(keyValue))
	if typeof(attempt.get("attempt_id", null)) != TYPE_STRING or str(attempt.get("attempt_id", "")).strip_edges().is_empty():
		errors.append("invalid_output: attempt_id must be a non-empty String")
	if typeof(attempt.get("source", null)) != TYPE_STRING or str(attempt.get("source", "")).strip_edges().is_empty():
		errors.append("invalid_output: source must be a non-empty String")
	var outputs = attempt.get("outputs", null)
	if !(outputs is Array) or (outputs as Array).is_empty():
		errors.append("invalid_output: outputs must be a non-empty Array")
		return errors
	var seen := {}
	for outputValue in outputs:
		if !(outputValue is Dictionary):
			errors.append("invalid_output: output entries must be Dictionaries")
			continue
		var output: Dictionary = outputValue
		for keyValue in output:
			if !["definition_id", "quantity"].has(str(keyValue)):
				errors.append("invalid_output: unknown output key '%s'" % str(keyValue))
		var definitionId := str(output.get("definition_id", ""))
		if seen.has(definitionId):
			errors.append("invalid_output: duplicate resource '%s'" % definitionId)
		seen[definitionId] = true
		var definition: Dictionary = itemCatalog.getDefinition(definitionId)
		if definition.is_empty() or str(definition.get("itemType", "")) != "resources":
			errors.append("unknown_resource: '%s'" % definitionId)
		var quantity = output.get("quantity", null)
		if typeof(quantity) != TYPE_INT or int(quantity) <= 0:
			errors.append("invalid_output: quantity for '%s' must be a positive integer" % definitionId)
	return errors


## @param inputs Array[{ definition_id: String, quantity: int }]
## @param itemCatalog Data/Items/ItemCatalog.gd instance
## @return Array of error strings; empty means every input is a valid resource request
static func validateInputs(inputs, itemCatalog) -> Array:
	if !(inputs is Array) or (inputs as Array).is_empty():
		return ["invalid_input: inputs must be a non-empty Array"]
	if itemCatalog == null:
		return ["data_unavailable: no item catalog"]
	var errors := []
	var seen := {}
	for inputValue in inputs:
		if !(inputValue is Dictionary):
			errors.append("invalid_input: input entries must be Dictionaries")
			continue
		var input: Dictionary = inputValue
		for keyValue in input:
			if !["definition_id", "quantity"].has(str(keyValue)):
				errors.append("invalid_input: unknown input key '%s'" % str(keyValue))
		var definitionId := str(input.get("definition_id", ""))
		if seen.has(definitionId):
			errors.append("invalid_input: duplicate resource '%s'" % definitionId)
		seen[definitionId] = true
		var definition: Dictionary = itemCatalog.getDefinition(definitionId)
		if definition.is_empty() or str(definition.get("itemType", "")) != "resources":
			errors.append("unknown_resource: '%s'" % definitionId)
		var quantity = input.get("quantity", null)
		if typeof(quantity) != TYPE_INT or int(quantity) <= 0:
			errors.append("invalid_input: quantity for '%s' must be a positive integer" % definitionId)
	return errors


static func reasonForInputErrors(errors: Array) -> String:
	if errors.is_empty():
		return ""
	var first := str(errors[0])
	if first.begins_with("unknown_resource"):
		return "unknown_resource"
	if first.begins_with("data_unavailable"):
		return "data_unavailable"
	return "invalid_input"


## @param definitionId String authored inventory resource id
## @return int first-pass Trail Return money per unit; rock/soil pay zero
static func trailReturnValueFor(definitionId: String) -> int:
	if ZERO_REWARD_RESOURCES.has(definitionId):
		return 0
	return TRAIL_RETURN_VALUE_PER_UNIT


static func reasonForErrors(errors: Array) -> String:
	if errors.is_empty():
		return ""
	var first := str(errors[0])
	if first.begins_with("unknown_resource"):
		return "unknown_resource"
	if first.begins_with("data_unavailable"):
		return "data_unavailable"
	return "invalid_output"
