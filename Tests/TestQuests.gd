extends SceneTree

## Headless validation for typed quest definitions, prerequisite availability,
## runtime progression, Journal/Map projections and versioned persistence.
## Run with: godot --headless --script res://Tests/TestQuests.gd

const QuestObjectiveDefinitionScript = preload("res://Data/Quests/QuestObjectiveDefinition.gd")
const QuestDefinitionScript = preload("res://Data/Quests/QuestDefinition.gd")
const QuestCatalogScript = preload("res://Data/Quests/QuestCatalog.gd")
const QuestsScript = preload("res://Globals/Quests.gd")

var failures := 0
var service: Node
var changedQuestIds: Array[String] = []


## Stand-in for the separate quest-fund owner so the domain test needs no autoload.
class FundStub:
	extends Node

	var balance := 0

	func getFund(_questId: String) -> int:
		return balance


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	service = QuestsScript.new()
	service.questStateChanged.connect(func(questId: String) -> void: changedQuestIds.append(questId))

	testValidation()
	testCatalogAvailability()
	testProductionCatalog()
	testInvalidCatalogClearsState()
	testStartRejections()
	testLinearProgress()
	testPrerequisiteValidation()
	testParallelAvailability()
	testCompatibilityAPI()
	testRewardCompletion()
	testFundObjectiveCompletion()
	testNoUpcomingObjectives()
	testTargetlessObjective()
	testDeterministicOrdering()
	testProjectionIsolation()
	testReloadClearsRuntimeState()
	testSnapshotRoundTrip()

	service.free()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	quit(failures)


func testValidation() -> void:
	print("--- Definition validation ---")
	var validObjective := _makeObjective("find_gwyneth", "Find Gwyneth", "Found Gwyneth's trail", "Finch Pond")
	var validDefinition := _makeDefinition("pistoleros_regroup", "Pistoleros Regroup", "Regroup the gang.", 0, [validObjective])
	_check(validDefinition.validate().is_empty(), "a valid definition has no errors")
	_check(validDefinition.objectiveIndex("find_gwyneth") == 0, "objectiveIndex finds the first objective")
	_check(validDefinition.objectiveIndex("missing") == -1, "objectiveIndex returns -1 for an unknown objective")

	var emptyDefinition := _makeDefinition("", "", "", 0, [])
	var emptyErrors := emptyDefinition.validate()
	_check(_hasError(emptyErrors, "must be a non-empty identifier"), "an empty quest id is rejected")
	_check(_hasError(emptyErrors, "has an empty title"), "an empty quest title is rejected")
	_check(_hasError(emptyErrors, "has an empty summary"), "an empty quest summary is rejected")
	_check(_hasError(emptyErrors, "has no objectives"), "a quest with no objectives is rejected")

	var badObjective := _makeObjective("bad id", "", "", "")
	var badObjectiveDefinition := _makeDefinition("quest_one", "Quest One", "Summary.", 0, [badObjective])
	var badObjectiveErrors := badObjectiveDefinition.validate()
	_check(_hasError(badObjectiveErrors, "invalid objective_id"), "an invalid objective id is rejected")
	_check(_hasError(badObjectiveErrors, "empty objective_text"), "an empty objective text is rejected")
	_check(_hasError(badObjectiveErrors, "empty history_text"), "an empty objective history text is rejected")

	var duplicateObjectiveDefinition := _makeDefinition("quest_two", "Quest Two", "Summary.", 0, [validObjective, validObjective])
	_check(_hasError(duplicateObjectiveDefinition.validate(), "duplicate objective_id"), "duplicate objective ids are rejected")

	var nullObjectiveDefinition := _makeDefinition("quest_three", "Quest Three", "Summary.", 0, [])
	nullObjectiveDefinition.objectives.append(null)
	_check(_hasError(nullObjectiveDefinition.validate(), "is null"), "null objectives are rejected")

	var negativeFund := _makeDefinition("quest_fund", "Q", "S", 0, [_makeObjective("entry", "E", "E", "")])
	negativeFund.fund_target = -1
	_check(_hasError(negativeFund.validate(), "negative fund_target"), "a negative quest fund target is rejected")
	var unfundedObjective := _makeDefinition("quest_fund", "Q", "S", 0, [_makeObjective("entry", "E", "E", "")])
	unfundedObjective.fund_target = 10
	_check(_hasError(unfundedObjective.validate(), "no fund_objective_id"), "a fund target without its objective is rejected")
	var unknownFundObjective := _makeDefinition("quest_fund", "Q", "S", 0, [_makeObjective("entry", "E", "E", "")])
	unknownFundObjective.fund_target = 10
	unknownFundObjective.fund_objective_id = "missing"
	_check(_hasError(unknownFundObjective.validate(), "is not an authored objective"), "an unknown fund objective is rejected")
	var fundedDefinition := _makeDefinition("quest_fund", "Q", "S", 0, [_makeObjective("raise", "Raise", "Raised", "")])
	fundedDefinition.fund_target = 10
	fundedDefinition.fund_objective_id = "raise"
	_check(fundedDefinition.validate().is_empty(), "a fund target with its authored objective is valid")
	var negativeReward := _makeDefinition("quest_reward", "Q", "S", 0, [_makeObjective("entry", "E", "E", "")])
	negativeReward.objectives[0].reward_money = -5
	_check(_hasError(negativeReward.validate(), "negative reward_money"), "a negative objective reward is rejected")

	var validRewards := _makeDefinition("quest_item_reward", "Q", "S", 0, [_makeObjective("entry", "E", "E", "")])
	validRewards.objectives[0].rewards.assign([
		_makeReward("item", "paregoric", 2),
		_makeReward("resource", "gold_nugget", 3),
		_makeReward("legendary", "widowmaker", 1),
	])
	_check(validRewards.validate().is_empty(), "valid item/resource/legendary rewards pass: %s" % [validRewards.validate()])
	var badRewardKind := _makeDefinition("quest_bad_kind", "Q", "S", 0, [_makeObjective("entry", "E", "E", "")])
	badRewardKind.objectives[0].rewards.assign([_makeReward("teleport", "widowmaker", 1)])
	_check(_hasError(badRewardKind.validate(), "unsupported kind"), "an unsupported reward kind is rejected")
	var emptyRewardId := _makeDefinition("quest_empty_reward", "Q", "S", 0, [_makeObjective("entry", "E", "E", "")])
	emptyRewardId.objectives[0].rewards.assign([_makeReward("item", "", 1)])
	_check(_hasError(emptyRewardId.validate(), "needs a definition_id"), "an empty reward definition id is rejected")
	var badRewardQuantity := _makeDefinition("quest_bad_quantity", "Q", "S", 0, [_makeObjective("entry", "E", "E", "")])
	badRewardQuantity.objectives[0].rewards.assign([_makeReward("resource", "gold_nugget", 0)])
	_check(_hasError(badRewardQuantity.validate(), "invalid quantity"), "a non-positive reward quantity is rejected")
	var duplicateReward := _makeDefinition("quest_dup_reward", "Q", "S", 0, [_makeObjective("entry", "E", "E", "")])
	duplicateReward.objectives[0].rewards.assign([_makeReward("item", "paregoric", 1), _makeReward("item", "paregoric", 2)])
	_check(_hasError(duplicateReward.validate(), "duplicate reward"), "a duplicate reward entry is rejected")
	var unknownRewardItem := _makeDefinition("quest_unknown_item", "Q", "S", 0, [_makeObjective("entry", "E", "E", "")])
	unknownRewardItem.objectives[0].rewards.assign([_makeReward("item", "missing_item", 1)])
	_check(_hasError(unknownRewardItem.validate(), "is not a known item"), "an unknown reward item is rejected")
	var wrongRewardItemKind := _makeDefinition("quest_wrong_kind", "Q", "S", 0, [_makeObjective("entry", "E", "E", "")])
	wrongRewardItemKind.objectives[0].rewards.assign([_makeReward("item", "gold_nugget", 1)])
	_check(_hasError(wrongRewardItemKind.validate(), "is not a known item"), "a resource authored as a plain item is rejected")
	var wrongRewardResourceKind := _makeDefinition("quest_wrong_resource", "Q", "S", 0, [_makeObjective("entry", "E", "E", "")])
	wrongRewardResourceKind.objectives[0].rewards.assign([_makeReward("resource", "paregoric", 1)])
	_check(_hasError(wrongRewardResourceKind.validate(), "is not a known resource"), "an item authored as a resource is rejected")
	var unknownLegendaryReward := _makeDefinition("quest_unknown_legendary", "Q", "S", 0, [_makeObjective("entry", "E", "E", "")])
	unknownLegendaryReward.objectives[0].rewards.assign([_makeReward("legendary", "missing_legendary", 1)])
	_check(_hasError(unknownLegendaryReward.validate(), "is not authored"), "an unknown legendary reward is rejected")
	var stackedLegendaryReward := _makeDefinition("quest_stacked_legendary", "Q", "S", 0, [_makeObjective("entry", "E", "E", "")])
	stackedLegendaryReward.objectives[0].rewards.assign([_makeReward("legendary", "widowmaker", 2)])
	_check(_hasError(stackedLegendaryReward.validate(), "must use quantity 1"), "a legendary reward must be unique")
	var unknownRewardKey := _makeDefinition("quest_unknown_key", "Q", "S", 0, [_makeObjective("entry", "E", "E", "")])
	unknownRewardKey.objectives[0].rewards.assign([{ "kind": "item", "definition_id": "paregoric", "quantity": 1, "extra": true }])
	_check(_hasError(unknownRewardKey.validate(), "unknown key"), "an unknown reward key is rejected")

	var duplicateQuestCatalog := _makeCatalog([validDefinition, validDefinition])
	_check(_hasError(duplicateQuestCatalog.validate(), "duplicate quest_id"), "duplicate quest ids are rejected")
	var nullQuestCatalog := _makeCatalog([])
	nullQuestCatalog.definitions.append(null)
	_check(_hasError(nullQuestCatalog.validate(), "is null"), "null catalog definitions are rejected")
	_check(_makeCatalog([]).validate().is_empty(), "an empty catalog is valid")


func testCatalogAvailability() -> void:
	print("\n--- Catalog availability ---")
	_check(!service.isQuestDataAvailable(), "a fresh service is unavailable")
	_check(service.getQuestJournalEntries().is_empty(), "unavailable entries are empty")
	_check(service.getCurrentMapMarkers().is_empty(), "unavailable markers are empty")
	_check(!service.loadCatalog(null), "a null catalog fails to load")
	_check(!service.isQuestDataAvailable(), "a failed load stays unavailable")

	_check(service.loadCatalog(_makeCatalog([])), "an empty catalog loads")
	_check(service.isQuestDataAvailable(), "an empty catalog is available")
	_check(service.getQuestJournalEntries().is_empty(), "an empty catalog has no entries")
	_check(service.getCurrentMapMarkers().is_empty(), "an empty catalog has no markers")


func testProductionCatalog() -> void:
	print("\n--- Production catalog ---")
	var catalog = load("res://Data/Quests/QuestCatalog.tres")
	_check(catalog is QuestCatalog, "the production catalog resource loads as QuestCatalog")
	if !(catalog is QuestCatalog):
		return
	_check(catalog.definitions.size() == 2, "the production catalog contains exactly the tutorial and Bank Robbery")
	_check(catalog.validate().is_empty(), "the production catalog is valid")
	_check(service.loadCatalog(catalog), "the production catalog loads through the service")
	_check(service.isQuestDataAvailable(), "the production catalog is available")
	_check(service.getQuestJournalEntries().is_empty(), "the production catalog has no known quests before start")
	_check(service.getCurrentMapMarkers().is_empty(), "the production catalog has no markers before start")

	var definition: QuestDefinition = _definitionById(catalog, "pistoleros_regroup")
	_check(definition != null, "the tutorial quest definition exists")
	_check(_definitionById(catalog, "road_to_lazysprings") == null, "the non-canonical follow-up is absent")
	_check(definition.quest_id == "pistoleros_regroup" and definition.title == "Pistoleros Regroup", "the production quest identity is correct")
	var expectedObjectiveIds := [
		"find_gwyneth",
		"find_aiyana",
		"find_manuel",
		"find_morrison",
		"regroup_pistoleros_of_santa_rose",
	]
	var actualObjectiveIds := []
	for objective in definition.objectives:
		actualObjectiveIds.append(objective.objective_id)
	_check(actualObjectiveIds == expectedObjectiveIds, "the production objective order is find Gwyneth, Aiyana, Manuel, Morrison, regroup, got %s" % [actualObjectiveIds])
	var mapData = load("res://Data/Overworld/OverworldMapData.tres") as OverworldMapData
	for objective in definition.objectives:
		if objective.map_target_id.is_empty():
			continue
		_check(mapData != null and !mapData.resolveLocation(objective.map_target_id).is_empty(), "objective '%s' map target '%s' resolves through the manifest" % [objective.objective_id, objective.map_target_id])

	var bankRobbery: QuestDefinition = _definitionById(catalog, "bank_robbery")
	_check(bankRobbery != null, "the Bank Robbery definition is authored")
	if bankRobbery != null:
		_check(bankRobbery.sort_order == 1, "Bank Robbery sorts after the tutorial")
		_check(bankRobbery.validate().is_empty(), "the Bank Robbery definition validates: %s" % [bankRobbery.validate()])
		_check(service.getQuestFundTarget("bank_robbery") == int(bankRobbery.fund_target), "the fund-target service exposes the authored field read-only")
		_check(service.getFundObjectiveId("bank_robbery") == "raise_robbery_funds", "Bank Robbery authors raise_robbery_funds as its fund objective")
		var bankObjectiveIds := []
		for objective in bankRobbery.objectives:
			bankObjectiveIds.append(objective.objective_id)
		var expectedBankObjectiveIds := [
			"arrive_in_lazysprings",
			"plan_the_continental_robbery",
			"raise_robbery_funds",
			"get_horses_from_texas_freedom",
			"prepare_for_snakeflats",
			"travel_to_snakeflats",
			"rob_the_snakeflats_bank",
			"escape_snakeflats",
			"return_to_lazysprings",
		]
		_check(bankObjectiveIds == expectedBankObjectiveIds, "the Bank Robbery objective order matches the plan, got %s" % [bankObjectiveIds])
		_check(bankRobbery.availableObjectiveIds([]) == ["arrive_in_lazysprings"], "only the arrival objective is available before the quest starts")
		var afterPlan := ["arrive_in_lazysprings", "plan_the_continental_robbery"]
		_check(bankRobbery.availableObjectiveIds(afterPlan) == ["raise_robbery_funds", "get_horses_from_texas_freedom"], "the saloon plan opens both branches together, got %s" % [bankRobbery.availableObjectiveIds(afterPlan)])
		_check(!bankRobbery.prerequisitesMet("prepare_for_snakeflats", afterPlan + ["raise_robbery_funds"]), "the join waits for the ranch branch")
		_check(bankRobbery.prerequisitesMet("prepare_for_snakeflats", afterPlan + ["raise_robbery_funds", "get_horses_from_texas_freedom"]), "the join opens when both branches complete")
		var herbObjective := bankRobbery.objectiveById("raise_robbery_funds")
		_check(herbObjective != null and herbObjective.map_target_id.is_empty(), "the generated Clearwater Grove expedition carries no map target")
		_check(bankRobbery.fund_target == 200, "Bank Robbery authors the approved 200-unit quest fund target")
		_check(service.getQuestFundTarget("bank_robbery") == int(bankRobbery.fund_target), "the service exposes the authored fund target read-only")
		_check(service.getQuestFundTarget("pistoleros_regroup") == 0, "a quest without an authored fund reports a zero target")
		_check(service.getQuestFundTarget("missing_quest") == 0, "an unknown quest reports a zero fund target")
		_check(service.getObjectiveRewardMoney("bank_robbery", "rob_the_snakeflats_bank") == 500, "the bank robbery pays the authored 500")
		_check(service.getObjectiveRewardMoney("bank_robbery", "escape_snakeflats") == 0, "no other Bank Robbery objective pays money")
		_check(service.getObjectiveRewardMoney("bank_robbery", "missing_objective") == 0, "an unknown objective pays nothing")
		_check(service.getObjectiveRewards("bank_robbery", "rob_the_snakeflats_bank").is_empty(), "Bank Robbery authors no extra item rewards yet")
		var paidObjectives := []
		for objective in bankRobbery.objectives:
			if int(objective.reward_money) != 0:
				paidObjectives.append([objective.objective_id, int(objective.reward_money)])
		var authoredReward: int = int(service.getObjectiveRewardMoney("bank_robbery", "rob_the_snakeflats_bank"))
		_check(paidObjectives == [["rob_the_snakeflats_bank", authoredReward]], "exactly one Bank Robbery objective carries the single authored money reward, got %s" % [paidObjectives])
		for objective in bankRobbery.objectives:
			if objective.map_target_id.is_empty():
				continue
			_check(mapData != null and !mapData.resolveLocation(objective.map_target_id).is_empty(), "Bank Robbery objective '%s' map target '%s' resolves through the manifest" % [objective.objective_id, objective.map_target_id])

	_check(service.startQuest("pistoleros_regroup"), "the production quest starts")
	var entry := _entryById(service.getQuestJournalEntries(), "pistoleros_regroup")
	_check(entry["current_objectives"][0]["objective_id"] == "find_gwyneth", "the production quest starts at find_gwyneth")
	_check(service.getCurrentObjectiveId("pistoleros_regroup") == "find_gwyneth", "the service reports the first available objective")
	_check(service.isObjectiveAvailable("pistoleros_regroup", "find_gwyneth"), "the service confirms the current objective")
	_check(!service.isObjectiveAvailable("pistoleros_regroup", "find_aiyana"), "the service rejects the next objective")
	_check(!service.isObjectiveAvailable("missing_quest", "find_gwyneth"), "the service rejects an unknown quest")
	_check(service.isQuestKnown("pistoleros_regroup"), "a started quest is known")
	_check(!service.isQuestKnown("missing_quest"), "an unknown quest is not known")
	_check(!service.isObjectiveCompleted("pistoleros_regroup", "find_gwyneth"), "an unchecked objective is not completed")
	_check(service.getCurrentObjectiveText("pistoleros_regroup") == "Find Gwyneth.", "the current objective text is exposed read-only")
	_check(service.completeObjective("pistoleros_regroup", "find_gwyneth"), "the production first objective completes")
	_check(service.isObjectiveCompleted("pistoleros_regroup", "find_gwyneth"), "a completed objective is recorded")
	_check(service.getCurrentObjectiveId("pistoleros_regroup") == "find_aiyana", "the current-objective query advances")
	_check(service.getCurrentObjectiveText("pistoleros_regroup") == "Find Aiyana.", "the current objective text advances")
	_check(service.getCurrentMapMarkers().is_empty(), "the tutorial has no map markers while all its targets are empty")



func testInvalidCatalogClearsState() -> void:
	print("\n--- Invalid catalog fails closed ---")
	_loadSingleQuestCatalog()
	_check(service.startQuest("pistoleros_regroup"), "the valid catalog starts a quest")
	_check(!service.getQuestJournalEntries().is_empty(), "the started quest has an entry")

	var invalidDefinition := _makeDefinition("broken_quest", "", "", 0, [])
	_check(!service.loadCatalog(_makeCatalog([invalidDefinition])), "an invalid catalog fails to load")
	_check(!service.isQuestDataAvailable(), "an invalid catalog is unavailable")
	_check(service.getQuestJournalEntries().is_empty(), "an invalid catalog clears entries")
	_check(service.getCurrentMapMarkers().is_empty(), "an invalid catalog clears markers")
	_check(!service.startQuest("pistoleros_regroup"), "commands fail while unavailable")


func testStartRejections() -> void:
	print("\n--- Start rejections ---")
	_loadSingleQuestCatalog()
	changedQuestIds.clear()
	_check(service.startQuest("unknown_quest") == false, "an unknown quest cannot start")
	_check(changedQuestIds.is_empty(), "an unknown quest emits no signal")
	_check(service.startQuest("pistoleros_regroup"), "the known quest starts")
	_check(changedQuestIds == ["pistoleros_regroup"], "starting emits once, got %s" % [changedQuestIds])
	_check(service.startQuest("pistoleros_regroup") == false, "a known quest cannot start twice")
	_check(changedQuestIds == ["pistoleros_regroup"], "a duplicate start emits no signal")


func testLinearProgress() -> void:
	print("\n--- Linear objective progress ---")
	_loadProgressCatalog()
	changedQuestIds.clear()
	_check(service.startQuest("pistoleros_regroup"), "the three-objective quest starts")
	var entry := _entryById(service.getQuestJournalEntries(), "pistoleros_regroup")
	_check(entry["status"] == "active", "a started quest is active")
	_check(entry["current_objectives"][0]["objective_id"] == "find_gwyneth", "the first objective is current")
	_check(entry["history"].is_empty(), "a started quest has no history")
	var markers: Array[Dictionary] = service.getCurrentMapMarkers()
	_check(markers.size() == 1 and markers[0]["objective_id"] == "find_gwyneth" and markers[0]["target_id"] == "Finch Pond", "the current objective produces its map marker")
	_check(markers[0]["icon"] == "quest_current", "markers use the quest_current icon")

	_check(!service.completeObjective("pistoleros_regroup", "regroup_camp"), "a non-current objective cannot complete")
	_check(!service.completeObjective("unknown_quest", "find_gwyneth"), "an unknown quest cannot complete")
	_check(changedQuestIds == ["pistoleros_regroup"], "rejected completions emit no signal")

	_check(service.completeObjective("pistoleros_regroup", "find_gwyneth"), "the current objective completes")
	entry = _entryById(service.getQuestJournalEntries(), "pistoleros_regroup")
	_check(entry["current_objectives"][0]["objective_id"] == "regroup_camp", "the next objective becomes current")
	_check(entry["history"].size() == 1 and entry["history"][0]["objective_id"] == "find_gwyneth", "completed history records the objective")
	_check(entry["history"][0]["text"] == "Found Gwyneth's trail", "history uses history_text")
	_check(service.getCurrentMapMarkers().is_empty(), "a targetless current objective produces no marker")

	_check(!service.completeObjective("pistoleros_regroup", "find_gwyneth"), "a completed objective cannot complete again")
	_check(!service.completeObjective("pistoleros_regroup", "reach_lazysprings"), "an out-of-order objective cannot complete")
	entry = _entryById(service.getQuestJournalEntries(), "pistoleros_regroup")
	_check(entry["current_objectives"][0]["objective_id"] == "regroup_camp" and entry["history"].size() == 1, "rejected completions leave state unchanged")

	_check(service.completeObjective("pistoleros_regroup", "regroup_camp"), "the second objective completes")
	markers = service.getCurrentMapMarkers()
	_check(markers.size() == 1 and markers[0]["target_id"] == "Lazysprings", "the third objective exposes its map target")

	_check(service.completeObjective("pistoleros_regroup", "reach_lazysprings"), "the final objective completes")
	entry = _entryById(service.getQuestJournalEntries(), "pistoleros_regroup")
	_check(entry["status"] == "completed", "the final objective completes the quest")
	_check(entry["current_objectives"].is_empty(), "a completed quest has no current objectives")
	_check(entry["history"].size() == 3, "all completed objectives remain in history")
	_check(entry["history"][2]["objective_id"] == "reach_lazysprings", "history preserves completion order")
	_check(service.getCurrentMapMarkers().is_empty(), "a completed quest produces no marker")
	_check(!service.completeObjective("pistoleros_regroup", "reach_lazysprings"), "a completed quest rejects further progress")
	_check(changedQuestIds.size() == 4, "start plus three completions emit four signals, got %d" % changedQuestIds.size())


func testNoUpcomingObjectives() -> void:
	print("\n--- Upcoming objectives stay hidden ---")
	_loadProgressCatalog()
	service.startQuest("pistoleros_regroup")
	var entry := _entryById(service.getQuestJournalEntries(), "pistoleros_regroup")
	_check(!str(entry).contains("Regroup at camp"), "the second objective text is not exposed")
	_check(!str(entry).contains("Reach Lazysprings"), "the third objective text is not exposed")
	service.completeObjective("pistoleros_regroup", "find_gwyneth")
	entry = _entryById(service.getQuestJournalEntries(), "pistoleros_regroup")
	_check(!str(entry).contains("Reach Lazysprings"), "the next future objective stays hidden after advancing")
	_check(str(entry).contains("Regroup at camp"), "the current objective becomes visible after advancing")


func testTargetlessObjective() -> void:
	print("\n--- Targetless objectives ---")
	var definition := _makeDefinition("targetless_quest", "Targetless", "No map target.", 0, [
		_makeObjective("look_around", "Look around", "Looked around", ""),
	])
	_check(service.loadCatalog(_makeCatalog([definition])), "the targetless catalog loads")
	service.startQuest("targetless_quest")
	var entry := _entryById(service.getQuestJournalEntries(), "targetless_quest")
	_check(entry["current_objectives"][0]["target_id"] == "", "a targetless objective exposes an empty target id")
	_check(int(entry["fund_target"]) == 0, "a quest without an authored fund projects a zero target")
	_check(service.getCurrentMapMarkers().is_empty(), "a targetless objective produces no marker")


func testDeterministicOrdering() -> void:
	print("\n--- Deterministic ordering ---")
	var questA := _makeDefinition("quest_a", "Quest A", "Summary.", 1, [_makeObjective("objective_a", "A next", "A history", "Alpha")])
	var questC := _makeDefinition("quest_c", "Quest C", "Summary.", 1, [_makeObjective("objective_c", "C next", "C history", "Beta")])
	var questB := _makeDefinition("quest_b", "Quest B", "Summary.", 2, [_makeObjective("objective_b", "B next", "B history", "")])
	_check(service.loadCatalog(_makeCatalog([questB, questC, questA])), "the out-of-order catalog loads")
	service.startQuest("quest_b")
	service.startQuest("quest_c")
	service.startQuest("quest_a")

	var entries: Array[Dictionary] = service.getQuestJournalEntries()
	_check(entries.size() == 3, "all known quests are projected")
	_check(entries[0]["quest_id"] == "quest_a" and entries[1]["quest_id"] == "quest_c" and entries[2]["quest_id"] == "quest_b", "entries sort by sort_order then quest_id, got %s" % [_questIds(entries)])
	var markers: Array[Dictionary] = service.getCurrentMapMarkers()
	_check(_questIds(markers) == ["quest_a", "quest_c"], "markers follow the same order and skip targetless objectives, got %s" % [_questIds(markers)])


func testProjectionIsolation() -> void:
	print("\n--- Projection isolation ---")
	_loadProgressCatalog()
	service.startQuest("pistoleros_regroup")
	var entries: Array[Dictionary] = service.getQuestJournalEntries()
	entries[0]["title"] = "Mutated"
	entries[0]["status"] = "completed"
	entries[0]["history"].append({ "objective_id": "fake", "text": "Fake" })
	entries[0]["current_objectives"][0]["objective_id"] = "fake"
	entries[0]["current_objectives"][0]["target_id"] = "Fake"
	var markers: Array[Dictionary] = service.getCurrentMapMarkers()
	markers[0]["target_id"] = "Fake"

	var freshEntry := _entryById(service.getQuestJournalEntries(), "pistoleros_regroup")
	_check(freshEntry["title"] == "Pistoleros Regroup", "mutating an entry does not change the title")
	_check(freshEntry["status"] == "active", "mutating an entry does not change the status")
	_check(freshEntry["history"].is_empty(), "mutating an entry's history does not change state")
	_check(freshEntry["current_objectives"][0]["objective_id"] == "find_gwyneth", "mutating the current objectives does not change state")
	var freshMarkers: Array[Dictionary] = service.getCurrentMapMarkers()
	_check(freshMarkers[0]["target_id"] == "Finch Pond", "mutating a marker does not change the target")


func testReloadClearsRuntimeState() -> void:
	print("\n--- Reload resets runtime state ---")
	var catalog := _progressCatalog()
	_check(service.loadCatalog(catalog), "the catalog loads")
	service.startQuest("pistoleros_regroup")
	_check(!service.getQuestJournalEntries().is_empty(), "the quest is known before reload")
	_check(service.loadCatalog(catalog), "the same catalog reloads")
	_check(service.isQuestDataAvailable(), "the reloaded catalog is available")
	_check(service.getQuestJournalEntries().is_empty(), "reloading clears known quests")
	_check(service.getCurrentMapMarkers().is_empty(), "reloading clears markers")
	_check(service.currentMainQuestLevel == { "level": 1, "rarity": "common" }, "currentMainQuestLevel is preserved")


## The versioned snapshot contract covers progression inputs, objective chains
## and New Game reset.
func testSnapshotRoundTrip() -> void:
	print("\n--- Save snapshot round trip ---")
	_check(service.loadCatalog(_progressCatalog()), "the progress catalog loads")
	_check(service.startQuest("pistoleros_regroup"), "the quest starts")
	_check(service.completeObjective("pistoleros_regroup", "find_gwyneth"), "the first objective completes")
	var snapshot: Dictionary = service.exportState()
	_check(snapshot.formatVersion == 2, "the snapshot carries the quest state format version")
	_check(snapshot.states["pistoleros_regroup"].completed_objective_ids == ["find_gwyneth"], "the snapshot records the completed objectives")
	_check(!snapshot.states["pistoleros_regroup"].has("current_objective_id"), "availability is derived, not persisted")

	var target = QuestsScript.new()
	_check(target.loadCatalog(_progressCatalog()), "a second service loads the same catalog")
	_check(target.importState(snapshot).success, "the snapshot imports")
	_check(target.exportState() == snapshot, "export/import/export is stable")
	_check(target.getCurrentObjectiveId("pistoleros_regroup") == "regroup_camp", "the restored objective is projected")

	var before: Dictionary = target.exportState()
	var invalidChain := snapshot.duplicate(true)
	invalidChain.states["pistoleros_regroup"].completed_objective_ids = ["find_gwyneth", "reach_lazysprings"]
	_check(target.importState(invalidChain).reason == "invalid_state", "a skipped prerequisite is rejected")
	_check(target.exportState() == before, "a rejected payload leaves quest state untouched")
	var unknownQuest := snapshot.duplicate(true)
	unknownQuest.states["missing_quest"] = { "status": "active", "completed_objective_ids": [] }
	_check(target.importState(unknownQuest).reason == "invalid_state", "an unknown quest id is rejected")
	var duplicateObjective := snapshot.duplicate(true)
	duplicateObjective.states["pistoleros_regroup"].completed_objective_ids = ["find_gwyneth", "find_gwyneth"]
	_check(target.importState(duplicateObjective).reason == "invalid_state", "a repeated completed objective is rejected")
	var emptyRarity := snapshot.duplicate(true)
	emptyRarity.currentMainQuestLevel = { "level": 1, "rarity": "" }
	_check(target.importState(emptyRarity).reason == "invalid_state", "an empty progression rarity is rejected")
	var legacyKey := snapshot.duplicate(true)
	legacyKey.states["pistoleros_regroup"].current_objective_id = "regroup_camp"
	_check(target.importState(legacyKey).reason == "invalid_state", "a version-2 payload rejects the legacy current-objective key")
	_check(target.exportState() == before, "no rejected payload committed anything")

	_check(target.completeObjective("pistoleros_regroup", "regroup_camp"), "the second objective completes")
	_check(target.completeObjective("pistoleros_regroup", "reach_lazysprings"), "the quest completes")
	var completed: Dictionary = target.exportState()
	_check(completed.states["pistoleros_regroup"].status == "completed", "the completed snapshot records the status")
	_check(completed.states["pistoleros_regroup"].completed_objective_ids.size() == 3, "the completed snapshot records every objective")
	_check(target.importState(completed).success, "the completed snapshot re-imports")
	var activeWithAllObjectives := completed.duplicate(true)
	activeWithAllObjectives.states["pistoleros_regroup"].status = "active"
	_check(target.importState(activeWithAllObjectives).reason == "invalid_state", "an active snapshot cannot contain every completed objective")
	var completedWithMissingObjective := snapshot.duplicate(true)
	completedWithMissingObjective.states["pistoleros_regroup"].status = "completed"
	_check(target.importState(completedWithMissingObjective).reason == "invalid_state", "a completed snapshot requires every objective")
	_check(target.exportState() == completed, "inconsistent statuses leave the completed state untouched")

	# Version-1 linear saves still import and re-export as version 2.
	var legacySnapshot := {
		"formatVersion": 1,
		"currentMainQuestLevel": { "level": 1, "rarity": "common" },
		"states": {
			"pistoleros_regroup": {
				"status": "active",
				"current_objective_id": "regroup_camp",
				"completed_objective_ids": ["find_gwyneth"],
			},
		},
	}
	target.resetForNewGame()
	_check(target.importState(legacySnapshot).success, "a version-1 snapshot imports")
	_check(target.getCurrentObjectiveId("pistoleros_regroup") == "regroup_camp", "the migrated objective is projected")
	_check(target.exportState().formatVersion == 2, "the migrated state exports as version 2")
	_check(!target.exportState().states["pistoleros_regroup"].has("current_objective_id"), "the migrated state drops the legacy key")
	var brokenLegacy := legacySnapshot.duplicate(true)
	brokenLegacy.states["pistoleros_regroup"].current_objective_id = "reach_lazysprings"
	_check(target.importState(brokenLegacy).reason == "invalid_state", "a version-1 snapshot that skips an objective is rejected")

	target.resetForNewGame()
	_check(target.exportState().states.is_empty(), "New Game clears quest progress")
	_check(target.exportState().currentMainQuestLevel == { "level": 1, "rarity": "common" }, "New Game restores the progression level")
	target.free()
	_check(service.importState(snapshot).success, "the live service keeps accepting valid snapshots")


## Prerequisite ids must resolve, stay acyclic and leave at least one entry
## objective.
func testPrerequisiteValidation() -> void:
	print("\n--- Prerequisite validation ---")
	var unknown := _makeDefinition("quest_p1", "Q", "S", 0, [
		_makeObjective("entry", "E", "E", ""),
		_makeObjective("next", "N", "N", "", ["missing"]),
	])
	_check(_hasError(unknown.validate(), "requires unknown objective"), "an unknown prerequisite is rejected")
	var selfReference := _makeDefinition("quest_p2", "Q", "S", 0, [
		_makeObjective("entry", "E", "E", ""),
		_makeObjective("loop", "L", "L", "", ["loop"]),
	])
	_check(_hasError(selfReference.validate(), "requires itself"), "a self prerequisite is rejected")
	var repeated := _makeDefinition("quest_p3", "Q", "S", 0, [
		_makeObjective("entry", "E", "E", ""),
		_makeObjective("next", "N", "N", "", ["entry", "entry"]),
	])
	_check(_hasError(repeated.validate(), "lists prerequisite"), "a repeated prerequisite is rejected")
	var cyclic := _makeDefinition("quest_p4", "Q", "S", 0, [
		_makeObjective("a", "A", "A", ""),
		_makeObjective("b", "B", "B", "", ["a"]),
		_makeObjective("c", "C", "C", "", ["b"]),
	])
	cyclic.objectives[0].prerequisite_objective_ids.assign(["c"])
	_check(_hasError(cyclic.validate(), "prerequisite cycle"), "a prerequisite cycle is rejected")
	var noEntry := _makeDefinition("quest_p5", "Q", "S", 0, [
		_makeObjective("a", "A", "A", "", ["b"]),
		_makeObjective("b", "B", "B", "", ["a"]),
	])
	_check(_hasError(noEntry.validate(), "has no entry objective"), "a quest without an entry objective is rejected")


## A fork exposes both branches, the join stays locked until both complete,
## either completion order works, and every targeted available objective
## publishes its own marker.
func testParallelAvailability() -> void:
	print("\n--- Parallel objectives and the join ---")
	var definition := _forkJoinDefinition()
	_check(service.loadCatalog(_makeCatalog([definition])), "the fork/join catalog loads")
	_check(service.startQuest("bank_fork"), "the fork quest starts")
	_check(service.getAvailableObjectiveIds("bank_fork") == ["arrive"], "only the entry objective is available")
	_check(service.completeObjective("bank_fork", "herbs") == false, "a branch cannot complete before the entry objective")
	_check(service.completeObjective("bank_fork", "brewery") == false, "the join cannot complete early")
	_check(service.completeObjective("bank_fork", "arrive"), "the entry objective completes")
	_check(service.getAvailableObjectiveIds("bank_fork") == ["herbs", "horses"], "both branches become available together, got %s" % [service.getAvailableObjectiveIds("bank_fork")])
	var availableObjectives: Array = service.getAvailableObjectives("bank_fork")
	_check(availableObjectives.size() == 2 and availableObjectives[0].objective_id == "herbs" and availableObjectives[1].objective_id == "horses", "available objective definitions keep authored order")
	_check(service.isObjectiveAvailable("bank_fork", "herbs") and service.isObjectiveAvailable("bank_fork", "horses"), "each branch is available")
	_check(!service.isObjectiveAvailable("bank_fork", "brewery"), "the join stays unavailable while either branch is open")
	_check(service.getCurrentObjectiveId("bank_fork") == "herbs", "the compatibility query returns the first available objective")
	var parallelEntry := _entryById(service.getQuestJournalEntries(), "bank_fork")
	var parallelObjectives: Array = parallelEntry["current_objectives"]
	_check(parallelObjectives.size() == 2, "the Journal projection carries both available objectives, got %d" % parallelObjectives.size())
	if parallelObjectives.size() == 2:
		_check(parallelObjectives[0]["objective_id"] == "herbs" and parallelObjectives[0]["target_id"] == "", "the herb branch keeps its authored order and has no map target")
		_check(parallelObjectives[1]["objective_id"] == "horses" and parallelObjectives[1]["target_id"] == "Clearwater Grove", "the ranch branch carries its authored target")
	var markers: Array[Dictionary] = service.getCurrentMapMarkers()
	_check(markers.size() == 1 and markers[0]["objective_id"] == "horses" and markers[0]["target_id"] == "Clearwater Grove", "only the targeted branch publishes a marker, got %s" % [markers])
	_check(service.completeObjective("bank_fork", "horses"), "the second branch completes first")
	_check(!service.isObjectiveAvailable("bank_fork", "brewery"), "the join waits for the other branch")
	var midForkSave: Dictionary = service.exportState()
	var midForkRestore = QuestsScript.new()
	_check(midForkRestore.loadCatalog(_makeCatalog([definition])), "the mid-fork catalog loads for restore")
	_check(midForkRestore.importState(midForkSave).success, "an active mid-fork snapshot imports")
	_check(midForkRestore.getAvailableObjectiveIds("bank_fork") == ["herbs"], "restore preserves the unfinished branch")
	_check(!midForkRestore.isObjectiveAvailable("bank_fork", "brewery"), "restore keeps the join locked")
	_check(midForkRestore.getQuestJournalEntries()[0]["status"] == "active", "a partially complete fork stays active after restore")
	midForkRestore.free()
	_check(service.completeObjective("bank_fork", "herbs"), "the first branch completes second")
	_check(service.isObjectiveAvailable("bank_fork", "brewery"), "the join unlocks once both branches complete")
	_check(service.completeObjective("bank_fork", "brewery"), "the join completes")
	_check(service.getQuestJournalEntries()[0]["status"] == "completed", "the fork quest completes with the join")
	_check(service.completeObjective("bank_fork", "brewery") == false, "a completed objective cannot complete twice")
	_check(service.getAvailableObjectiveIds("bank_fork").is_empty(), "a completed quest has no available objective")

	# The mirrored completion order reaches the same story state.
	var reverse = QuestsScript.new()
	_check(reverse.loadCatalog(_makeCatalog([definition])), "the fork catalog loads in a second service")
	reverse.startQuest("bank_fork")
	reverse.completeObjective("bank_fork", "arrive")
	reverse.completeObjective("bank_fork", "herbs")
	reverse.completeObjective("bank_fork", "horses")
	reverse.completeObjective("bank_fork", "brewery")
	var forwardEntry := _entryById(service.getQuestJournalEntries(), "bank_fork")
	var reverseEntry := _entryById(reverse.getQuestJournalEntries(), "bank_fork")
	_check(forwardEntry["status"] == reverseEntry["status"] and forwardEntry["history"].size() == reverseEntry["history"].size(), "either completion order reaches the same quest state")
	_check(reverseEntry["history"][1]["objective_id"] == "herbs" and reverseEntry["history"][2]["objective_id"] == "horses", "history keeps completion order")
	reverse.free()

	var parallelSave: Dictionary = service.exportState()
	var restored = QuestsScript.new()
	_check(restored.loadCatalog(_makeCatalog([definition])), "the fork catalog loads for the restore")
	_check(restored.importState(parallelSave).success, "a parallel completion order imports")
	_check(restored.getQuestJournalEntries()[0]["status"] == "completed", "the restored fork quest stays completed")
	restored.free()


func testCompatibilityAPI() -> void:
	print("\n--- First-available compatibility API ---")
	_check(service.loadCatalog(_makeCatalog([_forkJoinDefinition()])), "the compatibility catalog loads")
	service.startQuest("bank_fork")
	service.completeObjective("bank_fork", "arrive")
	_check(service.getCurrentObjectiveId("bank_fork") == "herbs", "the compatibility query selects the first available objective")
	_check(service.isCurrentObjective("bank_fork", "herbs") and service.isCurrentObjective("bank_fork", "horses"), "the availability alias accepts every available objective")
	_check(!service.completeCurrentObjective("bank_fork", "horses"), "the compatibility command rejects a later available objective")
	_check(service.completeCurrentObjective("bank_fork", "herbs"), "the compatibility command completes the first available objective")
	_check(service.getCurrentObjectiveId("bank_fork") == "horses", "the next available objective becomes the compatibility target")
	_check(service.completeCurrentObjective("bank_fork", "horses"), "the compatibility command follows the remaining branch")


## Authored money rewards are part of completion: without a live Party service a
## paid objective stays incomplete instead of recording a payout that never
## happened.
func testRewardCompletion() -> void:
	print("\n--- Authored objective rewards ---")
	var definition := _makeDefinition("reward_quest", "Reward", "Reward fixture.", 0, [
		_makeObjective("entry", "Enter", "Entered", ""),
	])
	definition.objectives[0].reward_money = 100
	definition.objectives[0].rewards.assign([
		_makeReward("item", "paregoric", 2),
		_makeReward("resource", "gold_nugget", 3),
		_makeReward("legendary", "widowmaker", 1),
	])
	_check(service.loadCatalog(_makeCatalog([definition])), "the reward catalog loads")
	_check(service.startQuest("reward_quest"), "the reward quest starts")
	_check(service.getObjectiveRewardMoney("reward_quest", "entry") == 100, "the authored reward is exposed read-only")
	_check(service.getObjectiveRewards("reward_quest", "entry") == [
		{ "kind": "item", "definition_id": "paregoric", "quantity": 2 },
		{ "kind": "resource", "definition_id": "gold_nugget", "quantity": 3 },
		{ "kind": "legendary", "definition_id": "widowmaker", "quantity": 1 },
	], "the authored item rewards are projected read-only")
	var projected: Array = service.getObjectiveRewards("reward_quest", "entry")
	projected[0]["quantity"] = 99
	_check(service.getObjectiveRewards("reward_quest", "entry")[0]["quantity"] == 2, "the reward projection cannot mutate authored data")
	_check(service.getObjectiveRewards("missing_quest", "entry").is_empty(), "an unknown quest projects no rewards")
	_check(service.getObjectiveRewards("reward_quest", "missing_objective").is_empty(), "an unknown objective projects no rewards")
	_check(!service.completeObjective("reward_quest", "entry"), "a reward cannot complete without the live Party service")
	_check(!service.isObjectiveCompleted("reward_quest", "entry"), "a rejected reward leaves the objective incomplete")
	var entry := _entryById(service.getQuestJournalEntries(), "reward_quest")
	_check(entry["current_objectives"].size() == 1, "the rejected completion keeps the objective available")


func testFundObjectiveCompletion() -> void:
	print("\n--- Fund objective completion ---")
	var catalog = load("res://Data/Quests/QuestCatalog.tres")
	_check(service.loadCatalog(catalog), "the production catalog reloads for the fund test")
	_check(service.startQuest("bank_robbery"), "the Bank Robbery starts for the fund test")
	for objectiveId in ["arrive_in_lazysprings", "plan_the_continental_robbery"]:
		_check(service.completeObjective("bank_robbery", objectiveId), "the fund test completes %s" % objectiveId)
	var stub := FundStub.new()
	service.fundProvider = stub
	stub.balance = 199
	var below: Dictionary = service.tryCompleteFundObjective("bank_robbery")
	_check(!bool(below.get("success", true)) and str(below.get("reason", "")) == "fund_below_target", "a fund below the target does not complete the objective")
	_check(!service.isObjectiveCompleted("bank_robbery", "raise_robbery_funds"), "the fund objective stays incomplete below the target")
	stub.balance = 200
	var reached: Dictionary = service.tryCompleteFundObjective("bank_robbery")
	_check(bool(reached.get("success", false)) and str(reached.get("objective_id", "")) == "raise_robbery_funds", "reaching the target completes the authored fund objective")
	_check(service.isObjectiveCompleted("bank_robbery", "raise_robbery_funds"), "the fund objective is recorded as completed")
	var repeated: Dictionary = service.tryCompleteFundObjective("bank_robbery")
	_check(!bool(repeated.get("success", true)), "a repeated conversion cannot complete the objective twice")
	var noFund: Dictionary = service.tryCompleteFundObjective("pistoleros_regroup")
	_check(!bool(noFund.get("success", true)) and str(noFund.get("reason", "")) == "no_fund_objective", "a quest without a fund objective is rejected")
	service.fundProvider = null
	stub.free()


func _forkJoinDefinition() -> QuestDefinition:
	return _makeDefinition("bank_fork", "Bank Fork", "Fork/join fixture.", 0, [
		_makeObjective("arrive", "Arrive", "Arrived", "Lazysprings"),
		_makeObjective("herbs", "Gather herbs", "Gathered herbs", "", ["arrive"]),
		_makeObjective("horses", "Get horses", "Got horses", "Clearwater Grove", ["arrive"]),
		_makeObjective("brewery", "Meet at the brewery", "Met at the brewery", "Lazysprings", ["herbs", "horses"]),
	])


func _loadSingleQuestCatalog() -> void:
	_check(service.loadCatalog(_makeCatalog([_singleObjectiveDefinition()])), "the single-quest catalog loads")


func _loadProgressCatalog() -> void:
	_check(service.loadCatalog(_progressCatalog()), "the progress catalog loads")


func _singleObjectiveDefinition() -> QuestDefinition:
	return _makeDefinition("pistoleros_regroup", "Pistoleros Regroup", "Regroup the gang.", 0, [
		_makeObjective("find_gwyneth", "Find Gwyneth", "Found Gwyneth's trail", "Finch Pond"),
	])


func _progressCatalog() -> QuestCatalog:
	var definition := _makeDefinition("pistoleros_regroup", "Pistoleros Regroup", "Regroup the gang.", 0, [
		_makeObjective("find_gwyneth", "Find Gwyneth", "Found Gwyneth's trail", "Finch Pond"),
		_makeObjective("regroup_camp", "Regroup at camp", "Regrouped at camp", "", ["find_gwyneth"]),
		_makeObjective("reach_lazysprings", "Reach Lazysprings", "Reached Lazysprings", "Lazysprings", ["regroup_camp"]),
	])
	return _makeCatalog([definition])


func _makeObjective(objectiveId: String, objectiveText: String, historyText: String, mapTargetId: String, prerequisites: Array = []) -> QuestObjectiveDefinition:
	var objective = QuestObjectiveDefinitionScript.new()
	objective.objective_id = objectiveId
	objective.objective_text = objectiveText
	objective.history_text = historyText
	objective.map_target_id = mapTargetId
	objective.prerequisite_objective_ids.assign(prerequisites)
	return objective


func _makeReward(kind: String, definitionId: String, quantity: int) -> Dictionary:
	return { "kind": kind, "definition_id": definitionId, "quantity": quantity }


func _makeDefinition(questId: String, title: String, summary: String, sortOrder: int, objectives: Array) -> QuestDefinition:
	var definition = QuestDefinitionScript.new()
	definition.quest_id = questId
	definition.title = title
	definition.summary = summary
	definition.sort_order = sortOrder
	definition.objectives.assign(objectives)
	return definition


func _makeCatalog(definitions: Array) -> QuestCatalog:
	var catalog = QuestCatalogScript.new()
	catalog.definitions.assign(definitions)
	return catalog


func _entryById(entries: Array[Dictionary], questId: String) -> Dictionary:
	for entry in entries:
		if entry["quest_id"] == questId:
			return entry
	return {}


func _definitionById(catalog: QuestCatalog, questId: String) -> QuestDefinition:
	for definition in catalog.definitions:
		if definition != null and definition.quest_id == questId:
			return definition
	return null


func _questIds(items: Array[Dictionary]) -> Array:
	var ids := []
	for item in items:
		ids.append(item["quest_id"])
	return ids


func _hasError(errors: Array[String], fragment: String) -> bool:
	for error in errors:
		if error.contains(fragment):
			return true
	return false


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	printerr("CHECK FAILED: ", message)
