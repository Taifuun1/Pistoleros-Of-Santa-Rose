class_name EventDefinitionValidator
extends RefCounted

const EVENT_KEYS := ["id", "title", "weight", "start_step", "steps"]
const STEP_KEYS := ["text", "image_type", "music", "choices"]
const CHOICE_KEYS := ["id", "label", "next_step", "outcome", "result_text"]
const IMAGE_TYPES := ["encounter", "animal", "item", "weather", "nature", "document"]
const MAX_CHOICES := 3


func validateEvent(eventId: String, eventData: Dictionary, zoneCatalog = null) -> Array[String]:
	var errors: Array[String] = []
	_unknownKeys(eventData, EVENT_KEYS, "event", errors)
	var declaredId := str(eventData.get("id", ""))
	if declaredId == "" or !declaredId.is_valid_identifier():
		errors.append("event id must be a valid identifier")
	elif declaredId != eventId:
		errors.append("event key '%s' does not match id '%s'" % [eventId, declaredId])
	if str(eventData.get("title", "")).strip_edges() == "":
		errors.append("event title is empty")
	var weight = eventData.get("weight", null)
	if typeof(weight) != TYPE_INT or int(weight) <= 0:
		errors.append("event weight must be a positive integer")
	var stepsValue = eventData.get("steps", null)
	if !(stepsValue is Dictionary) or (stepsValue as Dictionary).is_empty():
		errors.append("event steps must be a nonempty Dictionary")
		return errors
	var steps: Dictionary = stepsValue
	var startStep := str(eventData.get("start_step", ""))
	if startStep == "" or !steps.has(startStep):
		errors.append("event start_step '%s' does not resolve" % startStep)
		return errors
	var visited := {}
	var visiting := {}
	var reachable := {}
	_walkStep(steps, startStep, 1, visited, visiting, reachable, zoneCatalog, errors)
	for stepId in steps:
		if !reachable.has(stepId):
			errors.append("event step '%s' is unreachable" % str(stepId))
	return errors


func validatePool(events: Dictionary, zoneCatalog = null) -> Array[String]:
	var errors: Array[String] = []
	for eventIdValue in events:
		var eventId := str(eventIdValue)
		if !(events[eventIdValue] is Dictionary):
			errors.append("event '%s' must be a Dictionary" % eventId)
			continue
		for error in validateEvent(eventId, events[eventIdValue], zoneCatalog):
			errors.append("event '%s': %s" % [eventId, error])
	return errors


func _walkStep(
	steps: Dictionary,
	stepId: String,
	depth: int,
	visited: Dictionary,
	visiting: Dictionary,
	reachable: Dictionary,
	zoneCatalog,
	errors: Array[String]
) -> void:
	reachable[stepId] = true
	if depth > MAX_CHOICES:
		errors.append("step '%s' exceeds %d choices" % [stepId, MAX_CHOICES])
		return
	if visiting.has(stepId):
		errors.append("step '%s' forms a cycle" % stepId)
		return
	if visited.has(stepId):
		return
	visiting[stepId] = true
	var stepValue = steps.get(stepId, null)
	if !(stepValue is Dictionary):
		errors.append("step '%s' must be a Dictionary" % stepId)
		visiting.erase(stepId)
		return
	var step: Dictionary = stepValue
	_unknownKeys(step, STEP_KEYS, "step '%s'" % stepId, errors)
	if str(step.get("text", "")).strip_edges() == "":
		errors.append("step '%s' text is empty" % stepId)
	var imageType := str(step.get("image_type", ""))
	if imageType != "" and !IMAGE_TYPES.has(imageType):
		errors.append("step '%s' image_type '%s' is unsupported" % [stepId, imageType])
	if typeof(step.get("music", "")) != TYPE_STRING:
		errors.append("step '%s' music must be a String" % stepId)
	var choicesValue = step.get("choices", null)
	if !(choicesValue is Array):
		errors.append("step '%s' choices must be an Array" % stepId)
		visiting.erase(stepId)
		return
	var choices: Array = choicesValue
	if (depth == 1 and choices.size() < 2) or (depth > 1 and choices.is_empty()):
		errors.append("step '%s' has too few choices" % stepId)
	var usedIds := {}
	var resolver = EventOutcomeResolver.new()
	for choice in choices:
		_validateChoice(
			choice,
			stepId,
			usedIds,
			depth,
			steps,
			visiting,
			reachable,
			visited,
			zoneCatalog,
			resolver,
			errors
		)
	visiting.erase(stepId)
	visited[stepId] = true


func _validateChoice(
	choiceValue,
	stepId: String,
	usedIds: Dictionary,
	depth: int,
	steps: Dictionary,
	visiting: Dictionary,
	reachable: Dictionary,
	visited: Dictionary,
	zoneCatalog,
	resolver,
	errors: Array[String]
) -> void:
	if !(choiceValue is Dictionary):
		errors.append("step '%s' has a non-Dictionary choice" % stepId)
		return
	var choice: Dictionary = choiceValue
	_unknownKeys(choice, CHOICE_KEYS, "step '%s' choice" % stepId, errors)
	var choiceId := str(choice.get("id", ""))
	if choiceId == "" or !choiceId.is_valid_identifier():
		errors.append("step '%s' has a choice without a valid id" % stepId)
	elif usedIds.has(choiceId):
		errors.append("step '%s' has duplicate choice id '%s'" % [stepId, choiceId])
	usedIds[choiceId] = true
	if str(choice.get("label", "")).strip_edges() == "":
		errors.append("step '%s' choice '%s' label is empty" % [stepId, choiceId])
	var hasNext := choice.has("next_step")
	var hasOutcome := choice.has("outcome")
	if hasNext == hasOutcome:
		errors.append(
			"step '%s' choice '%s' needs exactly one next_step or outcome" % [stepId, choiceId]
		)
		return
	if hasNext:
		if depth >= MAX_CHOICES:
			errors.append("step '%s' choice '%s' exceeds the choice limit" % [stepId, choiceId])
		if choice.has("result_text"):
			errors.append(
				"step '%s' choice '%s' next_step cannot carry result_text" % [stepId, choiceId]
			)
		var nextStep := str(choice.get("next_step", ""))
		if !steps.has(nextStep):
			errors.append(
				(
					"step '%s' choice '%s' next_step '%s' does not resolve"
					% [stepId, choiceId, nextStep]
				)
			)
		else:
			_walkStep(steps, nextStep, depth + 1, visited, visiting, reachable, zoneCatalog, errors)
		return
	if str(choice.get("result_text", "")).strip_edges() == "":
		errors.append("step '%s' choice '%s' result_text is empty" % [stepId, choiceId])
	var validation: Dictionary = resolver.canResolve(
		{"outcome": choice.get("outcome", null)}, zoneCatalog
	)
	if !bool(validation.get("success", false)):
		errors.append(
			(
				"step '%s' choice '%s' outcome is unavailable: %s"
				% [stepId, choiceId, str(validation.get("reason", "invalid_outcome"))]
			)
		)


func _unknownKeys(
	value: Dictionary, allowed: Array, context: String, errors: Array[String]
) -> void:
	for keyValue in value:
		if !allowed.has(str(keyValue)):
			errors.append("%s has unknown key '%s'" % [context, str(keyValue)])
