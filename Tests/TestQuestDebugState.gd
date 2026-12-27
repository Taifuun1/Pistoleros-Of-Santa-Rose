extends Node

## Headless validation for the debug quest-state engine
## (Docs/System Design/Iterative/Debug Quest State.md, Phase 1).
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
	await _testTutorialSkip()
	await _testOverworldSpawnSeeding()
	await _testIsolation()
	await _testRejections()
	await _testCli()
	await _testGenerationSeeding()
	await _testExplorerAndLedger()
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


func _testTutorialSkip() -> void:
	print("\n--- Bank Robbery milestones skip the tutorial ---")
	var applied: Dictionary = QuestDebug.applyMilestone("bank_robbery", "arrived", { "apply_scene": false, "seed": 4242 })
	_check(bool(applied.get("success", false)), "arrived applies after a completed session")
	_check(Quests.isQuestCompleted("pistoleros_regroup"), "the prologue is completed without being played")
	_check(!Quests.isObjectiveCompleted("bank_robbery", "plan_the_continental_robbery"), "the saloon plan beat stays open")
	for member in ["Gwyneth Remington", "Aiyana", "Manuel Cárdenas", "Morrison Branson"]:
		_check(Party.isRecruited(member), "the tutorial recruit '%s' is present" % member)
	_check(bool(Cutscene.playedCutscenes.get("Arrival to Lazysprings", false)), "the bank arrival beat is flagged played")


func _testOverworldSpawnSeeding() -> void:
	print("\n--- Debug scene jumps seed the Overworld anchor ---")
	var previousChunk = Overworld.spawnChunk
	var previousTile = Overworld.spawnTile
	var seeded: Dictionary = QuestDebug.seedOverworldSpawn("Lazysprings")
	_check(bool(seeded.get("success", false)), "a mapped Location seeds its Overworld anchor")
	_check(Overworld.spawnChunk == Vector2i(8, 17) and Overworld.spawnTile == Vector2i(22, 38), "the Lazysprings anchor becomes the re-entry spawn")
	var unchangedChunk = Overworld.spawnChunk
	var unchangedTile = Overworld.spawnTile
	var interior: Dictionary = QuestDebug.seedOverworldSpawn("Lazysprings Saloon")
	_check(!bool(interior.get("success", true)), "an interior without a map anchor is refused")
	_check(Overworld.spawnChunk == unchangedChunk and Overworld.spawnTile == unchangedTile, "a refused seed leaves the spawn untouched")
	Overworld.setSpawn(previousChunk, previousTile)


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



func _testCli() -> void:
	print("\n--- CLI parsing and execution ---")
	var milestoneArgs := QuestDebug.parseCliArguments(["--debug-quest=bank_robbery:join_ready"])
	_check(bool(milestoneArgs.get("success", false)), "a quest:milestone argument parses")
	_check(str(milestoneArgs.get("quest_id", "")) == "bank_robbery" and str(milestoneArgs.get("milestone_id", "")) == "join_ready", "the parsed milestone names the quest and beat")
	_check(bool(milestoneArgs.get("apply_scene", false)), "the CLI jumps to the milestone scene by default")

	var adHocArgs := QuestDebug.parseCliArguments([
		"--debug-quest=bank_robbery",
		"--debug-objectives=arrive_in_lazysprings,plan_the_continental_robbery",
		"--debug-seed=77",
		"--debug-no-scene",
		"--debug-autosave",
	])
	_check(bool(adHocArgs.get("success", false)), "quest + objectives arguments parse")
	if bool(adHocArgs.get("success", false)):
		_check((adHocArgs.get("objectives", []) as Array).size() == 2, "the objective list is split on commas")
		_check(int(adHocArgs.get("seed", -1)) == 77, "the seed argument parses")
		_check(!bool(adHocArgs.get("apply_scene", true)), "--debug-no-scene disables the jump")
		_check(bool(adHocArgs.get("autosave", false)), "--debug-autosave opts into checkpoints")

	var failures := [
		[[], "missing_quest"],
		[["--debug-quest=bank_robbery"], "missing_state"],
		[["--debug-objectives=arrive_in_lazysprings"], "missing_quest"],
		[["--debug-quest=bank_robbery:join_ready", "--debug-objectives=arrive_in_lazysprings"], "conflicting_state"],
		[["--debug-quest=:join_ready"], "missing_quest"],
		[["--debug-quest=bank_robbery:"], "missing_milestone"],
		[["--debug-quest=a:b:c"], "invalid_quest_argument"],
		[["--debug-quest=bank_robbery:join_ready", "--debug-seed=nope"], "invalid_seed"],
		[["--debug-nonsense"], "unknown_argument"],
		[["--debug-quest=a:b", "--debug-quest=c:d"], "duplicate_argument"],
		[["--debug-quest=a", "--debug-objectives=a,,b"], "invalid_objectives"],
	]
	for failure in failures:
		var parsed: Dictionary = QuestDebug.parseCliArguments(failure[0])
		_check(!bool(parsed.get("success", true)) and str(parsed.get("reason", "")) == str(failure[1]), "invalid CLI arguments report '%s': %s" % [str(failure[1]), str(failure[0])])

	var executed: Dictionary = QuestDebug.executeCliArguments(
		["--debug-quest=bank_robbery:join_ready", "--debug-seed=99"], { "apply_scene": false })
	_check(bool(executed.get("success", false)), "executing a CLI milestone applies its state")
	_check(Quests.isObjectiveCompleted("bank_robbery", "get_horses_from_texas_freedom"), "the CLI milestone completes its objectives")
	_check(QuestFund.getFund("bank_robbery") == 200, "the CLI milestone sets the fund")
	var unknown: Dictionary = QuestDebug.executeCliArguments(["--debug-quest=bank_robbery:missing"], { "apply_scene": false })
	_check(!bool(unknown.get("success", true)) and str(unknown.get("reason", "")) == "unknown_milestone", "an unknown CLI milestone is rejected")
	var adHocExecuted: Dictionary = QuestDebug.executeCliArguments(adHocArgs, { "apply_scene": false })
	_check(bool(adHocExecuted.get("success", false)), "executing a CLI objective list applies its state")
	_check(Quests.isObjectiveCompleted("bank_robbery", "plan_the_continental_robbery"), "the CLI objective list completes its prefix")


func _testGenerationSeeding() -> void:
	print("\n--- Debug seed controls generated sessions ---")
	QuestDebug.applyMilestone("bank_robbery", "arrived", { "apply_scene": false, "seed": 4242 })
	var expeditionFirst: int = Locations.rollGenerationSeed("debug_probe")
	var staticFirst = GeneratedLocations.ensureStaticSession(
		"Clearwater Grove", "ClearwaterGrove", "Clearwater Grove", Vector2i(24, 48), Vector2i.ZERO)
	var staticSeedFirst: int = int(staticFirst.sessionSeed) if staticFirst != null else -1
	QuestDebug.applyMilestone("bank_robbery", "arrived", { "apply_scene": false, "seed": 4242 })
	var expeditionRepeat: int = Locations.rollGenerationSeed("debug_probe")
	var staticRepeat = GeneratedLocations.ensureStaticSession(
		"Clearwater Grove", "ClearwaterGrove", "Clearwater Grove", Vector2i(24, 48), Vector2i.ZERO)
	var staticSeedRepeat: int = int(staticRepeat.sessionSeed) if staticRepeat != null else -2
	_check(
		expeditionFirst == expeditionRepeat and staticSeedFirst == staticSeedRepeat,
		"the same --debug-seed reproduces generated session seeds across runs"
	)
	QuestDebug.applyMilestone("bank_robbery", "arrived", { "apply_scene": false, "seed": 4243 })
	var expeditionOther: int = Locations.rollGenerationSeed("debug_probe")
	var staticOther = GeneratedLocations.ensureStaticSession(
		"Clearwater Grove", "ClearwaterGrove", "Clearwater Grove", Vector2i(24, 48), Vector2i.ZERO)
	_check(
		expeditionOther != expeditionFirst and staticOther != null and staticOther.sessionSeed != staticSeedFirst,
		"a different --debug-seed changes generated session seeds"
	)


func _testExplorerAndLedger() -> void:
	print("\n--- Panel read models and command ledger ---")
	var explorer: Array = QuestDebug.getQuestExplorer()
	_check(explorer.size() == 2, "the explorer lists both catalog quests")
	var bank: Dictionary = {}
	for entryValue in explorer:
		if entryValue is Dictionary and str((entryValue as Dictionary).get("quest_id", "")) == "bank_robbery":
			bank = entryValue
	_check(not bank.is_empty() and (bank.get("objectives", []) as Array).size() == 9, "the explorer exposes all Bank Robbery objectives")
	var objectives: Array = bank.get("objectives", [])
	if objectives.size() >= 5:
		_check((objectives[0].get("prerequisites", []) as Array).is_empty(), "the entry objective has no prerequisites")
		_check((objectives[1].get("prerequisites", []) as Array) == ["arrive_in_lazysprings"], "the plan objective names its prerequisite")
		var forkPrerequisites = (objectives[4].get("prerequisites", []) as Array).duplicate()
		forkPrerequisites.sort()
		_check(forkPrerequisites == ["get_horses_from_texas_freedom", "raise_robbery_funds"], "the join objective names both fork prerequisites")
	var jump: Dictionary = QuestDebug.getObjectiveJumpScene("bank_robbery", ["arrive_in_lazysprings", "plan_the_continental_robbery", "get_horses_from_texas_freedom"])
	_check(bool(jump.get("success", false)) and str(jump.get("objective_id", "")) == "get_horses_from_texas_freedom", "an objective with a map target resolves its jump objective")
	var jumpScene: Dictionary = jump.get("scene", {})
	_check(str(jumpScene.get("key", "")) == "overworld" and typeof(jumpScene.get("chunk", null)) == TYPE_VECTOR2I, "the objective jump resolves to an Overworld anchor scene")
	_check(str(QuestDebug.getObjectiveJumpScene("bank_robbery", ["raise_robbery_funds"]).get("reason", "")) == "no_scene", "an objective without a map target reports no scene")
	_check(str(QuestDebug.getObjectiveJumpScene("missing_quest", []).get("reason", "")) == "unknown_quest", "an unknown quest has no jump scene")

	var applied: Dictionary = QuestDebug.applyMilestone("bank_robbery", "join_ready", { "apply_scene": false, "seed": 4242 })
	_check(bool(applied.get("success", false)), "the ledger fixture milestone applies")
	var ledger: Array = QuestDebug.getCommandLedger()
	_check(not ledger.is_empty(), "applying a state records a command-ledger entry")
	var last: Dictionary = ledger[ledger.size() - 1]
	_check(str(last.get("quest_id", "")) == "bank_robbery" and str(last.get("milestone_id", "")) == "join_ready", "the ledger names the applied quest and milestone")
	_check(bool(last.get("success", false)) and (last.get("commands", []) as Array).size() == 3, "the ledger records success and the applied commands")
	_check((last.get("objectives", []) as Array).size() == 4 and str(last.get("scene", {}).get("key", "")) == "pregenerated_location", "the ledger keeps objectives and the authored scene")
	var copied: Array = QuestDebug.getCommandLedger()
	copied[copied.size() - 1]["success"] = false
	_check(bool(QuestDebug.getCommandLedger()[ledger.size() - 1].get("success", false)), "the command ledger returns deep copies")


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

