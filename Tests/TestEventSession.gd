extends SceneTree

## Pure state-machine validation for bounded event steps and held outcomes.

const SessionScript = preload("res://Events/EventSession.gd")
const ResolverScript = preload("res://Events/EventOutcomeResolver.gd")

var failures := 0
var commits: Array[Dictionary] = []
var commitResult := {"success": true, "kind": "none", "launched": false}
var openedViews: Array[Dictionary] = []
var closedResults: Array[Dictionary] = []
var refusedViews: Array[Dictionary] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_testOneStepHeldAndAcknowledged()
	_testRandomOutcomeHeldChoice()
	_testChainedNavigation()
	_testUnavailableChoiceAndRefusalRetry()
	_testCapacityRefusalAndAbandon()
	_testSequenceSummaryAndRecovery()
	_testCancelAndReset()
	_testInvalidStart()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	quit(failures)


func _makeSession() -> RefCounted:
	commits = []
	commitResult = {"success": true, "kind": "none", "launched": false}
	openedViews = []
	closedResults = []
	refusedViews = []
	var resolver = ResolverScript.new()
	var session = SessionScript.new()
	session.choiceValidator = func(choice): return resolver.prepare(choice)
	session.commitHandler = _commit
	session.opened.connect(func(view): openedViews.append(view))
	session.closed.connect(func(result): closedResults.append(result))
	session.result_refused.connect(func(view): refusedViews.append(view))
	return session


func _commit(
	_eventId: String,
	_title: String,
	_definition: Dictionary,
	choice: Dictionary,
	_prepared: Dictionary
) -> Dictionary:
	commits.append(choice.duplicate(true))
	return commitResult.duplicate(true)


func _testOneStepHeldAndAcknowledged() -> void:
	print("--- One-step held result ---")
	var session = _makeSession()
	var started: Dictionary = session.start(_request(_lootEvent()))
	_check(started.success and openedViews.size() == 1, "start opens a choosing view")
	_check(session.getState() == SessionScript.CHOOSING, "the session starts in CHOOSING")
	_check(commits.is_empty(), "starting performs no outcome")
	var chosen: Dictionary = session.choose("take")
	_check(chosen.success and session.isResultHeld(), "a terminal choice moves to RESULT_HELD")
	_check(commits.is_empty(), "choosing a terminal option performs no domain commit")
	var view: Dictionary = session.getView()
	_check(
		view.result_text == "You take the satchel.", "the authored result appears before commitment"
	)
	_check(
		view.outcome_summary.has("Gain $11.") and view.outcome_summary.has("Gain 1 item(s)."),
		"the held view summarizes the prepared outcome"
	)
	_check(
		view.can_continue and !view.can_abandon_reward,
		"Continue is enabled and later-phase recovery actions stay disabled"
	)
	var acknowledged: Dictionary = session.acknowledge()
	_check(
		acknowledged.success and commits.size() == 1,
		"Continue dispatches the held outcome exactly once"
	)
	_check(
		session.getState() == SessionScript.CLOSED and closedResults.size() == 1,
		"successful commitment emits one closed result"
	)
	_check(acknowledged.resolution == "committed", "the result reports committed resolution")
	var duplicate: Dictionary = session.acknowledge()
	_check(
		!duplicate.success and commits.size() == 1,
		"a second Continue is rejected without another commit"
	)


func _testRandomOutcomeHeldChoice() -> void:
	print("--- Random outcome stays fixed while held ---")
	var session = _makeSession()
	var resolver = ResolverScript.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7419
	session.choiceValidator = func(choice, selectOutcome = false):
		return resolver.prepare(choice, {"rng": rng, "select_outcome": selectOutcome})
	var event := {
		"id": "random_test",
		"title": "Random Test",
		"weight": 1,
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"text": "Choose a route.",
				"image_type": "item",
				"music": "",
				"choices":
				[
					{
						"id": "roll",
						"label": "Roll",
						"result_text": "Fallback",
						"outcome":
						{
							"kind": "random",
							"outcomes":
							[
								{
									"id": "one",
									"weight": 1,
									"result_text": "One",
									"outcome": {"kind": "none"}
								},
								{
									"id": "two",
									"weight": 1,
									"result_text": "Two",
									"outcome": {"kind": "text"}
								},
								{
									"id": "three",
									"weight": 1,
									"result_text": "Three",
									"outcome": {"kind": "none"}
								},
							],
						}
					},
					{
						"id": "leave",
						"label": "Leave",
						"result_text": "Leave",
						"outcome": {"kind": "none"}
					},
				],
			}
		},
	}
	_check(session.start(_request(event)).success, "a three-branch random event starts")
	_check(
		session.choose("roll").success and session.isResultHeld(),
		"choosing random selects and holds one branch"
	)
	var heldText := str(session.getView().result_text)
	_check(
		["One", "Two", "Three"].has(heldText), "the held view uses the selected branch result text"
	)
	var acknowledged: Dictionary = session.acknowledge()
	_check(acknowledged.success and commits.size() == 1, "the selected random branch commits once")
	_check(
		str(commits[0].result_text) == heldText and str(commits[0].outcome.kind) != "random",
		"Continue commits the same branch without rerolling"
	)


func _testChainedNavigation() -> void:
	print("\n--- Bounded chained navigation ---")
	var session = _makeSession()
	_check(session.start(_request(_chained(3))).success, "a three-choice event starts")
	var first: Dictionary = session.choose("continue")
	_check(
		first.success and session.getView().step_number == 2, "first next_step advances to step two"
	)
	_check(commits.is_empty(), "navigation performs no outcome")
	_check(
		session.choose("continue").success and session.getView().step_number == 3,
		"second next_step advances to step three"
	)
	var terminal: Dictionary = session.choose("finish")
	_check(
		terminal.success and session.getView().state == SessionScript.RESULT_HELD,
		"the third choice resolves to a held outcome"
	)
	_check(commits.is_empty(), "the three-step terminal choice still defers its outcome")
	session.acknowledge()
	_check(
		commits.size() == 1 and commits[0].id == "finish",
		"acknowledging dispatches the terminal choice"
	)


func _testUnavailableChoiceAndRefusalRetry() -> void:
	print("\n--- Unavailable choice and refusal retry ---")
	var session = _makeSession()
	var event := _chained(2)
	_check(
		session.start(_request(event)).success, "the valid event starts before a dynamic refusal"
	)
	var resolver = ResolverScript.new()
	session.choiceValidator = func(choice):
		if str(choice.get("id", "")) == "finish":
			return {"success": false, "reason": "modifier_not_active"}
		return resolver.prepare(choice)
	session.choose("continue")
	var view: Dictionary = session.getView()
	var finishChoice: Dictionary = view.choices[0]
	_check(
		!finishChoice.available and finishChoice.reason == "modifier_not_active",
		"a dynamically unavailable outcome is shown unavailable"
	)
	_check(
		!session.choose("finish").success and session.getState() == SessionScript.CHOOSING,
		"an unavailable choice cannot advance or hold"
	)
	session.choose("wait")
	commitResult = {"success": false, "reason": "off_trail"}
	var refused: Dictionary = session.acknowledge()
	_check(
		!refused.success and session.isResultHeld() and refusedViews.size() == 1,
		"a refused commit keeps the result held with one refusal view"
	)
	_check(
		commits.size() == 1 and session.getView().refusal_reason == "off_trail",
		"the refusal reason is readable and the commit was attempted once"
	)
	commitResult = {"success": true, "kind": "none", "launched": false}
	var retried: Dictionary = session.acknowledge()
	_check(
		retried.success and commits.size() == 2 and session.getState() == SessionScript.CLOSED,
		"Continue retries after refusal and closes on success"
	)
	_check(!session.abandonReward().success, "Leave Reward requires a held capacity refusal")


func _testCapacityRefusalAndAbandon() -> void:
	print("\n--- Capacity refusal and reward abandonment ---")
	var session = _makeSession()
	_check(
		session.start(_request(_lootEvent())).success,
		"the loot event starts before capacity refusal"
	)
	session.choose("take")
	commitResult = {"success": false, "reason": "insufficient_capacity"}
	var refused: Dictionary = session.acknowledge()
	_check(!refused.success and session.isResultHeld(), "a capacity refusal keeps the result held")
	var view: Dictionary = session.getView()
	_check(
		view.can_continue and view.can_manage_inventory and view.can_abandon_reward,
		"capacity refusal enables Continue, Manage Inventory and Leave Reward"
	)
	_check(
		view.outcome_summary.has("Inventory full. Manage inventory or leave the reward."),
		"the view explains both recovery paths"
	)
	var abandoned: Dictionary = session.abandonReward()
	_check(
		(
			abandoned.success
			and abandoned.resolution == "reward_abandoned"
			and session.getState() == SessionScript.CLOSED
		),
		"Leave Reward closes the held loot result"
	)
	_check(
		(
			commits.size() == 1
			and closedResults.size() == 1
			and closedResults[0].resolution == "reward_abandoned"
		),
		"abandoning performs no second commit and reports the abandoned result"
	)
	_check(!session.abandonReward().success, "a closed session cannot be abandoned again")

	var fresh = _makeSession()
	fresh.start(_request(_lootEvent()))
	fresh.choose("take")
	_check(
		!fresh.getView().can_manage_inventory and !fresh.getView().can_abandon_reward,
		"recovery actions stay hidden before a refusal"
	)
	_check(
		!fresh.abandonReward().success and fresh.isResultHeld(),
		"Leave Reward is rejected for an unrefused held result"
	)
	commitResult = {"success": false, "reason": "off_trail"}
	fresh.acknowledge()
	_check(
		!fresh.getView().can_abandon_reward and !fresh.abandonReward().success,
		"non-capacity refusals cannot abandon the reward"
	)


func _testSequenceSummaryAndRecovery() -> void:
	print("\n--- Sequence held summary and capacity recovery ---")
	var session = _makeSession()
	var event := _lootEvent()
	event.id = "sequence_test"
	event.steps.start.choices[0].outcome = {
		"kind": "sequence",
		"outcomes":
		[
			{"kind": "loot", "money": 11, "items": [{"kind": "item", "definition_id": "paregoric", "quantity": 1}]},
			{"kind": "injury", "amount": 2},
		],
	}
	_check(session.start(_request(event)).success, "a sequence event starts")
	_check(session.choose("take").success and session.isResultHeld(), "the terminal sequence choice is held")
	var view: Dictionary = session.getView()
	_check(
		(
			view.outcome_summary.has("Gain $11.")
			and view.outcome_summary.has("Gain 1 item(s).")
			and view.outcome_summary.has("Suffer 2 injury.")
		),
		"the held view summarizes every sequence child"
	)
	commitResult = {"success": false, "reason": "insufficient_capacity", "kind": "sequence"}
	session.acknowledge()
	var refused: Dictionary = session.getView()
	_check(
		refused.can_continue and refused.can_manage_inventory and refused.can_abandon_reward,
		"a sequence capacity refusal enables inventory recovery and reward abandonment"
	)
	var abandoned: Dictionary = session.abandonReward()
	_check(
		(
			bool(abandoned.success)
			and str(abandoned.kind) == "sequence"
			and session.getState() == SessionScript.CLOSED
		),
		"Leave Reward abandons the whole held sequence without a second commit"
	)


func _testCancelAndReset() -> void:
	print("\n--- Cancel, reset and duplicate start ---")
	var session = _makeSession()
	session.start(_request(_lootEvent()))
	_check(
		!session.start(_request(_lootEvent())).success, "a second start is rejected while active"
	)
	session.cancel()
	_check(
		!session.isActive() and closedResults.size() == 1 and closedResults[0].resolution == "none",
		"cancel closes without an outcome"
	)
	session.reset()
	_check(
		session.getState() == SessionScript.IDLE and session.getView().is_empty(),
		"reset returns the session to idle"
	)
	_check(session.start(_request(_lootEvent())).success, "the reset session can start again")


func _testInvalidStart() -> void:
	print("\n--- Invalid start ---")
	var session = _makeSession()
	var bad := _lootEvent()
	bad.id = "different"
	var request := _request(bad)
	request.event_id = "loot_test"
	var result: Dictionary = session.start(request)
	_check(
		!result.success and result.reason == "invalid_definition" and !session.isActive(),
		"an invalid definition cannot become active"
	)


func _request(definition: Dictionary) -> Dictionary:
	return {
		"surface": "overworld",
		"event_id": str(definition.id),
		"zone_id": "wild_west",
		"source_id": "test:%s" % str(definition.id),
		"origin": {"sceneKey": "overworld"},
		"definition": definition,
		"runtime_context": {},
	}


func _lootEvent() -> Dictionary:
	return {
		"id": "loot_test",
		"title": "Loot Test",
		"weight": 1,
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"text": "A satchel lies in the road.",
				"image_type": "item",
				"music": "",
				"choices":
				[
					{
						"id": "take",
						"label": "Take it",
						"result_text": "You take the satchel.",
						"outcome":
						{
							"kind": "loot",
							"money": 11,
							"items": [{"kind": "item", "definition_id": "paregoric", "quantity": 1}]
						}
					},
					{
						"id": "leave",
						"label": "Leave it",
						"result_text": "You leave it.",
						"outcome": {"kind": "none"}
					},
				],
			}
		},
	}


func _chained(count: int) -> Dictionary:
	var event := {
		"id": "chain_test", "title": "Chain Test", "weight": 1, "start_step": "step_1", "steps": {}
	}
	for index in range(1, count):
		event.steps["step_%d" % index] = {
			"text": "Continue?",
			"image_type": "item",
			"choices":
			[
				{"id": "continue", "label": "Continue", "next_step": "step_%d" % (index + 1)},
				{
					"id": "stop",
					"label": "Stop",
					"result_text": "Stopped.",
					"outcome": {"kind": "none"}
				},
			],
		}
	event.steps["step_%d" % count] = {
		"text": "Finish?",
		"image_type": "item",
		"choices":
		[
			{
				"id": "finish",
				"label": "Finish",
				"result_text": "Finished.",
				"outcome": {"kind": "none"}
			},
			{"id": "wait", "label": "Wait", "result_text": "Waited.", "outcome": {"kind": "none"}},
		],
	}
	return event


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
