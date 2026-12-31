extends Node

## Scene-run validation for atomic event transactions and reward refusal.

const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const ResolverScript = preload("res://Events/EventOutcomeResolver.gd")
const ZoneCatalogScript = preload("res://Overworld/OverworldZoneCatalog.gd")
const CAMP_LOOT_TABLE := "res://Data/Shootout/LootTables/KipleyWildsWeaponOrEquipment.gd"
const CAMP_LOOT_TABLE_SCRIPT = preload("res://Data/Shootout/LootTables/KipleyWildsWeaponOrEquipment.gd")
const OUTLAW_ENCOUNTER := "res://Data/Shootout/Encounters/KipleyWildsOutlaw.gd"

var failures := 0
var inventorySignals := 0
var moneySignals := 0


func _ready() -> void:
	Party.inventoryChanged.connect(func(): inventorySignals += 1)
	Party.moneyChanged.connect(func(): moneySignals += 1)
	_testFittingAtomicLoot()
	_testRangedLootTransaction()
	_testLootTableTransaction()
	_testSequenceTransactionMergeAndAffordability()
	_testRandomBranchSequence()
	_testSequenceInjuryThenEncounterRetry()
	_testOffTrailAndManagementRefusal()
	_testCapacityRefusalAndMoneyOnly()
	_testResourceLossAcrossStacks()
	_testCostAndGainInOneTransaction()
	_testMalformedTransactions()
	_cleanup()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _testFittingAtomicLoot() -> void:
	print("--- Fitting loot transaction ---")
	_reset()
	var beforeCash: int = inventorySignals
	var beforeMoneySignals: int = moneySignals
	var result: Dictionary = Party.applyEventTransaction(_lootTransaction(11, 1))
	_check(
		result.success and Party.money == 36 and Party.inventory.size() == 1,
		"money and item commit together"
	)
	_check(
		inventorySignals == beforeCash + 1 and moneySignals == beforeMoneySignals + 1,
		"both affected signals emit once"
	)
	_check(
		(
			Party.inventory.size() == 1
			and Party.inventory[0].definitionId == "paregoric"
			and Party.inventory[0].quantity == 1
		),
		"the complete stackable lands in inventory"
	)


func _testRangedLootTransaction() -> void:
	print("--- Ranged event loot transaction ---")
	_reset()
	var rng := RandomNumberGenerator.new()
	rng.seed = 8713
	var resolver = ResolverScript.new()
	var outcome := {
		"kind": "loot",
		"items":
		[{"kind": "resource", "definition_id": "bee_balm", "quantity": {"min": 1, "max": 3}}],
	}
	var prepared: Dictionary = resolver.prepare({"outcome": outcome}, {"rng": rng, "party": Party})
	_check(bool(prepared.success), "a ranged resource stack prepares successfully")
	if !bool(prepared.success):
		return
	var rolled := int(prepared.transaction.items[0].quantity)
	var result: Dictionary = Party.applyEventTransaction(prepared.transaction)
	_check(
		rolled >= 1 and rolled <= 3 and bool(result.success),
		"the rolled quantity stays in range and commits"
	)
	_check(
		Party.getResourceQuantity("bee_balm") == rolled,
		"Party receives the exact held quantity without rerolling"
	)


func _testLootTableTransaction() -> void:
	print("--- Table-backed event loot transaction ---")
	_reset()
	var rng := RandomNumberGenerator.new()
	rng.seed = 66421
	var resolver = ResolverScript.new()
	var prepared: Dictionary = resolver.prepare(
		{"outcome": {"kind": "loot", "table": CAMP_LOOT_TABLE}},
		{"rng": rng, "zoneId": "kipley_wilds", "party": Party}
	)
	_check(bool(prepared.success), "the camp loot table prepares an event transaction")
	if !bool(prepared.success):
		return
	var result: Dictionary = Party.applyEventTransaction(prepared.transaction)
	_check(
		bool(result.success) and Party.money == 25 + int(prepared.transaction.money),
		"the rolled table money commits exactly once"
	)
	var tableHolder = CAMP_LOOT_TABLE_SCRIPT.new()
	var expectedItems := int(tableHolder.data.get("rolls", 0))
	tableHolder.free()
	_check(
		(
			Party.inventory.size() == expectedItems
			and expectedItems > 0
			and Party.inventory.all(func(item): return ["weapon", "equipment"].has(str(item.get("itemType", ""))))
		),
		"every generated gear roll enters inventory through the atomic event transaction"
	)


func _testSequenceTransactionMergeAndAffordability() -> void:
	print("\n--- Sequence transaction merge and combined affordability ---")
	_reset()
	_addResources("pelt", 1)
	var resolver = ResolverScript.new()
	var choice := {
		"id": "sequence_cost_gain",
		"outcome":
		{
			"kind": "sequence",
			"outcomes":
			[
				{"kind": "resource_loss", "resources": [{"definition_id": "pelt", "quantity": 1}]},
				{"kind": "loot", "money": 11, "items": [{"kind": "item", "definition_id": "paregoric", "quantity": 1}]},
			],
		},
	}
	var prepared: Dictionary = resolver.prepare(choice, {"party": Party})
	_check(bool(prepared.success), "a sequence cost and gain prepares successfully")
	if bool(prepared.success):
		_check(
			(
				int(prepared.transaction.money) == 11
				and (prepared.transaction.items as Array).size() == 1
				and (prepared.transaction.consume_resources as Array).size() == 1
			),
			"sequence preparation merges the cost and gain into one transaction"
		)
		var result: Dictionary = Party.applyEventTransaction(prepared.transaction)
		_check(
			(
				bool(result.success)
				and Party.money == 36
				and Party.getResourceQuantity("pelt") == 0
				and Party.inventory.size() == 1
			),
			"the merged sequence transaction commits atomically"
		)
	_reset()
	_addResources("pelt", 1)
	var unaffordable := {
		"outcome":
		{
			"kind": "sequence",
			"outcomes":
			[
				{"kind": "resource_loss", "resources": [{"definition_id": "pelt", "quantity": 1}]},
				{
					"kind": "trade",
					"resources": [{"definition_id": "pelt", "quantity": 1}],
					"modifier_id": "steady_hands",
					"scope": "party",
					"shootouts": 1,
				},
			],
		},
	}
	var refused: Dictionary = resolver.prepare(unaffordable, {"party": Party})
	_check(
		!bool(refused.success) and str(refused.reason) == "insufficient_resources",
		"a sequence whose children are individually affordable but jointly unaffordable is rejected"
	)
	_reset()
	_addResources("pelt", 2)
	var affordable: Dictionary = resolver.prepare(unaffordable, {"party": Party})
	_check(
		(
			bool(affordable.success)
			and (affordable.transaction.consume_resources as Array).size() == 1
			and int(affordable.transaction.consume_resources[0].quantity) == 2
			and (affordable.transaction.modifiers as Array).size() == 1
		),
		"combined resource costs aggregate into one canonical entry"
	)


func _testRandomBranchSequence() -> void:
	print("\n--- Random branch selection of a sequence outcome ---")
	_reset()
	Party.party["Walker Langley"]["injuryDamage"] = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 44109
	var resolver = ResolverScript.new()
	var choice := {
		"id": "random_sequence",
		"outcome":
		{
			"kind": "random",
			"outcomes":
			[
				{
					"id": "meadow_sting",
					"weight": 1,
					"result_text": "Stung, but fed.",
					"outcome":
					{
						"kind": "sequence",
						"outcomes":
						[
							{"kind": "loot", "money": 5},
							{"kind": "injury", "amount": 1},
						],
					},
				},
				{
					"id": "meadow_scrape",
					"weight": 1,
					"result_text": "Scraped, but paid.",
					"outcome":
					{
						"kind": "sequence",
						"outcomes":
						[
							{"kind": "loot", "money": 7},
							{"kind": "injury", "amount": 2},
						],
					},
				},
			],
		},
	}
	var context := {"rng": rng, "party": Party, "locations": Locations}
	var prepared: Dictionary = resolver.prepare(choice, context)
	_check(bool(prepared.success), "a selected random sequence branch prepares")
	if !bool(prepared.success):
		return
	var branchId := str(prepared.get("random_outcome_id", ""))
	var expectedMoney := 5 if branchId == "meadow_sting" else 7
	var expectedInjury := 1 if branchId == "meadow_sting" else 2
	_check(
		(
			str(prepared.kind) == "sequence"
			and (branchId == "meadow_sting" or branchId == "meadow_scrape")
			and int(prepared.transaction.money) == expectedMoney
		),
		"the selected branch fixes its merged sequence transaction"
	)
	var committed: Dictionary = resolver.commitSequence("random_sequence", prepared, context)
	_check(
		(
			bool(committed.success)
			and Party.money == 25 + expectedMoney
			and int(Party.party["Walker Langley"]["injuryDamage"]) == expectedInjury
		),
		"the random sequence branch commits its loot and injury once"
	)


func _testSequenceInjuryThenEncounterRetry() -> void:
	print("\n--- Sequence injury and Shootout retry safety ---")
	_reset()
	Party.party["Walker Langley"]["injuryDamage"] = 0
	var launches := []
	var launchResults := [false, true]
	var launch := func(request):
		launches.append(request)
		return bool(launchResults[launches.size() - 1])
	var resolver = ResolverScript.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 77123
	var choice := {
		"id": "ambush",
		"outcome":
		{
			"kind": "sequence",
			"outcomes":
			[
				{"kind": "injury", "amount": 2},
				{"kind": "encounter", "encounter": OUTLAW_ENCOUNTER, "zoneId": "kipley_wilds"},
			],
		},
	}
	var context := {
		"party": Party,
		"locations": Locations,
		"zoneCatalog": ZoneCatalogScript.new(),
		"rng": rng,
		"launchEncounter": launch,
		"origin": {"sceneKey": "overworld"},
		"trailState": Locations.exportState(),
		"progression": {},
		"source_id": "test:ambush",
		"surface": "overworld",
	}
	var prepared: Dictionary = resolver.prepare(choice, context)
	_check(
		(bool(prepared.success) and str(prepared.kind) == "sequence" and !prepared.has("transaction")),
		"an injury plus Shootout sequence prepares without a party transaction"
	)
	var refused: Dictionary = resolver.commitSequence("ambush", prepared, context)
	_check(
		(
			!bool(refused.success)
			and str(refused.reason) == "launch_failed"
			and int(Party.party["Walker Langley"]["injuryDamage"]) == 2
			and launches.size() == 1
		),
		"the injury applies before the refused Shootout launch"
	)
	var retried: Dictionary = resolver.commitSequence("ambush", prepared, context)
	_check(
		(
			bool(retried.success)
			and bool(retried.launched)
			and launches.size() == 2
			and int(Party.party["Walker Langley"]["injuryDamage"]) == 2
		),
		"retrying the held sequence launches once without reapplying the injury"
	)
	_check(
		(
			launches.size() == 2
			and launches[1].isValid()
			and str(launches[1].source) == "overworld_event"
		),
		"the sequence builds a validated Shootout request on success"
	)
	_check(
		(retried.results as Array).size() == 2 and str(retried.results[0].kind) == "injury",
		"the sequence result reports the non-transaction child outcomes in order"
	)


func _testOffTrailAndManagementRefusal() -> void:
	print("\n--- Trail and management refusal ---")
	_reset()
	Locations.resetForNewGame()
	var before: Dictionary = Party.exportState()
	var signalsBefore := [inventorySignals, moneySignals]
	var result: Dictionary = Party.applyEventTransaction(_lootTransaction(11, 1))
	_check(!result.success and result.reason == "off_trail", "Off-Trail transactions are refused")
	_check(
		(
			Party.exportState() == before
			and inventorySignals == signalsBefore[0]
			and moneySignals == signalsBefore[1]
		),
		"Off-Trail refusal mutates and signals nothing"
	)

	_reset()
	Party.setInventoryManagementAllowed(false)
	var blocked: Dictionary = Party.applyEventTransaction(_lootTransaction(11, 1))
	_check(
		!blocked.success and blocked.reason == "management_unavailable",
		"blocked inventory scenes refuse event transactions"
	)
	_check(Party.money == 25 and Party.inventory.is_empty(), "management refusal changes nothing")


func _testCapacityRefusalAndMoneyOnly() -> void:
	print("\n--- Capacity refusal and money-only transaction ---")
	_reset()
	_fillInventory()
	var before: Dictionary = Party.exportState()
	var signalsBefore := [inventorySignals, moneySignals]
	var refused: Dictionary = Party.applyEventTransaction(_lootTransaction(11, 1))
	_check(
		!refused.success and refused.reason == "insufficient_capacity",
		"a fitting item check rejects the whole bundle"
	)
	_check(
		(
			Party.exportState() == before
			and inventorySignals == signalsBefore[0]
			and moneySignals == signalsBefore[1]
		),
		"capacity refusal preserves inventory, money, ids and signals"
	)
	_check(int(refused.money) == 0, "a refused reward credits no money")

	var moneyOnly: Dictionary = (
		Party
		. applyEventTransaction(
			{
				"money": 11,
				"items": [],
				"consume_resources": [],
				"modifiers": [],
			}
		)
	)
	_check(
		moneyOnly.success and Party.money == 36 and Party.inventory.size() == 24,
		"money-only rewards still fit a full inventory"
	)


func _testResourceLossAcrossStacks() -> void:
	print("\n--- Resource loss across split stacks ---")
	_reset()
	_addResources("pelt", 5)
	_check(
		Party.getResourceQuantity("pelt") == 5 and Party.inventory.size() == 2,
		"five pelts occupy two stacks"
	)
	var loss: Dictionary = (
		Party
		. applyEventTransaction(
			{
				"money": 0,
				"items": [],
				"consume_resources": [{"definition_id": "pelt", "quantity": 3}],
				"modifiers": [],
			}
		)
	)
	_check(
		loss.success and Party.getResourceQuantity("pelt") == 2,
		"resource loss removes the exact quantity across stacks"
	)
	_check(
		(loss.consumed as Array).size() == 1 and int(loss.consumed[0].quantity) == 3,
		"the result reports the consumed aggregate"
	)
	var before: Dictionary = Party.exportState()
	var insufficient: Dictionary = (
		Party
		. applyEventTransaction(
			{
				"money": 0,
				"items": [],
				"consume_resources": [{"definition_id": "pelt", "quantity": 3}],
				"modifiers": [],
			}
		)
	)
	_check(
		!insufficient.success and insufficient.reason == "insufficient_resources",
		"insufficient resources reject the whole loss"
	)
	_check(Party.exportState() == before, "failed resource loss changes no stack")


func _testCostAndGainInOneTransaction() -> void:
	print("\n--- Cost and gain use one candidate state ---")
	_reset()
	_fillInventory()
	var catalog = ItemCatalogScript.new()
	var pelt = catalog.makeStackable("pelt", 1)
	pelt["instanceId"] = "full_pelt"
	Party.inventory[23] = pelt
	var result: Dictionary = (
		Party
		. applyEventTransaction(
			{
				"money": 0,
				"items": [catalog.makeStackable("paregoric", 1)],
				"consume_resources": [{"definition_id": "pelt", "quantity": 1}],
				"modifiers": [],
			}
		)
	)
	_check(
		result.success and Party.inventory.size() == 24,
		"consuming a whole stack frees capacity for the gained item in one commit"
	)
	_check(Party.getResourceQuantity("pelt") == 0, "the consumed resource is removed")
	var itemFound := false
	for entry in Party.inventory:
		if str(entry.get("definitionId", "")) == "paregoric":
			itemFound = true
	_check(itemFound, "the gained item replaces the consumed stack")
	if catalog is Node:
		catalog.free()


func _testMalformedTransactions() -> void:
	print("\n--- Malformed transaction validation ---")
	_reset()
	var cases := [
		{},
		{"money": -1, "items": [], "consume_resources": [], "modifiers": []},
		{"money": 0, "items": [], "consume_resources": [], "modifiers": []},
		{"money": 1, "items": [], "consume_resources": [], "modifiers": [{}]},
		{"money": 1, "items": [], "consume_resources": [], "modifiers": [], "extra": true},
		{
			"money": 0,
			"items": [{"definitionId": "missing"}],
			"consume_resources": [],
			"modifiers": []
		},
		{
			"money": 0,
			"items": [],
			"consume_resources": [{"definition_id": "paregoric", "quantity": 1}],
			"modifiers": []
		},
	]
	var before: Dictionary = Party.exportState()
	for index in cases.size():
		var result: Dictionary = Party.applyEventTransaction(cases[index])
		_check(!result.success, "malformed transaction %d is rejected" % index)
	_check(Party.exportState() == before, "malformed transactions mutate nothing")


func _reset() -> void:
	Party.resetForNewGame()
	Locations.resetForNewGame()
	Locations.enterTown("Lazysprings")
	Locations.startTrail()
	Party.setInventoryManagementAllowed(true)
	Party.inventory = []
	Party._nextInstanceNumber = 1
	Party.money = 25


func _lootTransaction(money: int, paregoricCount: int) -> Dictionary:
	var catalog = ItemCatalogScript.new()
	var items := []
	if paregoricCount > 0:
		items.append(catalog.makeStackable("paregoric", paregoricCount))
	if catalog is Node:
		catalog.free()
	return {"money": money, "items": items, "consume_resources": [], "modifiers": []}


func _addResources(definitionId: String, quantity: int) -> void:
	var catalog = ItemCatalogScript.new()
	var result: Dictionary = Party.addItems([catalog.makeStackable(definitionId, quantity)])
	if catalog is Node:
		catalog.free()
	if !bool(result.get("success", false)):
		_check(false, "test resource '%s' could not be added" % definitionId)


func _fillInventory() -> void:
	Party.inventory = []
	for index in 24:
		(
			Party
			. inventory
			. append(
				{
					"instanceId": "filler_%d" % index,
					"definitionId": "frontier_cache_map",
					"itemType": "map",
					"quantity": 1,
				}
			)
		)


func _cleanup() -> void:
	Party.resetForNewGame()
	Locations.resetForNewGame()


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
