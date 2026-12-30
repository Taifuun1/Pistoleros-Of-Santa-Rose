extends SceneTree

## Headless validation for Supply commerce: every resolved Supply definition is
## offered at its canonical price, ordinary supplies are unlimited, Camp is
## bounded to two per store per Trail cycle, and buying/consuming is atomic.
## Run with: godot --headless --script res://Tests/TestSupplyVendor.gd

const VendorCatalogScript = preload("res://Data/Vendors/VendorCatalog.gd")
const VendorPricingScript = preload("res://Data/Vendors/VendorPricing.gd")
const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const ItemGenerationScript = preload("res://Globals/ItemGeneration.gd")
const VendorsScript = preload("res://Globals/Vendors.gd")
const PartyScript = preload("res://Globals/Party.gd")
const LocationsScript = preload("res://Globals/Locations.gd")
const SupplyRulesScript = preload("res://Globals/SupplyRules.gd")

const VENDOR_ID := "lazysprings_general"

var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var catalog = VendorCatalogScript.new()
	var itemCatalog = ItemCatalogScript.new()
	_check(catalog.validate().is_empty(), "production vendor catalog validates with supply offers: %s" % [catalog.validate()])
	_check(itemCatalog.validate().is_empty(), "production item catalog validates with supply definitions: %s" % [itemCatalog.validate()])
	_testOffersAndPrices(catalog, itemCatalog)
	_testUnlimitedOrdinaryAndBoundedCamp()
	_testAtomicity()
	_testGeneralStockPersistence()
	_testExactSupplyConsumption()
	print("")
	if failures == 0:
		print("ALL CHECKS PASSED")
	else:
		print("%d CHECK(S) FAILED" % failures)
	quit(failures)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)


func _testOffersAndPrices(catalog, itemCatalog) -> void:
	print("--- General store Supply offers and canonical prices ---")
	var context := _makeContext(500)
	var snapshot: Dictionary = context.vendors.getVendorSnapshot(VENDOR_ID)
	_check(bool(snapshot.get("success", false)), "the production general store snapshots: %s" % str(snapshot))
	_check(snapshot.get("offers", []).size() == 35, "the general store lists 29 supplies plus six existing offers, got %d" % snapshot.get("offers", []).size())
	var offersById := {}
	for offerValue in snapshot.get("offers", []):
		var offer: Dictionary = offerValue
		offersById[str(offer.get("offerId", ""))] = offer
	var supplyIds := []
	for definitionIdValue in itemCatalog.definitions:
		var definitionId := str(definitionIdValue)
		var definition: Dictionary = itemCatalog.definitions[definitionIdValue]
		if str(definition.get("itemType", "")) != "supply":
			continue
		supplyIds.append(definitionId)
		_check(offersById.has(definitionId), "supply definition '%s' is offered" % definitionId)
		if !offersById.has(definitionId):
			continue
		var offer: Dictionary = offersById[definitionId]
		_check(int(offer.get("unitPrice", -1)) == int(definition.get("unitPrice", -2)), "%s is priced at its canonical unitPrice %d" % [definitionId, int(definition.get("unitPrice", 0))])
		_check(str(offer.get("definitionId", "")) == definitionId, "%s offer resolves its definition" % definitionId)
		var item: Dictionary = offer.get("item", {})
		_check(str(item.get("itemType", "")) == "supply" and str(item.get("supplyKind", "")) == str(definition.get("supplyKind", "")), "%s offer carries supply metadata" % definitionId)
		_check(str(item.get("supplyTrack", "")) == str(definition.get("supplyTrack", "")), "%s offer carries its Supply track" % definitionId)
		_check(bool(offer.get("available", false)), "%s starts available" % definitionId)
		if definitionId == "camp":
			_check(bool(offer.get("fixed", false)) and int(offer.get("stock", -1)) == 2, "Camp starts as bounded fixed stock of 2")
		else:
			_check(!bool(offer.get("fixed", false)) and !offer.has("stock"), "%s is an unlimited ordinary offer" % definitionId)
	_check(supplyIds.size() == 29, "all 29 supplies were checked, got %d" % supplyIds.size())
	_freeContext(context)


func _testUnlimitedOrdinaryAndBoundedCamp() -> void:
	print("\n--- Unlimited supplies and exactly two Camps per Trail ---")
	var context := _makeContext(200)
	context.locations.restoreTrailDepartureId(1)
	var first: Dictionary = context.vendors.getVendorSnapshot(VENDOR_ID)
	_check(bool(first.success), "general stock opens on Trail cycle 1")
	var appleBuy: Dictionary = context.vendors.buy(VENDOR_ID, "apple", 3)
	_check(bool(appleBuy.get("success", false)) and int(appleBuy.get("totalPrice", 0)) == 9, "Apple buys three units for 9: %s" % str(appleBuy))
	_check(int(context.party.money) == 191, "buying subtracts the canonical total once")
	_check(_inventoryQuantity(context.party, "apple") == 3, "bought apples enter Party inventory")
	var afterApple: Dictionary = context.vendors.getVendorSnapshot(VENDOR_ID)
	var appleOffer := _offer(afterApple, "apple")
	_check(!appleOffer.is_empty() and bool(appleOffer.get("available", false)) and !appleOffer.has("stock"), "Apple remains an unlimited offer after purchase")
	var appleBuyAgain: Dictionary = context.vendors.buy(VENDOR_ID, "apple", 2)
	_check(bool(appleBuyAgain.get("success", false)) and _inventoryQuantity(context.party, "apple") == 5 and int(context.party.money) == 185, "ordinary supplies can be bought repeatedly across the same Trail cycle")

	var campOversell: Dictionary = context.vendors.buy(VENDOR_ID, "camp", 3)
	_check(!campOversell.success and str(campOversell.reason) == "invalid_quantity", "Camp rejects a quantity above the two-unit Trail stock")
	_check(int(context.party.money) == 185 and _inventoryQuantity(context.party, "camp") == 0, "oversell consumes no money or Camp")
	var campBuy: Dictionary = context.vendors.buy(VENDOR_ID, "camp", 1)
	_check(bool(campBuy.get("success", false)) and int(campBuy.totalPrice) == 20, "first Camp purchase costs 20")
	_check(int(context.party.money) == 165 and _inventoryQuantity(context.party, "camp") == 1, "first Camp is carried")
	var afterCamp: Dictionary = context.vendors.getVendorSnapshot(VENDOR_ID)
	_check(int(_offer(afterCamp, "camp").get("stock", 0)) == 1, "the bounded Camp offer reports one remaining")
	var campBuySecond: Dictionary = context.vendors.buy(VENDOR_ID, "camp", 1)
	_check(bool(campBuySecond.get("success", false)) and _campStackCount(context.party) == 2, "second Camp purchase creates two one-use Camp stacks")
	var exhausted: Dictionary = context.vendors.getVendorSnapshot(VENDOR_ID)
	_check(_offer(exhausted, "camp").is_empty(), "the exhausted Camp offer leaves the snapshot")
	var campThird: Dictionary = context.vendors.buy(VENDOR_ID, "camp", 1)
	_check(!campThird.success and str(campThird.reason) == "unknown_offer" and int(context.party.money) == 145, "a third Camp is rejected without spending money")

	context.locations.restoreTrailDepartureId(2)
	var newTrail: Dictionary = context.vendors.getVendorSnapshot(VENDOR_ID)
	var restockedCamp := _offer(newTrail, "camp")
	_check(int(restockedCamp.get("stock", 0)) == 2 and bool(restockedCamp.get("available", false)), "a new Trail cycle deterministically restores two Camps")
	var restockBuy: Dictionary = context.vendors.buy(VENDOR_ID, "camp", 1)
	_check(bool(restockBuy.success) and int(context.party.money) == 125, "the restocked Camp is purchasable for 20")
	var reopened: Dictionary = context.vendors.getVendorSnapshot(VENDOR_ID)
	_check(int(_offer(reopened, "camp").get("stock", -1)) == 1, "the new Trail cycle keeps remaining Camp stock stable across snapshots")
	_freeContext(context)


func _testAtomicity() -> void:
	print("\n--- Money and capacity atomicity ---")
	var poorContext := _makeContext(10)
	poorContext.locations.restoreTrailDepartureId(1)
	var campOffer := _offer(poorContext.vendors.getVendorSnapshot(VENDOR_ID), "camp")
	_check(int(campOffer.get("stock", 0)) == 2, "Camp starts at two before the money failure")
	var poorCamp: Dictionary = poorContext.vendors.buy(VENDOR_ID, "camp", 1)
	_check(!poorCamp.success and str(poorCamp.reason) == "insufficient_money", "insufficient money rejects Camp")
	_check(int(poorContext.party.money) == 10 and poorContext.party.inventory.is_empty(), "failed Camp purchase mutates no money or inventory")
	var stillCamp := _offer(poorContext.vendors.getVendorSnapshot(VENDOR_ID), "camp")
	_check(int(stillCamp.get("stock", 0)) == 2 and bool(stillCamp.get("available", false)), "failed Camp purchase leaves bounded stock untouched")
	var poorApple: Dictionary = poorContext.vendors.buy(VENDOR_ID, "apple", 4)
	_check(!poorApple.success and str(poorApple.reason) == "insufficient_money", "insufficient money rejects an ordinary supply stack")
	_check(int(poorContext.party.money) == 10 and poorContext.party.inventory.is_empty(), "failed ordinary purchase mutates nothing")
	_freeContext(poorContext)

	var fullContext := _makeContext(500)
	fullContext.locations.restoreTrailDepartureId(1)
	var capacity: int = PartyScript.INVENTORY_CAPACITY
	var fillers := []
	for index in capacity:
		fillers.append({ "instanceId": "filler_%d" % index, "definitionId": "paregoric", "itemType": "consumable", "quantity": 1 })
	fullContext.party.inventory = fillers.duplicate(true)
	fullContext.party._nextInstanceNumber = capacity + 1
	var beforeInventory: Array = fullContext.party.inventory.duplicate(true)
	var beforeSnapshot: Dictionary = fullContext.vendors.getVendorSnapshot(VENDOR_ID)
	var capacityApple: Dictionary = fullContext.vendors.buy(VENDOR_ID, "apple", 1)
	_check(!capacityApple.success and str(capacityApple.reason) == "insufficient_capacity", "a full inventory rejects a supply purchase")
	_check(fullContext.party.inventory == beforeInventory and int(fullContext.party.money) == 500, "failed capacity purchase mutates no inventory or money")
	var capacityCamp: Dictionary = fullContext.vendors.buy(VENDOR_ID, "camp", 1)
	_check(!capacityCamp.success and str(capacityCamp.reason) == "insufficient_capacity", "a full inventory rejects Camp before consuming stock")
	var afterSnapshot: Dictionary = fullContext.vendors.getVendorSnapshot(VENDOR_ID)
	_check(int(_offer(afterSnapshot, "camp").get("stock", 0)) == int(_offer(beforeSnapshot, "camp").get("stock", 0)), "failed capacity purchase leaves Camp stock untouched")
	_check(fullContext.party.inventory == beforeInventory and int(fullContext.party.money) == 500, "failed Camp capacity purchase mutates nothing")
	_freeContext(fullContext)


func _testGeneralStockPersistence() -> void:
	print("\n--- General bounded stock state round trip ---")
	var context := _makeContext(500)
	context.locations.restoreTrailDepartureId(6)
	context.vendors.getVendorSnapshot(VENDOR_ID)
	var campBuy: Dictionary = context.vendors.buy(VENDOR_ID, "camp", 1)
	_check(bool(campBuy.success), "a Camp is bought before persistence")
	var state: Dictionary = context.vendors.exportState()
	var generalState = state.get("stock", {}).get(VENDOR_ID, null)
	_check(generalState is Dictionary and (generalState.get("offers", []) as Array).size() == 1, "general bounded stock is exported under the general vendor")
	if generalState is Dictionary:
		var storedOffer: Dictionary = generalState.get("offers", [])[0]
		_check(str(storedOffer.get("offerId", "")) == "camp" and int(storedOffer.get("stock", 0)) == 1, "exported Camp state keeps offerId and remaining stock")
	var restored := _makeContext(500)
	restored.locations.restoreTrailDepartureId(6)
	var imported: Dictionary = restored.vendors.importState(state)
	_check(bool(imported.get("success", false)), "general bounded stock imports atomically: %s" % str(imported))
	var restoredCamp := _offer(restored.vendors.getVendorSnapshot(VENDOR_ID), "camp")
	_check(int(restoredCamp.get("stock", 0)) == 1 and bool(restoredCamp.get("available", false)), "imported Camp stock shows one remaining")
	var malformed: Dictionary = state.duplicate(true)
	malformed["stock"][VENDOR_ID]["offers"][0]["stock"] = 0
	_check(str(restored.vendors.importState(malformed).get("reason", "")) == "invalid_state", "malformed general bounded stock is rejected")
	_check(int(_offer(restored.vendors.getVendorSnapshot(VENDOR_ID), "camp").get("stock", 0)) == 1, "rejected import leaves the prior Camp stock untouched")
	var overstock: Dictionary = state.duplicate(true)
	overstock["stock"][VENDOR_ID]["offers"][0]["stock"] = 3
	_check(str(restored.vendors.importState(overstock).get("reason", "")) == "invalid_state", "general bounded stock above the authored Camp limit is rejected")
	var bad_price: Dictionary = state.duplicate(true)
	bad_price["stock"][VENDOR_ID]["offers"][0]["unitPrice"] = 1
	_check(str(restored.vendors.importState(bad_price).get("reason", "")) == "invalid_state", "general bounded stock must keep its canonical authored price")
	var extra_offer: Dictionary = state.duplicate(true)
	extra_offer["stock"][VENDOR_ID]["offers"].append({
		"offerId": "apple", "definitionId": "apple",
		"item": ItemCatalogScript.new().makeStackable("apple", 1),
		"unitPrice": 3, "stock": 1, "fixed": true,
	})
	_check(str(restored.vendors.importState(extra_offer).get("reason", "")) == "invalid_state", "general bounded stock rejects non-authored Supply offers")
	var finishBuy: Dictionary = restored.vendors.buy(VENDOR_ID, "camp", 1)
	_check(bool(finishBuy.success), "the imported remaining Camp is purchasable")
	_freeContext(context)
	_freeContext(restored)


func _testExactSupplyConsumption() -> void:
	print("\n--- Canonical Party exact Supply consumption ---")
	var itemCatalog = ItemCatalogScript.new()
	var party = PartyScript.new()
	party.configureInventory(itemCatalog)
	party.inventory = []
	party._nextInstanceNumber = 1
	party.setInventoryManagementAllowed(false)
	var added: Dictionary = party.addItems([
		itemCatalog.makeStackable("apple", 3),
		itemCatalog.makeStackable("whiskey", 2),
		itemCatalog.makeStackable("paregoric", 1),
	])
	_check(bool(added.get("success", false)), "supply and consumable stacks are stocked")
	var appleId := ""
	var whiskeyId := ""
	for entry in party.inventory:
		if str(entry.get("definitionId", "")) == "apple":
			appleId = str(entry.instanceId)
		elif str(entry.get("definitionId", "")) == "whiskey":
			whiskeyId = str(entry.instanceId)
	var before: Array = party.inventory.duplicate(true)
	var invalidWrongType: Dictionary = party.consumeSupplyStacks([{ "instanceId": "starter_missing", "quantity": 1 }])
	_check(!invalidWrongType.success and str(invalidWrongType.reason) == "unknown_item", "unknown stack is rejected")
	var wrongType: Dictionary = party.consumeSupplyStacks([{ "instanceId": _paregoricId(party), "quantity": 1 }])
	_check(!wrongType.success and str(wrongType.reason) == "wrong_item_type" and party.inventory == before, "a consumable stack cannot be consumed as a supply")
	var tooMany: Dictionary = party.consumeSupplyStacks([
		{ "instanceId": appleId, "quantity": 2 },
		{ "instanceId": whiskeyId, "quantity": 3 },
	])
	_check(!tooMany.success and str(tooMany.reason) == "insufficient_quantity" and party.inventory == before, "split consumption fails atomically when any stack is short")
	var duplicateRequest: Dictionary = party.consumeSupplyStacks([
		{ "instanceId": appleId, "quantity": 1 },
		{ "instanceId": appleId, "quantity": 1 },
	])
	_check(!duplicateRequest.success and str(duplicateRequest.reason) == "invalid_stacks" and party.inventory == before, "duplicate stack requirements are rejected")
	var definitionMismatch: Dictionary = party.consumeSupplyStacks([{ "instanceId": appleId, "definitionId": "whiskey", "quantity": 1 }])
	_check(!definitionMismatch.success and str(definitionMismatch.reason) == "definition_mismatch" and party.inventory == before, "definition mismatch fails before mutation")
	var signals := [0]
	var onChanged = func() -> void: signals[0] += 1
	party.inventoryChanged.connect(onChanged)
	var consumed: Dictionary = party.consumeSupplyStacks([
		{ "instanceId": appleId, "definitionId": "apple", "quantity": 2 },
		{ "instanceId": whiskeyId, "definitionId": "whiskey", "quantity": 1 },
	])
	_check(bool(consumed.get("success", false)) and signals[0] == 1, "valid multi-stack consumption commits once and emits one signal")
	_check(_inventoryQuantity(party, "apple") == 1 and _inventoryQuantity(party, "whiskey") == 1 and _inventoryQuantity(party, "paregoric") == 1, "exact quantities are removed while other stacks remain")
	_check((consumed.get("consumed", []) as Array).size() == 2, "consumed summary lists both planned stacks")
	_check(party.consumeSupplyStacks([]).reason == "invalid_stacks", "empty consumption request is refused")
	party.inventoryChanged.disconnect(onChanged)
	party.free()

	# SupplyRules projection must stay pure: planning never mutates the inventory.
	var catalog = ItemCatalogScript.new()
	var planInventory := [
		{ "instanceId": "s1", "itemType": "supply", "definitionId": "apple", "quantity": 2 },
		{ "instanceId": "s2", "itemType": "supply", "definitionId": "whiskey", "quantity": 1 },
	]
	var inventoryBefore: Array = planInventory.duplicate(true)
	for index in range(1, 40):
		var triggerId := "pure-plan:%d" % index
		SupplyRulesScript.planAutomaticConsumption("prog", triggerId, planInventory, catalog.definitions)
		SupplyRulesScript.projectTotals(planInventory, catalog.definitions)
	_check(planInventory == inventoryBefore, "pure SupplyRules projections and plans never mutate inventory")


func _paregoricId(party) -> String:
	for entry in party.inventory:
		if str(entry.get("definitionId", "")) == "paregoric":
			return str(entry.instanceId)
	return ""


func _campStackCount(party) -> int:
	var count := 0
	for entry in party.inventory:
		if str(entry.get("itemType", "")) == "supply" and str(entry.get("definitionId", "")) == "camp":
			count += 1
	return count


func _inventoryQuantity(party, definitionId: String) -> int:
	var total := 0
	for entry in party.inventory:
		if str(entry.get("definitionId", "")) == definitionId:
			total += int(entry.get("quantity", 0))
	return total


func _offer(snapshot: Dictionary, offerId: String) -> Dictionary:
	for offerValue in snapshot.get("offers", []):
		if offerValue is Dictionary and str(offerValue.get("offerId", "")) == offerId:
			return offerValue
	return {}


func _makeContext(money: int) -> Dictionary:
	var itemCatalog = ItemCatalogScript.new()
	var party = PartyScript.new()
	party.configureInventory(itemCatalog)
	party.inventory = []
	party._nextInstanceNumber = 1
	party.money = money
	party.setInventoryManagementAllowed(true)
	var locations = LocationsScript.new()
	var generator = ItemGenerationScript.new()
	var vendors = VendorsScript.new()
	vendors.configure(VendorCatalogScript.new(), party, generator, VendorPricingScript.new(), locations, 2026, null, itemCatalog)
	return {
		"party": party,
		"locations": locations,
		"generator": generator,
		"vendors": vendors,
	}


func _freeContext(context: Dictionary) -> void:
	for key in ["vendors", "generator", "locations", "party"]:
		var node = context.get(key, null)
		if node != null and is_instance_valid(node):
			node.free()
