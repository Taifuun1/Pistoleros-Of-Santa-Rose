extends Node

## Headless validation for the debug quest-state engine
## (Docs/System Design/Debug Quest State.md, Phase 1).
## Every authored milestone is applied through the real domains and must pass
## the save audit; invalid and disabled calls change nothing.

const CATALOG_PATH := "res://Data/Quests/QuestCatalog.tres"
const QUEST_IDS := ["pistoleros_regroup", "bank_robbery"]

var failures := 0


func _ready() -> void:
	await _run()
	_cleanup()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _run() -> void:
	QuestDebug.enabledOverride = true
	await _testValidation()
	await _testMilestones()
	await _testIsolation()
	await _testRejections()
	await _testDisabled()


func _testValidation() -> void:
	print("--- Milestone data validation ---")
	var all: Dictionary = QuestDebug.validateAll()
	_check(bool(all.get("success", false)), "every catalog quest has valid milestone data: %s" % str(all.get("errors", [])))
	for questId in QUEST_IDS:
		var milestones: Array = QuestDebug.getMilestones(questId)
		_check(!milestones.is_empty(), "'%s' authors milestones" % questId)
	_check(QuestDebug.getMilestones("bank_robbery").size() >= 8, "Bank Robbery is granular enough for manual testing")
	_check(QuestDebug.getMilestones("missing_quest").is_empty(), "an unknown quest has no milestones")
	_check(str(QuestDebug.applyMilestone("bank_robbery", "missing", { "apply_scene": false }).get("reason", "")) == "unknown_milestone", "an unknown milestone is rejected")
	var badCommand := QuestDebug.validateMilestoneEntry("bank_robbery", {
		"id": "bad", "completed_objectives": [], "commands": [{ "type": "teleport" }],
	})
	_check(!bool(badCommand.get("success", true)) and _errorsContain(badCommand, "unknown command type"), "an unknown command is rejected")
	var badScene := QuestDebug.validateMilestoneEntry("bank_robbery", {
		"id": "bad", "completed_objectives": [], "scene": { "key": "shootout" },
	})
	_check(!bool(badScene.get("success", true)) and _errorsContain(badScene, "unsupported scene key"), "an unsupported scene key is rejected")
	var badCutscene := QuestDebug.validateMilestoneEntry("bank_robbery", {
		"id": "bad", "completed_objectives": [], "cutscenes": ["Not A Cutscene"],
	})
	_check(!bool(badCutscene.get("success", true)) and _errorsContain(badCutscene, "has no data"), "a missing cutscene is rejected")


func _testMilestones() -> void:
	print("\n--- Applying every milestone ---")
	var catalog = load(CATALOG_PATH)
	for definition in catalog.definitions:
		var questId := str(definition.quest_id)
		var milestones: Array = QuestDebug.getMilestones(questId)
		for entryValue in milestones:
			var entry: Dictionary = entryValue
			var milestoneId := str(entry.get("id", ""))
			var applied: Dictionary = QuestDebug.applyMilestone(questId, milestoneId, { "apply_scene": false, "seed": 4242 })
			var report: Dictionary = applied.get("report", {})
			_check(bool(applied.get("success", false)), "'%s:%s' applies and passes the save audit (%s)" % [questId, milestoneId, str(applied.get("reason", ""))])
			if !bool(applied.get("success", false)):
				printerr("  audit: ", report.get("audit", {}))
				continue
			var completed: Array = entry.get("completed_objectives", [])
			for objectiveId in completed:
				_check(Quests.isObjectiveCompleted(questId, str(objectiveId)), "'%s:%s' completes '%s'" % [questId, milestoneId, str(objectiveId)])
			if completed.size() >= definition.objectives.size():
				_check(Quests.isQuestCompleted(questId), "'%s:%s' completes the quest" % [questId, milestoneId])
			else:
				_check(Quests.isQuestKnown(questId) and !Quests.isQuestCompleted(questId), "'%s:%s' leaves the quest active" % [questId, milestoneId])
			for availableId in Quests.getAvailableObjectiveIds(questId):
				_check(!completed.has(str(availableId)), "'%s:%s' does not re-offer a completed objective" % [questId, milestoneId])
			for cutsceneName in entry.get("cutscenes", []):
				_check(bool(Cutscene.playedCutscenes.get(str(cutsceneName), false)), "'%s:%s' flags '%s' played" % [questId, milestoneId, str(cutsceneName)])
			var expected := _commandExpectations(entry)
			for member in expected.members:
				_check(Party.isRecruited(member), "'%s:%s' recruits '%s'" % [questId, milestoneId, member])
			_check(int(Party.money) == int(expected.money), "'%s:%s' sets money to %d (got %d)" % [questId, milestoneId, int(expected.money), int(Party.money)])
			_check(QuestFund.getFund(questId) == int(expected.fund), "'%s:%s' sets the fund to %d (got %d)" % [questId, milestoneId, int(expected.fund), QuestFund.getFund(questId)])
			_check(str(report.get("audit", {}).get("reason", "")) == "", "'%s:%s' audit reports no reason" % [questId, milestoneId])


func _testIsolation() -> void:
	print("\n--- Milestones reset the previous state ---")
	var completeReport: Dictionary = QuestDebug.applyMilestone("bank_robbery", "complete", { "apply_scene": false })
	_check(bool(completeReport.get("success", false)), "the complete milestone applies first")
	var arrivedReport: Dictionary = QuestDebug.applyMilestone("bank_robbery", "arrived", { "apply_scene": false })
	_check(bool(arrivedReport.get("success", false)), "the arrived milestone applies after complete")
	_check(Quests.isObjectiveCompleted("bank_robbery", "arrive_in_lazysprings"), "arrived keeps its objective")
	_check(!Quests.isObjectiveCompleted("bank_robbery", "rob_the_snakeflats_bank"), "arrived drops the later objectives")
	_check(QuestFund.getFund("bank_robbery") == 0, "arrived resets the fund")
	_check(int(Party.money) == 25, "arrived resets Party money")



func _testRejections() -> void:
	print("\n--- Invalid ad-hoc states are rejected ---")
	var outOfOrder: Dictionary = QuestDebug.applyObjectives("bank_robbery", ["plan_the_continental_robbery"], {})
	_check(!bool(outOfOrder.get("success", true)) and _errorsContain(outOfOrder, "before its prerequisites"), "an out-of-order objective is rejected")
	var unknown: Dictionary = QuestDebug.applyObjectives("bank_robbery", ["not_an_objective"], {})
	_check(!bool(unknown.get("success", true)) and _errorsContain(unknown, "unknown objective"), "an unknown objective is rejected")
	var duplicate: Dictionary = QuestDebug.validateMilestoneEntry("bank_robbery", {
		"id": "dup", "completed_objectives": ["arrive_in_lazysprings", "arrive_in_lazysprings"],
	})
	_check(!bool(duplicate.get("success", true)) and _errorsContain(duplicate, "duplicate objective"), "a duplicate objective is rejected")
	var badAdHocCommand: Dictionary = QuestDebug.applyObjectives("bank_robbery", ["arrive_in_lazysprings"], { "commands": [{ "type": "nope" }] })
	_check(!bool(badAdHocCommand.get("success", true)), "an ad-hoc invalid command is rejected")


func _testDisabled() -> void:
	print("\n--- Release builds stay inert ---")
	QuestDebug.enabledOverride = false
	var applied: Dictionary = QuestDebug.applyMilestone("bank_robbery", "arrived", {})
	_check(!bool(applied.get("success", true)) and str(applied.get("reason", "")) == "disabled", "a disabled debug service refuses milestones")
	QuestDebug.enabledOverride = null


## Last value wins, matching the command order in the milestone.
func _commandExpectations(entry: Dictionary) -> Dictionary:
	var expected := { "members": [], "money": 25, "fund": 0 }
	for commandValue in entry.get("commands", []):
		var command: Dictionary = commandValue
		match str(command.get("type", "")):
			"recruit":
				expected.members = command.get("members", [])
			"money":
				expected.money = int(command.get("amount", 25))
			"fund":
				expected.fund = int(command.get("amount", 0))
	return expected


func _errorsContain(result: Dictionary, needle: String) -> bool:
	for error in result.get("errors", []):
		if str(error).contains(needle):
			return true
	return false


func _cleanup() -> void:
	QuestDebug.enabledOverride = null
	NewGameCoordinator.resetDomains(get_tree().root, 0)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)

