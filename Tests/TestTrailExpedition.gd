extends Node

## Scene-run validation for the Bank Robbery quest economy (Docs/System Design/
## Bank Robbery Implementation Plan.md): the separate quest fund, the Trail
## expedition lifecycle, the Trail Return conversion, the herb minigame payout,
## the single authored money reward and Off-Trail blocking. Run as
## TestTrailExpedition.tscn because these services are autoloads.

const HerbPickingScene = preload("res://Minigames/Herb Picking/HerbPicking.tscn")
const ClearwaterGroveExpeditionPlanScript = preload("res://Data/Location Generation/ClearwaterGroveExpeditionPlan.gd")
const HerbDataScript = preload("res://Data/Herbs/HerbData.gd")
const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const TrailReturnScene = preload("res://UI/Trail Return/TrailReturn.tscn")
const QUEST_ID := "bank_robbery"
const CATALOG_PATH := "res://Data/Quests/QuestCatalog.tres"
const EXPEDITION_IDS := ["ClearwaterGroveExpedition1", "ClearwaterGroveExpedition2", "ClearwaterGroveExpedition3"]

var failures := 0


## A Party stand-in that rejects the grant, so the Trail Return rollback path can
## be verified without filling the real inventory.
class FailingParty:
	extends Node

	var calls := 0

	func applyLoot(_loot) -> Dictionary:
		calls += 1
		return { "success": false, "reason": "invalid_item" }


func _ready() -> void:
	await _run()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _run() -> void:
	_testOffTrailBlocking()
	_testFundCommands()
	await _testExpeditionLifecycle()
	await _testResourceTrailReturn()
	await _testTrailEndDiscardsExpedition()
	await _testRejectedPartyGrantRollsBack()
	await _testHerbMinigamePayout()
	await _testFundObjectiveCompletion()
	await _testBankReward()
	await _testOffTrailRewardBlocked()
	print("\n--- Final cleanup ---")
	_resetSession()
	TrailExpedition.partyProvider = null
	TrailExpedition.fundProvider = null
	TrailExpedition.locationsProvider = null


func _resetSession() -> bool:
	Party.resetForNewGame()
	Quests.resetForNewGame()
	Locations.resetForNewGame()
	TrailExpedition.resetForNewGame()
	QuestFund.resetForNewGame()
	return Quests.loadCatalog(load(CATALOG_PATH))


func _startTrail() -> void:
	Locations.enterTown("Lazysprings")
	Locations.startTrail()


func _herbResultVariant(base: Dictionary, changes: Dictionary) -> Dictionary:
	var result := base.duplicate(true)
	for key in changes:
		result[key] = changes[key]
	return result


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)


func _testOffTrailBlocking() -> void:
	print("--- Off-Trail blocking ---")
	_check(_resetSession(), "the production catalog loads")
	_check(!bool(QuestFund.addFromTrailLoot(QUEST_ID, 50, "herb_gathering").success), "a quest fund cannot be raised Off Trail")
	var recorded: Dictionary = TrailExpedition.recordLoot(QUEST_ID, 5, "herb_gathering")
	_check(!bool(recorded.get("success", true)) and str(recorded.get("reason", "")) == "no_expedition", "no loot can be recorded without an expedition")
	var started: Dictionary = TrailExpedition.startExpedition(QUEST_ID, 7, EXPEDITION_IDS)
	_check(!bool(started.get("success", true)) and str(started.get("reason", "")) == "off_trail", "an expedition cannot seed Off Trail")
	var confirmed: Dictionary = TrailExpedition.confirmTrailReturn()
	_check(!bool(confirmed.get("success", true)) and str(confirmed.get("reason", "")) == "no_expedition", "there is no Trail Return to confirm Off Trail")
	_check(QuestFund.getFund(QUEST_ID) == 0, "a blocked Off-Trail payout leaves the fund empty")


func _testFundCommands() -> void:
	print("\n--- Quest fund commands ---")
	_check(_resetSession(), "the catalog reloads")
	_startTrail()
	_check(int(QuestFund.getFund(QUEST_ID)) == 0, "a new session starts with an empty fund")
	var added: Dictionary = QuestFund.addFromTrailLoot(QUEST_ID, 40, "herb_gathering")
	_check(bool(added.get("success", false)) and int(QuestFund.getFund(QUEST_ID)) == 40, "On-Trail trail loot raises the fund")
	_check(!bool(QuestFund.addFromTrailLoot(QUEST_ID, 0, "herb_gathering").success), "a zero amount is rejected")
	_check(!bool(QuestFund.addFromTrailLoot("not an id", 5, "herb_gathering").success), "an invalid quest id is rejected")
	_check(!bool(QuestFund.addFromTrailLoot(QUEST_ID, 5, "  ").success), "an empty loot source is rejected")
	var spent: Dictionary = QuestFund.spend(QUEST_ID, 15)
	_check(bool(spent.get("success", false)) and QuestFund.getFund(QUEST_ID) == 25, "spending debits the fund")
	_check(!bool(QuestFund.spend(QUEST_ID, 1000).success), "an overspend is rejected")
	_check(QuestFund.getFund(QUEST_ID) == 25, "a rejected spend leaves the balance untouched")
	Locations.enterTown("Lazysprings")
	_check(!bool(QuestFund.addFromTrailLoot(QUEST_ID, 5, "herb_gathering").success), "the fund stops accepting trail loot once the Trail ends")


func _testExpeditionLifecycle() -> void:
	print("\n--- Expedition lifecycle and the Trail Return ---")
	_check(_resetSession(), "the catalog reloads")
	_startTrail()
	var started: Dictionary = TrailExpedition.startExpedition(QUEST_ID, 4242, EXPEDITION_IDS)
	_check(bool(started.get("success", false)), "a Trail departure seeds an expedition: %s" % str(started))
	_check(TrailExpedition.getExpeditionSeed() == 4242, "the expedition keeps its deterministic seed")
	_check(TrailExpedition.getReturnTownId() == "Lazysprings", "the expedition records its return Town")
	_check(TrailExpedition.getExpeditionLocationIds() == EXPEDITION_IDS, "the generated Location ids are kept in order")
	_check(str(TrailExpedition.startExpedition(QUEST_ID, 4243, EXPEDITION_IDS).get("reason", "")) == "already_active", "a second expedition cannot replace the active one")
	_check(str(TrailExpedition.startExpedition(QUEST_ID, -1, EXPEDITION_IDS).get("reason", "")) == "invalid_seed", "a negative seed is rejected")
	_check(str(TrailExpedition.startExpedition(QUEST_ID, 1, []).get("reason", "")) == "invalid_locations", "an empty Location set is rejected")
	_check(str(TrailExpedition.startExpedition(QUEST_ID, 1, ["A", "A"]).get("reason", "")) == "invalid_locations", "duplicate Location ids are rejected")

	var firstId := str(EXPEDITION_IDS[0])
	var visited: Dictionary = TrailExpedition.markLocationVisited(firstId)
	_check(bool(visited.get("success", false)) and bool(visited.get("changed", false)), "a generated Location can be marked visited")
	_check(!bool(TrailExpedition.markLocationVisited(firstId).get("changed", true)), "marking it visited again is idempotent")
	var cleared: Dictionary = TrailExpedition.markLocationCleared(firstId)
	_check(bool(cleared.get("success", false)) and TrailExpedition.isLocationCleared(firstId), "a generated Location can be cleared")
	_check(TrailExpedition.isLocationVisited(firstId), "clearing a Location also marks it visited")
	_check(str(TrailExpedition.markLocationVisited("Unknown Trail").get("reason", "")) == "unknown_location", "an unknown Location is rejected")

	_check(bool(TrailExpedition.recordLoot(QUEST_ID, 30, "herb_gathering").success), "quest loot is recorded for the Trail Return")
	_check(bool(TrailExpedition.recordLoot("", 4, "trail_loot").success), "normal loot is recorded for the Party")
	_check(str(TrailExpedition.recordLoot("pistoleros_regroup", 5, "herb_gathering").get("reason", "")) == "wrong_quest", "loot cannot be tagged with another quest")
	_check(TrailExpedition.getPendingLootTotal(QUEST_ID) == 30 and TrailExpedition.getPendingLootTotal("") == 4, "pending loot is grouped per bucket")

	_check(str(TrailExpedition.confirmTrailReturn({ "townId": "Snakeflats" }).get("reason", "")) == "wrong_town", "another Town cannot confirm this Trail Return")
	_check(QuestFund.getFund(QUEST_ID) == 0, "a rejected Trail Return pays nothing")
	var moneyBefore: int = int(Party.money)
	var confirmed: Dictionary = TrailExpedition.confirmTrailReturn({ "townId": "Lazysprings" })
	_check(bool(confirmed.get("success", false)), "the Trail Return confirms: %s" % str(confirmed))
	_check(QuestFund.getFund(QUEST_ID) == 30, "quest loot converted one-to-one into fund units")
	_check(int(Party.money) == moneyBefore + 4, "normal loot became Party money")
	_check(!TrailExpedition.hasExpedition(), "a confirmed Trail Return ends the expedition")
	_check(str(TrailExpedition.confirmTrailReturn().get("reason", "")) == "no_expedition", "a confirmed Trail Return cannot pay out twice")
	_check(QuestFund.getFund(QUEST_ID) == 30 and int(Party.money) == moneyBefore + 4, "the duplicate confirmation changed nothing")
	_check(Locations.isOnTrail(), "the confirmation itself does not end the Trail")
	Locations.enterTown("Lazysprings")
	_check(!Locations.isOnTrail(), "entering the return Town ends the Trail")


func _addResource(definitionId: String, quantity: int) -> bool:
	var catalog = ItemCatalogScript.new()
	var result: Dictionary = Party.addItems([catalog.makeStackable(definitionId, quantity)])
	return bool(result.get("success", false))


func _testResourceTrailReturn() -> void:
	print("\n--- Trail Return resource conversion ---")
	_check(_resetSession(), "the catalog reloads")
	_check(_addResource("rock", 2) and _addResource("gold_nugget", 2), "resources are stocked before the Off-Trail refusal")
	var offTrailInventory: Array = Party.inventory.duplicate(true)
	var offTrailMoney: int = int(Party.money)
	var offTrail: Dictionary = TrailExpedition.confirmTrailReturn({ "townId": "Lazysprings" })
	_check(str(offTrail.get("reason", "")) == "off_trail", "an Off-Trail resource return is refused")
	_check(Party.inventory == offTrailInventory and int(Party.money) == offTrailMoney, "the Off-Trail refusal removes and pays nothing")

	_check(_resetSession(), "the catalog reloads")
	_startTrail()
	_check(_addResource("rock", 3) and _addResource("soil", 2), "rock and soil are stocked for cleanup")
	var overworld = load("res://Overworld/Overworld.gd").new()
	_check(overworld._shouldOfferTrailReturn("Lazysprings", true), "the Town entry offers the resource return before entering vendors")
	_check(overworld._shouldOfferTrailReturn("Snakeflats", true), "any Town entry offers carried resource cleanup")
	_check(!overworld._shouldOfferTrailReturn("Lazysprings", false), "a non-town Location never offers a Trail Return")
	overworld.free()
	var cleanupMoney: int = int(Party.money)
	var cleanup: Dictionary = TrailExpedition.confirmTrailReturn({ "townId": "Lazysprings" })
	_check(bool(cleanup.get("success", false)), "a rock/soil-only return is a valid cleanup: %s" % str(cleanup))
	_check(int(cleanup.get("resource_money", -1)) == 0 and int(cleanup.get("party_money", -1)) == 0, "rock and soil are removed with zero reward")
	_check(int(Party.money) == cleanupMoney, "the rock/soil cleanup leaves Party money unchanged")
	_check(Party.getResourceQuantity("rock") == 0 and Party.getResourceQuantity("soil") == 0, "every rock and soil stack is removed")
	var cleanupInventory: Array = Party.inventory.duplicate(true)
	var repeatedCleanup: Dictionary = TrailExpedition.confirmTrailReturn({ "townId": "Lazysprings" })
	_check(!bool(repeatedCleanup.get("success", true)), "the cleanup return cannot be confirmed twice")
	_check(Party.inventory == cleanupInventory and int(Party.money) == cleanupMoney, "the repeated cleanup changes nothing")

	_check(_resetSession(), "the catalog reloads")
	_startTrail()
	var mixedCounts := {
		"gold_nugget": 2,
		"tiny_gold_nugget": 1,
		"emerald": 1,
		"rose_quartz": 1,
		"golden_alexander": 1,
		"pelt": 1,
		"rock": 2,
		"soil": 1,
	}
	for definitionId in mixedCounts:
		_check(_addResource(str(definitionId), int(mixedCounts[definitionId])), "'%s' is stocked for the mixed return" % definitionId)
	var screen = TrailReturnScene.instantiate()
	screen.townId = "Lazysprings"
	add_child(screen)
	await get_tree().process_frame
	var summaryText: String = str(screen.summaryLabel.get_parsed_text())
	_check(summaryText.contains("Gold nugget: 2 (+2 Party money)"), "the rewards screen lists converted gold value: %s" % summaryText)
	_check(summaryText.contains("Rock: 2 (removed, no reward)"), "the rewards screen shows rock cleanup with no reward: %s" % summaryText)
	_check(screen.statusLabel.text.contains("7 Party money"), "the rewards screen total counts convertible resources only: %s" % screen.statusLabel.text)
	var mixedMoney: int = int(Party.money)
	screen.confirm()
	var screenResult: Dictionary = screen.last_result
	await get_tree().process_frame
	_check(bool(screenResult.get("success", false)), "the rewards screen confirms the mixed return: %s" % str(screenResult))
	_check(int(screenResult.get("resource_money", -1)) == 7 and int(screenResult.get("party_money", -1)) == 7, "both gold types and every other convertible unit pay once")
	_check(int(Party.money) == mixedMoney + 7, "Party money rises by exactly the convertible total")
	_check(Party.getTrailResourceSummary().get("hasResources", true) == false, "the return removes every resource stack")
	var mixedInventory: Array = Party.inventory.duplicate(true)
	var repeatedMixed: Dictionary = TrailExpedition.confirmTrailReturn({ "townId": "Lazysprings" })
	_check(!bool(repeatedMixed.get("success", true)), "the mixed return cannot pay twice")
	_check(Party.inventory == mixedInventory and int(Party.money) == mixedMoney + 7, "the repeated mixed return changes nothing")

	_check(_resetSession(), "the catalog reloads")
	_startTrail()
	_check(bool(TrailExpedition.startExpedition(QUEST_ID, 818, EXPEDITION_IDS).get("success", false)), "an expedition seeds for the combined return")
	TrailExpedition.recordLoot(QUEST_ID, 5, "herb_gathering")
	TrailExpedition.recordLoot("", 2, "trail_loot")
	_check(_addResource("emerald", 1) and _addResource("tiny_gold_nugget", 1) and _addResource("rock", 1), "Party resources are stocked alongside expedition loot")
	var combinedMoney: int = int(Party.money)
	var combinedFund: int = int(QuestFund.getFund(QUEST_ID))
	var combined: Dictionary = TrailExpedition.confirmTrailReturn({ "townId": "Lazysprings" })
	_check(bool(combined.get("success", false)), "the combined return converts expedition loot and resources: %s" % str(combined))
	_check(int(QuestFund.getFund(QUEST_ID)) == combinedFund + 5, "quest-tagged loot still reaches the fund")
	_check(int(Party.money) == combinedMoney + 4, "pending Party loot and convertible resources pay once each")
	_check(Party.getTrailResourceSummary().get("hasResources", true) == false, "the combined return removes all resource stacks")
	_check(!TrailExpedition.hasExpedition(), "the combined return ends the expedition")
	Locations.enterTown("Lazysprings")


func _testTrailEndDiscardsExpedition() -> void:
	print("\n--- Ending the Trail discards the expedition ---")
	_check(_resetSession(), "the catalog reloads")
	_startTrail()
	TrailExpedition.startExpedition(QUEST_ID, 555, EXPEDITION_IDS)
	TrailExpedition.markLocationCleared(str(EXPEDITION_IDS[1]))
	TrailExpedition.recordLoot(QUEST_ID, 9, "herb_gathering")
	Locations.enterTown("Lazysprings")
	_check(!TrailExpedition.hasExpedition(), "ending the Trail removes the generated expedition")
	_check(QuestFund.getFund(QUEST_ID) == 0, "an unconfirmed expedition pays nothing when the Trail ends")
	_startTrail()
	var next: Dictionary = TrailExpedition.startExpedition(QUEST_ID, 556, ["ClearwaterGroveExpedition1", "ClearwaterGroveExpedition2", "ClearwaterGroveExpedition3"])
	_check(bool(next.get("success", false)), "the next expedition seeds from the next deterministic seed")
	_check(!TrailExpedition.isLocationCleared(str(EXPEDITION_IDS[1])), "a new expedition never carries a cleared Location forward")
	_check(TrailExpedition.getPendingLoot().is_empty(), "a new expedition starts with no pending Trail Return loot")
	Locations.enterTown("Lazysprings")


func _testRejectedPartyGrantRollsBack() -> void:
	print("\n--- A rejected Party grant rolls the conversion back ---")
	_check(_resetSession(), "the catalog reloads")
	_startTrail()
	TrailExpedition.startExpedition(QUEST_ID, 606, EXPEDITION_IDS)
	TrailExpedition.recordLoot(QUEST_ID, 20, "herb_gathering")
	TrailExpedition.recordLoot("", 6, "trail_loot")
	var failing := FailingParty.new()
	add_child(failing)
	TrailExpedition.partyProvider = failing
	var confirmed: Dictionary = TrailExpedition.confirmTrailReturn()
	_check(!bool(confirmed.get("success", true)) and str(confirmed.get("reason", "")) == "invalid_item", "the rejected Party grant fails the conversion")
	_check(failing.calls == 1, "the Party grant was attempted once")
	_check(QuestFund.getFund(QUEST_ID) == 0, "the fund rollback leaves no converted units behind")
	_check(TrailExpedition.hasExpedition() and TrailExpedition.getPendingLootTotal(QUEST_ID) == 20, "the expedition and its pending loot survive a rejected conversion")
	TrailExpedition.partyProvider = null
	failing.queue_free()
	Locations.enterTown("Lazysprings")



func _testHerbMinigamePayout() -> void:
	print("\n--- Clean Cut herb harvest payout ---")
	_check(_resetSession(), "the catalog reloads")
	_startTrail()
	var plan: Array = ClearwaterGroveExpeditionPlanScript.buildDescriptors(707)
	var seeded: Dictionary = TrailExpedition.startExpedition(QUEST_ID, 707, plan)
	_check(bool(seeded.get("success", false)), "the herb expedition seeds its descriptors: %s" % str(seeded))
	var descriptor: Dictionary = plan[0]
	var locationId := str(descriptor.location_id)
	var session = TrailExpedition.getSession(locationId)
	_check(session != null, "the expedition owns its generated session")
	if session == null:
		return
	var sourceId := "%s|0,0|3,4" % session.instanceId
	session.setChunkRecord(Vector2i.ZERO, {
		"interactables": {
			sourceId: {
				"tile": Vector2i(3, 4),
				"name": "Golden Alexander",
				"type": "Herbs",
				"definitionId": "Golden Alexander",
				"herbId": "golden_alexander",
				"harvested": false,
			},
		},
	})
	var moneyBefore: int = int(Party.money)
	var fundBefore: int = QuestFund.getFund(QUEST_ID)

	var minigame = HerbPickingScene.instantiate()
	var sourceSeed := HerbDataScript.sourceSeed(str(session.instanceId), sourceId)
	minigame.configure({
		"sourceId": sourceId, "sessionId": session.instanceId, "herbId": "golden_alexander",
		"questId": QUEST_ID, "seed": sourceSeed, "baseYield": 4, "maximumQualityBonus": 8,
	})
	add_child(minigame)
	await get_tree().process_frame
	var results := []
	minigame.finished.connect(func(result): results.append(result))
	for index in 4:
		minigame._marker = float(minigame._bands[minigame._cutIndex])
		minigame._resolveCut()
		if index < 3:
			minigame._startCut()
	await get_tree().process_frame
	_check(results.size() == 1, "Clean Cut emits exactly one result")
	var result: Dictionary = results[0] if results.size() == 1 else {}
	_check(int(result.get("quality", -1)) == 8, "four perfect cuts reach the maximum quality, got %s" % str(result.get("quality")))
	_check(int(result.get("quantity", 0)) == 12, "the bounded yield is 4 base + 8 quality, got %s" % str(result.get("quantity")))
	_check(str(result.get("sourceId", "")) == sourceId and str(result.get("sessionId", "")) == str(session.instanceId), "the result carries the persistent source identity")
	_check(int(result.get("resultSeed", -1)) == sourceSeed, "the result carries the deterministic source seed")
	_check(int(Party.money) == moneyBefore and QuestFund.getFund(QUEST_ID) == fundBefore, "the minigame never writes money, points or the fund")
	minigame.queue_free()
	await get_tree().process_frame

	var malformed := [
		["an unknown source", _herbResultVariant(result, { "sourceId": "%s|0,0|9,9" % session.instanceId })],
		["a wrong session", _herbResultVariant(result, { "sessionId": "other:session" })],
		["a wrong quest", _herbResultVariant(result, { "questId": "pistoleros_regroup" })],
		["a mismatched herb", _herbResultVariant(result, { "herbId": "scarlet_sage" })],
		["a wrong result seed", _herbResultVariant(result, { "resultSeed": sourceSeed + 1 })],
		["an excessive quality", _herbResultVariant(result, { "quality": 9 })],
		["a mismatched quantity", _herbResultVariant(result, { "quantity": 13 })],
		["a zero quantity", _herbResultVariant(result, { "quantity": 0 })],
		["a non-integer quality", _herbResultVariant(result, { "quality": 8.0 })],
		["an extra result field", _herbResultVariant(result, { "extra": true })],
		["an empty source", _herbResultVariant(result, { "sourceId": "" })],
	]
	var pendingBefore: int = TrailExpedition.getPendingLootTotal(QUEST_ID)
	for caseValue in malformed:
		var case: Array = caseValue
		var refused: Dictionary = TrailExpedition.commitHerbHarvest(locationId, case[1])
		_check(!bool(refused.get("success", true)) and str(refused.get("reason", "")) in ["invalid_result", "wrong_quest", "wrong_session", "source_herb_mismatch", "invalid_quality", "invalid_quantity", "invalid_result_seed", "invalid_source", "unknown_source"], "%s is refused with a specific reason, got %s" % [str(case[0]), str(refused.get("reason", ""))])
	_check(TrailExpedition.getPendingLootTotal(QUEST_ID) == pendingBefore, "malformed results queue no loot")
	_check(!session.isHarvested(sourceId), "malformed results leave the source available")
	var recordEntry: Dictionary = session.getChunkRecord(Vector2i.ZERO).interactables[sourceId]
	recordEntry["type"] = "Flowers"
	var notHerb: Dictionary = TrailExpedition.commitHerbHarvest(locationId, result)
	_check(!bool(notHerb.get("success", true)) and str(notHerb.get("reason", "")) == "not_herb", "a non-herb generated source is refused as not_herb")
	recordEntry["type"] = "Herbs"
	recordEntry["herbId"] = "scarlet_sage"
	var unknownHerb: Dictionary = TrailExpedition.commitHerbHarvest(
		locationId, _herbResultVariant(result, { "herbId": "scarlet_sage" }))
	_check(!bool(unknownHerb.get("success", true)) and str(unknownHerb.get("reason", "")) == "unknown_herb", "an unknown herb definition is refused as unknown_herb")
	recordEntry["herbId"] = "golden_alexander"
	_check(TrailExpedition.getPendingLootTotal(QUEST_ID) == pendingBefore, "an unknown herb queues no loot")
	var unknownLocation: Dictionary = TrailExpedition.commitHerbHarvest("Unknown Trail", result)
	_check(str(unknownLocation.get("reason", "")) == "unknown_location", "an unknown expedition Location is refused")

	var committed: Dictionary = TrailExpedition.commitHerbHarvest(locationId, result)
	_check(bool(committed.get("success", false)), "the owner commits the bounded result: %s" % str(committed))
	_check(TrailExpedition.getPendingLootTotal(QUEST_ID) == 12, "the harvested units wait for the Trail Return")
	var pendingLoot: Array = TrailExpedition.getPendingLoot()
	_check(not pendingLoot.is_empty() and str(pendingLoot[pendingLoot.size() - 1].get("definition_id", "")) == "golden_alexander", "pending herb loot records the picked herb resource")
	_check(session.isHarvested(sourceId), "the source is depleted by the same command")
	var duplicate: Dictionary = TrailExpedition.commitHerbHarvest(locationId, result)
	_check(!bool(duplicate.get("success", true)) and str(duplicate.get("reason", "")) == "already_harvested", "a duplicate result pays nothing")
	_check(TrailExpedition.getPendingLootTotal(QUEST_ID) == 12, "the duplicate leaves the pending loot unchanged")

	# A cancelled harvest consumes nothing and leaves the source available.
	var cancelled := [false]
	var cancelledGame = HerbPickingScene.instantiate()
	cancelledGame.configure({
		"sourceId": "another|source", "sessionId": session.instanceId, "herbId": "golden_alexander",
		"questId": QUEST_ID, "seed": 56,
	})
	add_child(cancelledGame)
	await get_tree().process_frame
	cancelledGame.cancelled.connect(func(): cancelled[0] = true)
	cancelledGame.cancel()
	_check(cancelled[0], "cancelling before completion emits cancelled")
	_check(!session.isHarvested("another|source"), "a cancelled harvest leaves the source available")
	cancelledGame.queue_free()
	await get_tree().process_frame
	Locations.enterTown("Lazysprings")


func _testFundObjectiveCompletion() -> void:
	print("\n--- Fund objective completion on Trail Return ---")
	var fundTarget: int = int(Quests.getQuestFundTarget(QUEST_ID))
	_check(fundTarget > 0, "the authored Bank Robbery fund target is positive")
	_check(_resetSession(), "the catalog reloads")
	_startTrail()
	_check(Quests.startQuest(QUEST_ID), "Bank Robbery starts for the fund objective")
	for objectiveId in ["arrive_in_lazysprings", "plan_the_continental_robbery"]:
		_check(Quests.completeObjective(QUEST_ID, objectiveId), "the fund objective test completes %s" % objectiveId)
	_check(bool(TrailExpedition.startExpedition(QUEST_ID, 909, EXPEDITION_IDS).get("success", false)), "the first fund expedition seeds")
	TrailExpedition.recordLoot(QUEST_ID, fundTarget - 1, "herb_picking")
	var below: Dictionary = TrailExpedition.confirmTrailReturn({ "townId": "Lazysprings" })
	_check(bool(below.get("success", false)), "the 199-unit return converts")
	_check(QuestFund.getFund(QUEST_ID) == fundTarget - 1, "the fund holds the converted units one short of the reciprocal target")
	_check(!Quests.isObjectiveCompleted(QUEST_ID, "raise_robbery_funds"), "a return below the target leaves the fund objective incomplete")
	_check((below.get("fund_objectives", []) as Array).is_empty(), "no fund objective is reported below the target")

	_check(bool(TrailExpedition.startExpedition(QUEST_ID, 910, EXPEDITION_IDS).get("success", false)), "the second fund expedition seeds")
	TrailExpedition.recordLoot(QUEST_ID, 1, "herb_picking")
	var reached: Dictionary = TrailExpedition.confirmTrailReturn({ "townId": "Lazysprings" })
	_check(bool(reached.get("success", false)), "the reaching return converts")
	_check(QuestFund.getFund(QUEST_ID) == fundTarget, "the fund reaches the reciprocal objective target")
	_check(Quests.isObjectiveCompleted(QUEST_ID, "raise_robbery_funds"), "reaching the target completes raise_robbery_funds")
	_check((reached.get("fund_objectives", []) as Array).has(QUEST_ID), "the conversion reports the completed fund objective")
	var targetBeforeRepeat := int(QuestFund.getFund(QUEST_ID))
	var repeated: Dictionary = TrailExpedition.confirmTrailReturn({ "townId": "Lazysprings" })
	_check(!bool(repeated.get("success", true)), "the confirmed return cannot repeat")
	_check(QuestFund.getFund(QUEST_ID) == targetBeforeRepeat, "a repeated confirmation pays nothing")
	Locations.enterTown("Lazysprings")


func _testBankReward() -> void:
	print("\n--- The single authored Bank Robbery reward ---")
	_check(_resetSession(), "the catalog reloads")
	_startTrail()
	_check(Quests.startQuest(QUEST_ID), "Bank Robbery starts")
	for objectiveId in ["arrive_in_lazysprings", "plan_the_continental_robbery", "raise_robbery_funds", "get_horses_from_texas_freedom", "prepare_for_snakeflats", "travel_to_snakeflats"]:
		_check(Quests.completeObjective(QUEST_ID, objectiveId), "the reward test completes %s" % objectiveId)
	var moneyBefore: int = int(Party.money)
	var expectedReward: int = int(Quests.getObjectiveRewardMoney(QUEST_ID, "rob_the_snakeflats_bank"))
	_check(expectedReward > 0, "the Bank Robbery reward definition exposes a positive payout")
	_check(Quests.completeObjective(QUEST_ID, "rob_the_snakeflats_bank"), "the bank robbery objective completes On Trail")
	_check(int(Party.money) == moneyBefore + expectedReward, "the bank robbery pays its authored objective payout once, got %d" % (int(Party.money) - moneyBefore))
	_check(!Quests.completeObjective(QUEST_ID, "rob_the_snakeflats_bank"), "a duplicate completion is rejected")
	_check(int(Party.money) == moneyBefore + expectedReward, "a duplicate completion pays nothing")
	_check(Quests.completeObjective(QUEST_ID, "escape_snakeflats"), "a later objective completes")
	_check(int(Party.money) - moneyBefore == expectedReward, "no other Bank Robbery objective pays money")
	Locations.enterTown("Lazysprings")


func _testOffTrailRewardBlocked() -> void:
	print("\n--- Off-Trail reward gating ---")
	_check(_resetSession(), "the catalog reloads")
	_startTrail()
	Quests.startQuest(QUEST_ID)
	for objectiveId in ["arrive_in_lazysprings", "plan_the_continental_robbery", "raise_robbery_funds", "get_horses_from_texas_freedom", "prepare_for_snakeflats", "travel_to_snakeflats"]:
		Quests.completeObjective(QUEST_ID, objectiveId)
	Locations.enterTown("Lazysprings")
	var moneyBefore: int = int(Party.money)
	_check(!Quests.completeObjective(QUEST_ID, "rob_the_snakeflats_bank"), "an Off-Trail reward completion is refused")
	_check(int(Party.money) == moneyBefore, "a refused Off-Trail completion pays nothing")
	_check(!Quests.isObjectiveCompleted(QUEST_ID, "rob_the_snakeflats_bank"), "the refused objective stays incomplete")
