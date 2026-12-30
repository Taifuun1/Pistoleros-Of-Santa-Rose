class_name EventSession
extends RefCounted

const ModifierDataScript = preload("res://Data/Events/ModifierData.gd")

const IDLE := "idle"
const CHOOSING := "choosing"
const RESULT_HELD := "result_held"
const COMMITTING := "committing"
const CLOSED := "closed"

static var _nextSessionSerial := 0

signal opened(view: Dictionary)
signal view_changed(view: Dictionary)
signal result_refused(view: Dictionary)
signal closed(result: Dictionary)

var choiceValidator: Callable = Callable()
var commitHandler: Callable = Callable()
var _definitionValidator = EventDefinitionValidator.new()
var _state := IDLE
var _eventId := ""
var _title := ""
var _definition: Dictionary = {}
var _stepId := ""
var _stepNumber := 1
var _request: Dictionary = {}
var _resultChoice: Dictionary = {}
var _prepared: Dictionary = {}
var _refusalReason := ""
var _settlementNonce := 0
var _settlementId := ""
var _settlementEpoch := ""


func _init() -> void:
	_rollSettlementEpoch()


func _rollSettlementEpoch() -> void:
	_nextSessionSerial += 1
	_settlementEpoch = "r%d_%d" % [_nextSessionSerial, int(Time.get_unix_time_from_system() * 1000000.0) ^ int(Time.get_ticks_usec())]


func start(request: Dictionary) -> Dictionary:
	if _state == CHOOSING or _state == RESULT_HELD or _state == COMMITTING:
		return _failure("session_active")
	var definitionValue = request.get("definition", null)
	if !(definitionValue is Dictionary):
		return _failure("invalid_definition")
	var definition: Dictionary = (definitionValue as Dictionary).duplicate(true)
	var eventId := str(request.get("event_id", definition.get("id", "")))
	var errors: Array[String] = _definitionValidator.validateEvent(eventId, definition)
	if !errors.is_empty():
		return {"success": false, "reason": "invalid_definition", "errors": errors}
	var startStep := str(definition.get("start_step", ""))
	_definition = definition
	_request = request.duplicate(true)
	_eventId = eventId
	_title = str(definition.get("title", eventId))
	_stepId = startStep
	_stepNumber = 1
	_resultChoice = {}
	_prepared = {}
	_refusalReason = ""
	_settlementNonce += 1
	_settlementId = "event_window_%s_%d" % [_settlementEpoch, _settlementNonce]
	_state = CHOOSING
	var view := getView()
	opened.emit(view)
	return {"success": true, "reason": "", "view": view}


func choose(choiceId: String) -> Dictionary:
	if _state != CHOOSING:
		return _failure("not_choosing")
	var step := _currentStep()
	for choiceValue in step.get("choices", []):
		if !(choiceValue is Dictionary):
			continue
		var choice: Dictionary = choiceValue
		if str(choice.get("id", "")) != choiceId:
			continue
		var validation := _validateChoice(choice, true)
		if !bool(validation.get("success", false)):
			return _failure(str(validation.get("reason", "choice_unavailable")))
		if choice.has("next_step"):
			if _stepNumber >= EventDefinitionValidator.MAX_CHOICES:
				return _failure("choice_limit")
			var nextStep := str(choice.next_step)
			if !_steps().has(nextStep):
				return _failure("invalid_step")
			_stepId = nextStep
			_stepNumber += 1
			var nextView := getView()
			view_changed.emit(nextView)
			return {"success": true, "reason": "", "view": nextView}
		_resultChoice = (validation.get("choice", choice) as Dictionary).duplicate(true)
		_prepared = validation.duplicate(true)
		_refusalReason = ""
		_state = RESULT_HELD
		var resultView := getView()
		view_changed.emit(resultView)
		return {"success": true, "reason": "", "view": resultView}
	return _failure("unknown_choice")


func acknowledge() -> Dictionary:
	if _state != RESULT_HELD:
		return _failure("not_result_held")
	if !commitHandler.is_valid():
		return _failure("commit_unavailable")
	_state = COMMITTING
	var resolution = commitHandler.call(_eventId, _title, _definition, _resultChoice, _prepared)
	if !(resolution is Dictionary) or !bool((resolution as Dictionary).get("success", false)):
		_state = RESULT_HELD
		_refusalReason = (
			str((resolution as Dictionary).get("reason", "commit_failed"))
			if resolution is Dictionary
			else "commit_failed"
		)
		var refusedView := getView()
		result_refused.emit(refusedView)
		return {
			"success": false, "reason": _refusalReason, "resolution": "none", "view": refusedView
		}
	var commit: Dictionary = resolution
	var launched := bool(commit.get("launched", false))
	var outcome := {
		"success": true,
		"reason": "",
		"resolution": "encounter_launched" if launched else "committed",
		"kind": str(commit.get("kind", _prepared.get("kind", ""))),
		"source_id": str(_request.get("source_id", "")),
		"settlement_nonce": _settlementNonce,
		"settlement_id": _settlementId,
		"commit": commit.duplicate(true),
	}
	_state = CLOSED
	closed.emit(outcome)
	return outcome


func abandonReward() -> Dictionary:
	if (
		_state != RESULT_HELD
		or _refusalReason != "insufficient_capacity"
		or !_preparedHasLootReward(_prepared)
	):
		return _failure("invalid_state")
	var outcome := {
		"success": true,
		"reason": "",
		"resolution": "reward_abandoned",
		"kind": str(_prepared.get("kind", "loot")),
		"source_id": str(_request.get("source_id", "")),
		"settlement_nonce": _settlementNonce,
		"settlement_id": _settlementId,
	}
	_state = CLOSED
	closed.emit(outcome)
	return outcome


func cancel() -> void:
	if _state != IDLE and _state != CLOSED:
		var outcome := {
			"success": true,
			"reason": "cancelled",
			"resolution": "none",
			"kind": str(_prepared.get("kind", "")),
			"source_id": str(_request.get("source_id", "")),
			"settlement_nonce": _settlementNonce,
			"settlement_id": _settlementId,
		}
		_state = CLOSED
		closed.emit(outcome)


func reset() -> void:
	_state = IDLE
	_definition = {}
	_request = {}
	_stepId = ""
	_stepNumber = 1
	_resultChoice = {}
	_prepared = {}
	_refusalReason = ""
	_settlementNonce = 0
	_settlementId = ""
	_rollSettlementEpoch()


func getView() -> Dictionary:
	if _definition.is_empty():
		return {}
	var step := _currentStep()
	var choices := []
	if _state == CHOOSING:
		for choiceValue in step.get("choices", []):
			if !(choiceValue is Dictionary):
				continue
			var choice: Dictionary = choiceValue
			var validation := _validateChoice(choice)
			(
				choices
				. append(
					{
						"id": str(choice.get("id", "")),
						"label": str(choice.get("label", "")),
						"available": bool(validation.get("success", false)),
						"reason": str(validation.get("reason", "")),
					}
				)
			)
	var summary := []
	if _state == RESULT_HELD or _state == COMMITTING:
		summary = _summarize(_prepared.get("outcome", _resultChoice.get("outcome", {})))
	if _prepared.has("transaction") and _refusalReason == "insufficient_capacity":
		summary.append("Inventory full. Manage inventory or leave the reward.")
	return {
		"state": _state,
		"surface": str(_request.get("surface", "")),
		"event_id": _eventId,
		"title": _title,
		"step_id": _stepId,
		"step_number": _stepNumber,
		"text": str(step.get("text", "")),
		"image_type": str(step.get("image_type", "")),
		"music": _openingMusic(),
		"choices": choices,
		"result_text": str(_resultChoice.get("result_text", "")) if _state != CHOOSING else "",
		"outcome_summary": summary,
		"can_continue": _state == RESULT_HELD,
		"can_manage_inventory":
		(
			_state == RESULT_HELD
			and _refusalReason == "insufficient_capacity"
			and _preparedHasLootReward(_prepared)
		),
		"can_abandon_reward":
		(
			_state == RESULT_HELD
			and _refusalReason == "insufficient_capacity"
			and _preparedHasLootReward(_prepared)
		),
		"refusal_reason": _refusalReason,
		"settlement_nonce": _settlementNonce,
		"settlement_id": _settlementId,
	}


func isActive() -> bool:
	return _state == CHOOSING or _state == RESULT_HELD or _state == COMMITTING


func isResultHeld() -> bool:
	return _state == RESULT_HELD


func isCommitting() -> bool:
	return _state == COMMITTING


func getState() -> String:
	return _state


func getSourceId() -> String:
	return str(_request.get("source_id", ""))


func getSurface() -> String:
	return str(_request.get("surface", ""))


func _validateChoice(choice: Dictionary, selectMemberTarget := false) -> Dictionary:
	if choice.has("next_step"):
		if _stepNumber >= EventDefinitionValidator.MAX_CHOICES:
			return {"success": false, "reason": "choice_limit"}
		if !_steps().has(str(choice.next_step)):
			return {"success": false, "reason": "invalid_step"}
		return {"success": true, "reason": "", "kind": "navigation"}
	if choiceValidator.is_valid():
		if choiceValidator.get_argument_count() >= 2:
			return choiceValidator.call(choice, selectMemberTarget)
		return choiceValidator.call(choice)
	return EventOutcomeResolver.new().canResolve(choice)


func _steps() -> Dictionary:
	var value = _definition.get("steps", {})
	return value if value is Dictionary else {}


func _currentStep() -> Dictionary:
	var value = _steps().get(_stepId, {})
	return value if value is Dictionary else {}


func _openingMusic() -> String:
	var steps := _steps()
	var startValue = steps.get(str(_definition.get("start_step", "")), {})
	if startValue is Dictionary:
		return str((startValue as Dictionary).get("music", ""))
	return ""


func _preparedHasLootReward(prepared: Dictionary) -> bool:
	var kind := str(prepared.get("kind", ""))
	if kind == "loot":
		return true
	if kind != "sequence":
		return false
	for childValue in prepared.get("children", []):
		if (
			childValue is Dictionary
			and str((childValue as Dictionary).get("kind", "")) == "loot"
		):
			return true
	return false


func _summarize(outcomeValue) -> Array[String]:
	if !(outcomeValue is Dictionary):
		return []
	var outcome: Dictionary = outcomeValue
	var lines: Array[String] = []
	match str(outcome.get("kind", "")):
		"sequence":
			for childValue in outcome.get("outcomes", []):
				if childValue is Dictionary:
					lines.append_array(_summarize(childValue))
		"loot":
			var money := int(outcome.get("money", 0))
			if money > 0:
				lines.append("Gain $%d." % money)
			var itemCount := 0
			for entryValue in outcome.get("items", []):
				if entryValue is Dictionary:
					itemCount += int((entryValue as Dictionary).get("quantity", 0))
			if itemCount > 0:
				lines.append("Gain %d item(s)." % itemCount)
		"resource_loss":
			var lostCount := 0
			for entryValue in outcome.get("resources", []):
				if entryValue is Dictionary:
					lostCount += int((entryValue as Dictionary).get("quantity", 0))
			lines.append("Lose %d resource(s)." % lostCount)
		"modifier":
			lines.append(
				(
					"Gain %s for %d completed Shootout(s)."
					% [
						ModifierDataScript.displayName(str(outcome.get("modifier_id", ""))),
						int(outcome.get("shootouts", 0))
					]
				)
			)
			if str(outcome.get("scope", "")) == "member" and str(outcome.get("member", "")) != "":
				lines.append("Target: %s." % str(outcome.get("member", "")))
		"trade":
			var tradedCount := 0
			for entryValue in outcome.get("resources", []):
				if entryValue is Dictionary:
					tradedCount += int((entryValue as Dictionary).get("quantity", 0))
			lines.append("Lose %d resource(s)." % tradedCount)
			lines.append(
				(
					"Gain %s for %d completed Shootout(s)."
					% [
						ModifierDataScript.displayName(str(outcome.get("modifier_id", ""))),
						int(outcome.get("shootouts", 0))
					]
				)
			)
			if str(outcome.get("scope", "")) == "member" and str(outcome.get("member", "")) != "":
				lines.append("Target: %s." % str(outcome.get("member", "")))
		"encounter":
			lines.append("A Shootout will begin.")
		"injury":
			lines.append("Suffer %d injury." % int(outcome.get("amount", 0)))
		"recover":
			lines.append("Recover %d injury." % int(outcome.get("amount", 0)))
		"quest":
			lines.append("Quest progress changes.")
		"scene":
			lines.append("You travel onward.")
		_:
			lines.append("Nothing else happens.")
	return lines


func _failure(reason: String) -> Dictionary:
	return {"success": false, "reason": reason, "resolution": "invalid_state", "view": getView()}
