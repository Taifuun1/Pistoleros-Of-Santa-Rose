extends Node

## Scene-run validation for authored item/resource/legendary quest rewards
## (Docs/System Design/Journal/Quests.md, Phase B item 8). Uses the real Party,
## Quests, Locations and ItemGeneration autoloads so Trail gating, capacity and
## atomic grants are proven end to end.

const QuestObjectiveDefinitionScript = preload("res://Data/Quests/QuestObjectiveDefinition.gd")
const QuestDefinitionScript = preload("res://Data/Quests/QuestDefinition.gd")
const QuestCatalogScript = preload("res://Data/Quests/QuestCatalog.gd")
const LegendaryDataScript = preload("res://Data/Items/LegendaryData.gd")
const QUEST_ID := "reward_fixture"

var failures := 0


func _ready() -> void:
	_testCombinedRewardsAndOffTrail()
	_testFullInventoryAtomic()
	_testMoneyOnlyIndependent()
	_cleanup()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _testCombinedRewardsAndOffTrail() -> void:
	print("--- Item, resource and legendary rewards (Off Trail then On Trail) ---")
	_check(_setup(_fullRewardSet(), 75, false), "the fixture catalog loads and starts Off Trail")
	_check(!Quests.completeObjective(QUEST_ID, "claim_rewards"), "an Off-Trail reward objective cannot complete")
	_check(int(Party.money) == 25, "the Off-Trail refusal credits no money")
	_check(Party.inventory.is_empty(), "the Off-Trail refusal grants no items")
	_check(!Quests.isObjectiveCompleted(QUEST_ID, "claim_rewards"), "the refused objective stays incomplete")
	_check(Quests.isObjectiveAvailable(QUEST_ID, "claim_rewards"), "the refused objective remains available")
	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	_check(Quests.completeObjective(QUEST_ID, "claim_rewards"), "the reward objective completes once On Trail")
	_check(int(Party.money) == 100, "money is credited with the item rewards, got %d" % int(Party.money))
	var paregoric := _entriesByDefinition("paregoric")
	_check(paregoric.size() == 1 and int(paregoric[0].get("quantity", 0)) == 2, "the consumable reward stack is granted")
	var gold := _entriesByDefinition("gold_nugget")
	_check(gold.size() == 1 and int(gold[0].get("quantity", 0)) == 3, "the resource reward stack is granted")
	var legendaries := _entriesByDefinition("widowmaker")
	_check(legendaries.size() == 1 and str(legendaries[0].get("name", "")) == "Widowmaker", "the legendary weapon reward is granted")
	var legendaryData = LegendaryDataScript.new()
	var authoredLegendary: Dictionary = legendaryData.legendaries.get("widowmaker", {})
	legendaryData.free()
	_check(!authoredLegendary.is_empty(), "the fixture legendary has an authored definition")
	if legendaries.size() == 1 and !authoredLegendary.is_empty():
		var legendary: Dictionary = legendaries[0]
		_check(str(legendary.get("name", "")) == str(authoredLegendary.get("name", "")), "the legendary keeps its authored name")
		_check(str(legendary.get("itemType", "")) == str(authoredLegendary.get("itemType", "")) and str(legendary.get("rarity", "")) == "legendary", "the legendary keeps its authored gear identity and legendary rarity")
		_check(legendary.get("stats", {}) == authoredLegendary.get("stats", {}), "the legendary preserves every authored stat without copying a balance literal")
		_check(str(legendary.get("instanceId", "")).begins_with("item_"), "the legendary receives a Party instance id")
	_check(Party.inventory.size() == 3, "all three reward payloads occupy their own entries, got %d" % Party.inventory.size())
	_check(Quests.getQuestJournalEntries()[0].get("status", "") == "completed", "completing the objective completes the fixture quest")
	var inventoryBefore: Array = Party.inventory.duplicate(true)
	var moneyBefore: int = int(Party.money)
	_check(!Quests.completeObjective(QUEST_ID, "claim_rewards"), "a duplicate completion is rejected")
	_check(Party.inventory == inventoryBefore and int(Party.money) == moneyBefore, "a duplicate completion grants nothing")
	Locations.enterTown("Lazysprings")

func _testFullInventoryAtomic() -> void:
	print("\n--- Full inventory: no partial reward or money ---")
	_check(_setup(_fullRewardSet(), 75, true), "the full-inventory fixture starts On Trail")
	_fillInventory(24)
	var inventoryBefore: Array = Party.inventory.duplicate(true)
	var moneyBefore: int = int(Party.money)
	var counterBefore: int = int(Party._nextInstanceNumber)
	_check(!Quests.completeObjective(QUEST_ID, "claim_rewards"), "a full inventory refuses the reward completion")
	_check(Party.inventory == inventoryBefore, "the full-inventory refusal leaves every carried entry unchanged")
	_check(int(Party.money) == moneyBefore, "the full-inventory refusal credits no money")
	_check(int(Party._nextInstanceNumber) == counterBefore, "the full-inventory refusal allocates no instance ids")
	_check(!Quests.isObjectiveCompleted(QUEST_ID, "claim_rewards"), "the refused objective stays incomplete")

	Party.inventory.pop_back()
	Party.inventory.pop_back()
	var partialBefore: Array = Party.inventory.duplicate(true)
	var partialMoney: int = int(Party.money)
	_check(!Quests.completeObjective(QUEST_ID, "claim_rewards"), "only two free slots cannot fit three reward payloads")
	_check(Party.inventory == partialBefore and int(Party.money) == partialMoney, "a partial-capacity refusal is atomic")
	_check(!Quests.isObjectiveCompleted(QUEST_ID, "claim_rewards"), "the partial-capacity objective stays incomplete")

	Party.inventory.pop_back()
	_check(Quests.completeObjective(QUEST_ID, "claim_rewards"), "three free slots accept every reward payload")
	_check(int(Party.money) == moneyBefore + 75, "money is credited once with the accepted items")
	_check(Party.inventory.size() == 24, "the accepted rewards fill the freed slots, got %d" % Party.inventory.size())
	_check(_entriesByDefinition("paregoric").size() == 1 and _entriesByDefinition("gold_nugget").size() == 1 and _entriesByDefinition("widowmaker").size() == 1, "every reward payload landed after capacity was freed")
	Locations.enterTown("Lazysprings")


func _testMoneyOnlyIndependent() -> void:
	print("\n--- Money-only rewards ignore inventory capacity ---")
	_check(_setup([], 50, true), "the money-only fixture starts On Trail")
	_fillInventory(24)
	var inventoryBefore: Array = Party.inventory.duplicate(true)
	var moneyBefore: int = int(Party.money)
	_check(Quests.completeObjective(QUEST_ID, "claim_rewards"), "a money-only reward completes with a full inventory")
	_check(int(Party.money) == moneyBefore + 50, "the money-only reward credits its amount")
	_check(Party.inventory == inventoryBefore, "a money-only reward does not change the full inventory")
	Locations.enterTown("Lazysprings")


func _setup(rewards: Array, moneyAmount: int, onTrail: bool) -> bool:
	Party.resetForNewGame()
	Quests.resetForNewGame()
	Locations.resetForNewGame()
	QuestFund.resetForNewGame()
	Party.setInventoryManagementAllowed(true)
	Party.inventory = []
	Party._nextInstanceNumber = 1
	Party.money = 25
	var objective = QuestObjectiveDefinitionScript.new()
	objective.objective_id = "claim_rewards"
	objective.objective_text = "Claim the reward."
	objective.history_text = "Claimed the reward."
	objective.reward_money = moneyAmount
	objective.rewards.assign(rewards)
	var definition = QuestDefinitionScript.new()
	definition.quest_id = QUEST_ID
	definition.title = "Reward Fixture"
	definition.summary = "Quest reward integration fixture."
	definition.sort_order = 0
	definition.objectives.assign([objective])
	var catalog = QuestCatalogScript.new()
	catalog.definitions.assign([definition])
	if !Quests.loadCatalog(catalog):
		return false
	if onTrail:
		Locations.enterTown("Lazysprings")
		Locations.startTrail()
	return Quests.startQuest(QUEST_ID)


func _fullRewardSet() -> Array:
	return [
		{ "kind": "item", "definition_id": "paregoric", "quantity": 2 },
		{ "kind": "resource", "definition_id": "gold_nugget", "quantity": 3 },
		{ "kind": "legendary", "definition_id": "widowmaker", "quantity": 1 },
	]


func _fillInventory(count: int) -> void:
	Party.inventory = []
	for index in count:
		Party.inventory.append({
			"instanceId": "filler_%d" % index,
			"definitionId": "frontier_cache_map",
			"itemType": "map",
			"quantity": 1,
		})


func _entriesByDefinition(definitionId: String) -> Array:
	var entries := []
	for entryValue in Party.inventory:
		if entryValue is Dictionary and str((entryValue as Dictionary).get("definitionId", "")) == definitionId:
			entries.append(entryValue)
	return entries


func _cleanup() -> void:
	Quests.loadCatalog(load("res://Data/Quests/QuestCatalog.tres"))
	Party.resetForNewGame()
	Quests.resetForNewGame()
	Locations.resetForNewGame()
	QuestFund.resetForNewGame()


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
