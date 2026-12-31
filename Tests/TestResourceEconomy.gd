extends Node

## Scene-run validation for authored resources, static herbs and the single
## minigame-attempt conversion command.
## Run with: godot --headless --path . res://Tests/TestResourceEconomy.tscn

const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const ResourceConversionScript = preload("res://Globals/ResourceConversion.gd")
const HerbDataScript = preload("res://Data/Herbs/HerbData.gd")
const ClearwaterExpedition = preload("res://Data/Location Generation/ClearwaterGroveExpedition.gd")
const PanningScript = preload("res://Minigames/Gold Rush/Panning.gd")
const PanningScene = preload("res://Minigames/Gold Rush/Panning.tscn")

const NEW_HERBS := ["bee_balm", "st_johns_wort", "yarrow"]
const EXPECTED_RESOURCES := [
	"gold_nugget", "tiny_gold_nugget", "golden_alexander", "bee_balm",
	"st_johns_wort", "yarrow", "rock", "soil", "emerald", "sapphire",
	"morganite", "rose_quartz", "pelt", "shovel",
]

var failures := 0
var party: Node
var locations: Node
var trailExpedition: Node


func _ready() -> void:
	party = get_node_or_null("/root/Party")
	locations = get_node_or_null("/root/Locations")
	trailExpedition = get_node_or_null("/root/TrailExpedition")
	_check(party != null and locations != null and trailExpedition != null, "the Party, Locations and TrailExpedition autoloads are available")
	if party == null or locations == null or trailExpedition == null:
		get_tree().quit(1)
		return
	party.resetForNewGame()
	locations.resetForNewGame()
	trailExpedition.resetForNewGame()
	_testCatalogAndHerbContent()
	_testValidationTeeth()
	_testConversionCommand()
	_testDuplicateRetryAndCapacity()
	_testStackSplittingAndGoldTypes()
	_testStaticHerbInteractable()
	_testInputConsumption()
	await _testPanningAttempt()
	_testTrailReturnResourceConversion()
	_resetState()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)


func _resetState() -> void:
	trailExpedition.resetForNewGame()
	locations.resetForNewGame()
	party.resetForNewGame()


func _addResource(definitionId: String, quantity: int) -> bool:
	var catalog = ItemCatalogScript.new()
	var result: Dictionary = party.addItems([catalog.makeStackable(definitionId, quantity)])
	return bool(result.get("success", false))


func _panObjectCount(panning) -> int:
	var count := 0
	for child in panning.get_children():
		if child.has_method("createPanningObject"):
			count += 1
	return count


func _startTrail() -> void:
	locations.enterTown("Lazysprings")
	locations.startTrail()


func _attempt(attemptId: String, outputs: Array, source := "test.resource") -> Dictionary:
	return { "attempt_id": attemptId, "source": source, "outputs": outputs }


func _inventoryQuantity(definitionId: String) -> int:
	var total := 0
	for entry in party.inventory:
		if str(entry.get("definitionId", "")) == definitionId:
			total += int(entry.get("quantity", 0))
	return total


func _catalogResourceCount() -> int:
	var catalog = ItemCatalogScript.new()
	var count := 0
	for definition in catalog.definitions.values():
		if str(definition.get("itemType", "")) == "resources":
			count += 1
	return count


func _herbIdsOf(script) -> Array:
	var holder = script.new()
	var types: Dictionary = holder.chunkGenerationTypes.get("types", {})
	var additions: Array = []
	if types.has("forest"):
		additions = types["forest"].get("addInteractables", [])
	holder.free()
	var ids := []
	for entry in additions:
		if entry is Dictionary:
			ids.append(str(entry.get("herbId", "")))
	return ids


func _testCatalogAndHerbContent() -> void:
	print("\n--- Resource catalog content ---")
	var catalog = ItemCatalogScript.new()
	var errors: Array = catalog.validate()
	_check(errors.is_empty(), "the catalog validates: %s" % [errors])
	for definitionId in EXPECTED_RESOURCES:
		_check(catalog.hasDefinition(definitionId), "resource '%s' is authored" % definitionId)
		var definition: Dictionary = catalog.getDefinition(definitionId)
		_check(str(definition.get("itemType", "")) == "resources", "'%s' is an inventory resource" % definitionId)
		_check(int(definition.get("stackLimit", 0)) > 0, "'%s' has a positive stack limit" % definitionId)
		_check(ResourceLoader.exists(str(definition.get("sprite", ""))), "'%s' icon exists" % definitionId)
	_check(catalog.getDefinition("gold_nugget").get("sprite", "").ends_with("GoldPiece.png"), "Gold nugget uses GoldPiece.png")
	_check(catalog.getDefinition("tiny_gold_nugget").get("sprite", "").ends_with("GoldPieceTiny.png"), "Tiny gold nugget uses GoldPieceTiny.png")
	_check(_catalogResourceCount() == EXPECTED_RESOURCES.size(), "the catalog has exactly the resolved resource set, got %d" % _catalogResourceCount())

	print("\n--- Herb definitions and Bank Robbery rarity tiers ---")
	for herbId in NEW_HERBS:
		var herb: Dictionary = HerbDataScript.getHerb(herbId)
		_check(!herb.is_empty(), "herb '%s' is authored" % herbId)
		_check(!str(herb.get("worldTexture", "")).is_empty() and ResourceLoader.exists(str(herb.get("worldTexture", ""))), "'%s' has a static world texture" % herbId)
		_check(ResourceLoader.exists(str(herb.get("closeUpTexture", ""))), "'%s' has a close-up texture" % herbId)
		_check(str(herb.get("worldAnimation", "")).is_empty(), "'%s' requires no animation" % herbId)
		var rarity := str(herb.get("rarity", ""))
		_check(HerbDataScript.RARITY_SPAWN_COUNTS.has(rarity), "'%s' has an authored rarity tier" % herbId)
		var spawnCount: Array = HerbDataScript.getChunkSpawnCount(herbId)
		_check(spawnCount.size() == 2 and int(spawnCount[0]) > 0 and int(spawnCount[0]) <= int(spawnCount[1]), "'%s' has a positive chunk spawn range" % herbId)
	_check(str(HerbDataScript.getHerb("bee_balm").get("rarity", "")) == "common", "Bee Balm is common")
	_check(str(HerbDataScript.getHerb("st_johns_wort").get("rarity", "")) == "uncommon", "St. Johns Wort is uncommon")
	_check(str(HerbDataScript.getHerb("yarrow").get("rarity", "")) == "rare", "Yarrow is rare")
	_check(int(HerbDataScript.getChunkSpawnCount("bee_balm")[0]) > int(HerbDataScript.getChunkSpawnCount("st_johns_wort")[0]) and int(HerbDataScript.getChunkSpawnCount("st_johns_wort")[0]) > int(HerbDataScript.getChunkSpawnCount("yarrow")[0]), "rarer herbs have lower chunk spawn counts")
	_check(str(HerbDataScript.getHerb("golden_alexander").get("worldAnimation", "")) != "", "Golden Alexander keeps its animation")
	var expeditionHerbIds: Array = _herbIdsOf(ClearwaterExpedition)
	_check(expeditionHerbIds == NEW_HERBS, "ClearwaterGroveExpedition spawns all three trail herbs in generated chunks")
	_check(!expeditionHerbIds.has("golden_alexander"), "the Clearwater Grove expedition does not use Golden Alexander")

	print("\n--- Rose Quartz and gold resource separation ---")
	var panning = PanningScript.new()
	_check(panning.valuableTextures.has("rose_quartz"), "Rose Quartz is a Panning valuable texture")
	_check(panning.GEM_TYPES.has("rose_quartz"), "Rose Quartz is a Panning gem drop")
	panning.free()
	var outputs: Array = ResourceConversionScript.outputsFromCounts({
		"tiny_gold_nugget": 1, "gold_nugget": 2, "bee_balm": 1, "zero": 0,
	})
	_check(outputs == [
		{ "definition_id": "bee_balm", "quantity": 1 },
		{ "definition_id": "gold_nugget", "quantity": 2 },
		{ "definition_id": "tiny_gold_nugget", "quantity": 1 },
	], "outputsFromCounts keeps distinct resources, sorts ids and drops zero counts, got %s" % [outputs])


func _testValidationTeeth() -> void:
	print("\n--- Attempt validation teeth ---")
	var catalog = ItemCatalogScript.new()
	var valid := _attempt("valid-id", [{ "definition_id": "gold_nugget", "quantity": 1 }])
	_check(ResourceConversionScript.validateAttempt(valid, catalog).is_empty(), "a valid attempt passes")
	_check(!ResourceConversionScript.validateAttempt("not a dictionary", catalog).is_empty(), "a non-dictionary attempt is rejected")
	_check(!ResourceConversionScript.validateAttempt(_attempt("", [{ "definition_id": "gold_nugget", "quantity": 1 }]), catalog).is_empty(), "an empty attempt id is rejected")
	_check(!ResourceConversionScript.validateAttempt(_attempt("id", [{ "definition_id": "gold_nugget", "quantity": 1 }], ""), catalog).is_empty(), "an empty source is rejected")
	_check(!ResourceConversionScript.validateAttempt(_attempt("id", []), catalog).is_empty(), "an empty outputs array is rejected")
	_check(!ResourceConversionScript.validateAttempt(_attempt("id", [{ "definition_id": "missing", "quantity": 1 }]), catalog).is_empty(), "an unknown resource id is rejected")
	_check(!ResourceConversionScript.validateAttempt(_attempt("id", [{ "definition_id": "paregoric", "quantity": 1 }]), catalog).is_empty(), "a consumable is not a resource output")
	_check(!ResourceConversionScript.validateAttempt(_attempt("id", [{ "definition_id": "gold_nugget", "quantity": 0 }]), catalog).is_empty(), "a zero quantity is rejected")
	_check(!ResourceConversionScript.validateAttempt(_attempt("id", [{ "definition_id": "gold_nugget", "quantity": -1 }]), catalog).is_empty(), "a negative quantity is rejected")
	_check(!ResourceConversionScript.validateAttempt(_attempt("id", [{ "definition_id": "gold_nugget", "quantity": "2" }]), catalog).is_empty(), "a non-integer quantity is rejected")
	_check(!ResourceConversionScript.validateAttempt(_attempt("id", [
		{ "definition_id": "gold_nugget", "quantity": 1 },
		{ "definition_id": "gold_nugget", "quantity": 1 },
	]), catalog).is_empty(), "a duplicate resource is rejected")
	var unknownKey := valid.duplicate(true)
	unknownKey["extra"] = true
	_check(!ResourceConversionScript.validateAttempt(unknownKey, catalog).is_empty(), "an unknown attempt key is rejected")
	var unknownOutputKey := _attempt("id", [{ "definition_id": "gold_nugget", "quantity": 1, "value": 5 }])
	_check(!ResourceConversionScript.validateAttempt(unknownOutputKey, catalog).is_empty(), "an unknown output key is rejected")



func _testConversionCommand() -> void:
	print("\n--- Minigame output conversion ---")
	_resetState()
	_check(!locations.canGrantLoot(), "a fresh session is Off Trail")
	var attempt := _attempt("convert-offtrail", [{ "definition_id": "gold_nugget", "quantity": 1 }])
	var before: Array = party.inventory.duplicate(true)
	var offTrail: Dictionary = party.convertMinigameOutputs(attempt)
	_check(str(offTrail.get("reason", "")) == "off_trail", "an Off-Trail conversion is refused")
	_check(party.inventory == before, "an Off-Trail refusal changes no inventory")

	_startTrail()
	var changes := [0]
	var onChanged := func() -> void: changes[0] += 1
	party.inventoryChanged.connect(onChanged)
	var result: Dictionary = party.convertMinigameOutputs(_attempt("convert-once", [
		{ "definition_id": "gold_nugget", "quantity": 1 },
		{ "definition_id": "bee_balm", "quantity": 3 },
	]))
	party.inventoryChanged.disconnect(onChanged)
	_check(bool(result.get("success", false)), "a valid On-Trail attempt converts: %s" % str(result))
	_check(_inventoryQuantity("gold_nugget") == 1, "gold_nugget is granted once")
	_check(_inventoryQuantity("bee_balm") == 3, "bee_balm quantity is granted")
	_check(changes[0] == 1, "one successful conversion emits one inventory change, got %d" % changes[0])

	var afterSuccess: Array = party.inventory.duplicate(true)
	var duplicate: Dictionary = party.convertMinigameOutputs(_attempt("convert-once", [
		{ "definition_id": "gold_nugget", "quantity": 1 },
	]))
	_check(str(duplicate.get("reason", "")) == "already_settled", "the same attempt id cannot pay twice")
	_check(party.inventory == afterSuccess, "a duplicate attempt changes no inventory")

	var bad: Dictionary = party.convertMinigameOutputs(_attempt("bad-resource", [
		{ "definition_id": "not_a_resource", "quantity": 1 },
	]))
	_check(str(bad.get("reason", "")) == "unknown_resource", "an unknown resource reports unknown_resource")
	var malformed: Dictionary = party.convertMinigameOutputs(_attempt("bad-shape", []))
	_check(str(malformed.get("reason", "")) == "invalid_output", "a malformed attempt reports invalid_output")


func _testDuplicateRetryAndCapacity() -> void:
	print("\n--- All-or-nothing capacity and retry ---")
	_resetState()
	_startTrail()
	var catalog = ItemCatalogScript.new()
	var fillers := []
	for i in party.INVENTORY_CAPACITY - 1:
		fillers.append(catalog.makeStackable("frontier_cache_map", 1))
	party.addItems(fillers)
	_check(party.inventory.size() == party.INVENTORY_CAPACITY, "the inventory is filled to capacity, got %d" % party.inventory.size())
	var fullAttempt := _attempt("full-attempt", [{ "definition_id": "rock", "quantity": 1 }])
	var before: Array = party.inventory.duplicate(true)
	var refused: Dictionary = party.convertMinigameOutputs(fullAttempt)
	_check(str(refused.get("reason", "")) == "inventory_full", "a full inventory refuses the whole attempt")
	_check(party.inventory == before, "a capacity refusal grants nothing")
	party.inventory.pop_back()
	var retried: Dictionary = party.convertMinigameOutputs(fullAttempt)
	_check(bool(retried.get("success", false)), "the refused attempt stays unsettled and retries after space is freed")
	_check(_inventoryQuantity("rock") == 1, "the retried attempt grants its resource once")


func _testStackSplittingAndGoldTypes() -> void:
	print("\n--- Stack splitting and gold types ---")
	_resetState()
	_startTrail()
	var catalog = ItemCatalogScript.new()
	var result: Dictionary = party.convertMinigameOutputs(_attempt("gold-and-pelts", [
		{ "definition_id": "pelt", "quantity": 5 },
		{ "definition_id": "gold_nugget", "quantity": 1 },
		{ "definition_id": "tiny_gold_nugget", "quantity": 1 },
	]))
	_check(bool(result.get("success", false)), "a mixed output converts: %s" % str(result))
	var peltLimit := int(catalog.getDefinition("pelt").get("stackLimit", 0))
	_check(peltLimit > 1, "pelts split across multiple stacks under the catalog stack limit")
	var peltStacks := []
	for entry in party.inventory:
		if str(entry.get("definitionId", "")) == "pelt":
			var quantity := int(entry.get("quantity", 0))
			_check(quantity > 0 and quantity <= peltLimit, "each pelt stack respects the catalog limit, got %d" % quantity)
			peltStacks.append(quantity)
	peltStacks.sort()
	var expectedPeltStacks := [5 % peltLimit, peltLimit] if peltLimit > 0 and 5 % peltLimit > 0 else [peltLimit] if peltLimit == 5 else []
	_check(peltStacks == expectedPeltStacks, "five pelts split by the catalog stack limit, got %s expected %s" % [peltStacks, expectedPeltStacks])
	_check(_inventoryQuantity("gold_nugget") == 1, "Gold nugget is its own resource stack")
	_check(_inventoryQuantity("tiny_gold_nugget") == 1, "Tiny gold nugget is a separate resource stack")
	var goldStacks := 0
	for entry in party.inventory:
		if str(entry.get("definitionId", "")) == "gold_nugget":
			goldStacks += 1
	_check(goldStacks == 1, "gold_nugget does not merge with tiny_gold_nugget")

	var replay: Dictionary = party.convertMinigameOutputs(_attempt("new-attempt-replay", [
		{ "definition_id": "gold_nugget", "quantity": 1 },
	]))
	_check(bool(replay.get("success", false)), "a fresh attempt id may replay a minigame")
	_check(_inventoryQuantity("gold_nugget") == 2, "replay grants the fresh attempt output")


func _testStaticHerbInteractable() -> void:
	print("\n--- Static herb world sprite ---")
	var HerbInteractableScript = preload("res://Location/Entities/Interactable/HerbInteractable.gd")
	var herb = HerbInteractableScript.new()
	herb.herbId = "bee_balm"
	add_child(herb)
	_check(herb._art is Sprite2D, "a static herb builds a Sprite2D world art node")
	if herb._art is Sprite2D:
		_check(herb._art.texture != null and herb._art.texture.resource_path == "res://Assets/Interactables/BeeBalm.png", "the static herb uses its authored world texture")
	remove_child(herb)
	herb.free()


func _testInputConsumption() -> void:
	print("\n--- Minigame input consumption ---")
	_resetState()
	_check(party.getResourceQuantity("rock") == 0 and party.getResourceQuantity("soil") == 0, "starting rock and soil stock is 0/0")
	_check(locations.get("collectedPanningMaterials") == null, "the legacy Locations panning counter is removed")
	var emptyRequest: Dictionary = party.consumeMinigameInputs([])
	_check(str(emptyRequest.get("reason", "")) == "invalid_input", "an empty input request is rejected")
	var emptyInventory: Array = party.inventory.duplicate(true)
	var insufficient: Dictionary = party.consumeMinigameInputs([{ "definition_id": "rock", "quantity": 1 }])
	_check(str(insufficient.get("reason", "")) == "insufficient_resources", "a request with no stock is refused")
	_check(party.inventory == emptyInventory, "an insufficient input refusal consumes nothing")

	_startTrail()
	var stocked: Dictionary = party.convertMinigameOutputs(_attempt("input-stock", [
		{ "definition_id": "rock", "quantity": 5 },
		{ "definition_id": "soil", "quantity": 1 },
	]))
	_check(bool(stocked.get("success", false)), "the input stock converts: %s" % str(stocked))
	_check(party.getResourceQuantity("rock") == 5 and party.getResourceQuantity("soil") == 1, "the stock spans split rock stacks and one soil stack")
	var beforeRefusal: Array = party.inventory.duplicate(true)
	var partial: Dictionary = party.consumeMinigameInputs([
		{ "definition_id": "rock", "quantity": 4 },
		{ "definition_id": "soil", "quantity": 2 },
	])
	_check(str(partial.get("reason", "")) == "insufficient_resources", "one insufficient input refuses the whole set")
	_check(party.inventory == beforeRefusal, "a partial-stock refusal consumes no rock or soil")
	var badId: Dictionary = party.consumeMinigameInputs([{ "definition_id": "paregoric", "quantity": 1 }])
	_check(str(badId.get("reason", "")) == "unknown_resource", "a non-resource input is rejected")
	var badQuantity: Dictionary = party.consumeMinigameInputs([{ "definition_id": "rock", "quantity": 0 }])
	_check(str(badQuantity.get("reason", "")) == "invalid_input", "a zero input quantity is rejected")
	var duplicate: Dictionary = party.consumeMinigameInputs([
		{ "definition_id": "rock", "quantity": 1 },
		{ "definition_id": "rock", "quantity": 1 },
	])
	_check(str(duplicate.get("reason", "")) == "invalid_input", "a duplicate input resource is rejected")

	var changes := [0]
	var onChanged := func() -> void: changes[0] += 1
	party.inventoryChanged.connect(onChanged)
	var consumed: Dictionary = party.consumeMinigameInputs([
		{ "definition_id": "rock", "quantity": 2 },
		{ "definition_id": "soil", "quantity": 1 },
	])
	party.inventoryChanged.disconnect(onChanged)
	_check(bool(consumed.get("success", false)), "a stocked input request consumes the full set: %s" % str(consumed))
	_check(party.getResourceQuantity("rock") == 3 and party.getResourceQuantity("soil") == 0, "the exact inputs are spent across split stacks")
	_check(changes[0] == 1, "one successful consumption emits one inventory change, got %d" % changes[0])
	var rockStacks := []
	for entry in party.inventory:
		if str(entry.get("definitionId", "")) == "rock":
			rockStacks.append(int(entry.get("quantity", 0)))
	_check(rockStacks == [3], "the five-rock 4+1 stacks reduce to one three-rock stack, got %s" % [rockStacks])


func _testPanningAttempt() -> void:
	print("\n--- Real Panning attempt input and output boundary ---")
	_resetState()
	_startTrail()
	var emptyPanning = PanningScene.instantiate()
	add_child(emptyPanning)
	await get_tree().process_frame
	_check(_panObjectCount(emptyPanning) == 0, "Panning with no rock or soil spawns no pan objects")
	_check(party.getResourceQuantity("rock") == 0 and party.getResourceQuantity("soil") == 0, "an empty Panning start consumes nothing")
	emptyPanning.queue_free()
	await get_tree().process_frame

	var stocked: Dictionary = party.convertMinigameOutputs(_attempt("panning-attempt-inputs", [
		{ "definition_id": "rock", "quantity": 2 },
		{ "definition_id": "soil", "quantity": 1 },
	]))
	_check(bool(stocked.get("success", false)), "the Panning input stock converts: %s" % str(stocked))
	var panning = PanningScene.instantiate()
	add_child(panning)
	await get_tree().process_frame
	_check(party.getResourceQuantity("rock") == 0 and party.getResourceQuantity("soil") == 0, "the Panning attempt consumes its Party inputs at start")
	_check(_panObjectCount(panning) == 3, "the consumed inputs become three pan objects, got %d" % _panObjectCount(panning))
	panning._on_valuable_collected("gold", 5, "gold_nugget")
	panning._on_valuable_collected("gold", 1, "tiny_gold_nugget")
	panning._on_valuable_collected("gem", 25, "emerald")
	panning._settleResources()
	_check(party.getResourceQuantity("gold_nugget") == 1, "one collected gold object becomes one gold resource unit")
	_check(party.getResourceQuantity("tiny_gold_nugget") == 1, "one tiny gold object becomes one tiny gold resource unit")
	_check(party.getResourceQuantity("emerald") == 1, "one collected gem becomes one emerald unit")
	var settledInventory: Array = party.inventory.duplicate(true)
	panning._settleResources()
	_check(party.inventory == settledInventory, "settling the same Panning attempt again cannot pay twice")
	panning.queue_free()
	await get_tree().process_frame


func _testTrailReturnResourceConversion() -> void:
	print("\n--- Trail Return resource conversion ---")
	_resetState()
	_addResource("rock", 2)
	_addResource("gold_nugget", 2)
	var offTrailInventory: Array = party.inventory.duplicate(true)
	var offTrailMoney: int = int(party.money)
	var offTrail: Dictionary = trailExpedition.confirmTrailReturn({ "townId": "Lazysprings" })
	_check(str(offTrail.get("reason", "")) == "off_trail", "an Off-Trail resource return is refused")
	_check(party.inventory == offTrailInventory and int(party.money) == offTrailMoney, "the Off-Trail refusal removes and pays nothing")

	_resetState()
	_startTrail()
	_addResource("rock", 3)
	_addResource("soil", 2)
	var cleanupMoney: int = int(party.money)
	var cleanup: Dictionary = trailExpedition.confirmTrailReturn({ "townId": "Lazysprings" })
	_check(bool(cleanup.get("success", false)), "a rock/soil-only return is a valid cleanup: %s" % str(cleanup))
	_check(int(cleanup.get("resource_money", -1)) == 0 and int(cleanup.get("party_money", -1)) == 0, "rock and soil pay zero money")
	_check(int(party.money) == cleanupMoney, "the cleanup leaves Party money unchanged")
	_check(party.getResourceQuantity("rock") == 0 and party.getResourceQuantity("soil") == 0, "the cleanup removes every rock and soil stack")
	var cleanupInventory: Array = party.inventory.duplicate(true)
	var repeatCleanup: Dictionary = trailExpedition.confirmTrailReturn({ "townId": "Lazysprings" })
	_check(!bool(repeatCleanup.get("success", true)), "a confirmed cleanup return cannot repeat")
	_check(party.inventory == cleanupInventory and int(party.money) == cleanupMoney, "the repeated cleanup changes nothing")

	_resetState()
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
	var summary: Dictionary = party.getTrailResourceSummary()
	_check(int(summary.get("money", -1)) == 7, "every convertible unit is worth exactly one money, got %d" % int(summary.get("money", -1)))
	var mixedMoney: int = int(party.money)
	var mixed: Dictionary = trailExpedition.confirmTrailReturn({ "townId": "Lazysprings" })
	_check(bool(mixed.get("success", false)), "the mixed resource return converts: %s" % str(mixed))
	_check(int(mixed.get("resource_money", -1)) == 7 and int(mixed.get("party_money", -1)) == 7, "both gold types and every other convertible unit pay once")
	_check(int(party.money) == mixedMoney + 7, "Party money rises by exactly the convertible total")
	_check(party.getTrailResourceSummary().get("hasResources", true) == false, "every resource stack is removed by the return")
	_check(party.inventory.size() == 1 and str(party.inventory[0].get("definitionId", "")) == "paregoric", "non-resource carried stacks remain untouched")
	var mixedInventory: Array = party.inventory.duplicate(true)
	var repeatMixed: Dictionary = trailExpedition.confirmTrailReturn({ "townId": "Lazysprings" })
	_check(!bool(repeatMixed.get("success", true)), "the converted resource return cannot pay twice")
	_check(party.inventory == mixedInventory and int(party.money) == mixedMoney + 7, "the repeated mixed return changes nothing")

	_resetState()
	_startTrail()
	_check(_addResource("gold_nugget", 1), "a convertible resource is stocked for the Supply boundary")
	var supplyCatalog = ItemCatalogScript.new()
	var supplyGrant: Dictionary = party.addItems([
		supplyCatalog.makeStackable("apple", 2),
		supplyCatalog.makeStackable("whiskey", 1),
	])
	_check(bool(supplyGrant.get("success", false)), "supply stacks are carried alongside resources")
	var supplyBoundaryMoney: int = int(party.money)
	var supplyBoundary: Dictionary = trailExpedition.confirmTrailReturn({ "townId": "Lazysprings" })
	_check(bool(supplyBoundary.get("success", false)), "Trail Return succeeds with carried supplies: %s" % str(supplyBoundary))
	_check(int(supplyBoundary.get("resource_money", -1)) == 1 and int(supplyBoundary.get("party_money", -1)) == 1, "only the resource unit converts to money")
	_check(int(party.money) == supplyBoundaryMoney + 1, "Supply items add no Trail Return money")
	_check(_inventoryQuantity("gold_nugget") == 0, "the resource stack is consumed by Trail Return")
	_check(_inventoryQuantity("apple") == 2 and _inventoryQuantity("whiskey") == 1, "Supply stacks remain untouched by Trail Return")
	_check(_inventoryQuantity("paregoric") == 1, "legacy consumable stacks also remain untouched")

