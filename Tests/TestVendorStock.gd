extends SceneTree

## Headless validation for deterministic vendor stock generation (Docs/System
## Design/Location Vendors Implementation.md).
## Run with: godot --headless --script res://Tests/TestVendorStock.gd

const VendorCatalogScript = preload("res://Data/Vendors/VendorCatalog.gd")
const VendorStockGeneratorScript = preload("res://Vendors/VendorStockGenerator.gd")
const VendorPricingScript = preload("res://Data/Vendors/VendorPricing.gd")
const VendorsScript = preload("res://Globals/Vendors.gd")
const PartyScript = preload("res://Globals/Party.gd")
const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const ItemGenerationScript = preload("res://Globals/ItemGeneration.gd")

const ROOM_SCENE := "res://UI/Journal/Journal.tscn"

var failures = 0


class FakeLocations:
	extends Node

	signal trailDeparted(departureId: int)

	var trailDepartureId := 0

	func departForTrail() -> int:
		trailDepartureId += 1
		trailDeparted.emit(trailDepartureId)
		return trailDepartureId

	func restoreTrailDepartureId(value: int) -> void:
		trailDepartureId = maxi(0, int(value))


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var catalog = _makeCatalog()
	var itemGenerator = ItemGenerationScript.new()
	var generator = VendorStockGeneratorScript.new(catalog, itemGenerator, VendorPricingScript.new())

	print("--- Rolled stock determinism ---")
	var first = generator.generateStock("test_gunsmith", 0, 12345)
	var second = generator.generateStock("test_gunsmith", 0, 12345)
	_check(first.success and second.success, "valid vendor generates stock")
	_check(first == second, "same seed/departure/vendor produces identical stock")
	_check(first.offers.size() == 6, "count controls offer quantity")
	_check(first.stockSeed == generator.stockSeedFor(12345, 0, "test_gunsmith"), "result exposes the derived seed")
	var offerIds = {}
	for offer in first.offers:
		_check(!offerIds.has(offer.offerId), "offer ids are unique")
		offerIds[offer.offerId] = true
		_check(offer.offerId == "test_gunsmith:0:%d" % (offerIds.size() - 1), "offer id is vendor:departure:index")
		_check(offer.item.itemType == "weapon", "gun vendor rolls weapons")
		_check(offer.item.zone == "wild_west", "rolled item carries the vendor Zone")
		_check(typeof(offer.unitPrice) == TYPE_INT and offer.unitPrice > 0, "offers are priced")
	var third = generator.generateStock("test_gunsmith", 1, 12345)
	_check(third.success and third != first, "a new departure changes the selection")
	var otherVendor = generator.generateStock("test_equipment", 0, 12345)
	_check(otherVendor.success and otherVendor != first, "a different vendor gets a different selection")
	_check(otherVendor.offers[0].item.itemType == "equipment", "equipment vendor rolls equipment")

	print("\n--- Injected RNG leaves global RNG untouched ---")
	seed(777)
	var expectedGlobal = randi()
	seed(777)
	generator.generateStock("test_gunsmith", 2, 999)
	_check(randi() == expectedGlobal, "stock generation never advances the global RNG")

	print("\n--- Invalid labels fail closed ---")
	_check(!generator.generateStock("missing", 0, 1).success, "unknown vendor fails")
	_check(generator.generateStock("test_general", 0, 1).reason == "invalid_vendor", "fixed vendor cannot roll stock")
	_check(generator.generateStock("bad_count", 0, 1).reason == "invalid_stock", "zero count fails")
	_check(generator.generateStock("bad_type", 0, 1).reason == "invalid_stock", "wrong rolled item type fails")
	var unconfigured = VendorStockGeneratorScript.new()
	_check(unconfigured.generateStock("test_gunsmith", 0, 1).reason == "data_unavailable", "missing collaborators fail closed")

	itemGenerator.free()
	_testGunstoreFixedOffers()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	quit(failures)


func _testGunstoreFixedOffers() -> void:
	print("\n--- Gunstore fixed offers with rolled stock ---")
	var catalog = VendorCatalogScript.new()
	var vendorConfig: Dictionary = catalog.vendors.get("lazysprings_gunstore", {})
	var expectedRolledCount := int((vendorConfig.get("stock", {}) as Dictionary).get("count", 0))
	var fixedOffers: Array = (vendorConfig.get("stock", {}) as Dictionary).get("fixedOffers", [])
	var authoredGunpowder := {}
	for offer in fixedOffers:
		if str(offer.get("definitionId", "")) == "gunpowder_stick":
			authoredGunpowder = offer
	var expectedUnitPrice := int(authoredGunpowder.get("unitPrice", 0))
	var expectedInitialStock := int(authoredGunpowder.get("stock", 0))
	var context = _makeGunstoreContext(2468, 2000)
	var snapshot = context.vendors.getVendorSnapshot("lazysprings_gunstore")
	_check(snapshot.success and snapshot.offers.size() == expectedRolledCount + fixedOffers.size(), "gunstore exposes its authored rolled and fixed offer counts")
	var rolledCount := 0
	var fixedCount := 0
	var fixedLasso := false
	for offer in snapshot.offers:
		if !bool(offer.get("fixed", false)):
			rolledCount += 1
			_check(offer.offerId.begins_with("lazysprings_gunstore:"), "rolled offers keep their composed ids")
		else:
			fixedCount += 1
			if str(offer.get("definitionId", "")) == "cowboy_lasso":
				fixedLasso = true
	_check(rolledCount == expectedRolledCount, "rolled gear count matches the catalog stock configuration")
	_check(fixedCount == fixedOffers.size() and !fixedLasso, "gunstore exposes only its authored fixed offers and no guaranteed Lasso")
	var gunpowder = _findOffer(snapshot.offers, "gunpowder_stick")
	_check(expectedInitialStock > 0 and expectedUnitPrice > 0 and str(gunpowder.get("definitionId", "")) == "gunpowder_stick" and int(gunpowder.get("stock", 0)) == expectedInitialStock and int(gunpowder.get("unitPrice", 0)) == expectedUnitPrice, "Gunpowder Stick starts from its catalog stock and unit price")

	var beforeOversell = _gunstoreState(context)
	var oversell = context.vendors.buy("lazysprings_gunstore", "gunpowder_stick", expectedInitialStock + 1)
	_check(!oversell.success and oversell.reason == "invalid_quantity", "quantity above remaining fixed stock fails")
	_check(_gunstoreState(context) == beforeOversell, "oversell leaves money, inventory and stock unchanged")

	var buyQuantity := mini(3, expectedInitialStock)
	var gunpowderBuy = context.vendors.buy("lazysprings_gunstore", "gunpowder_stick", buyQuantity)
	var expectedTotal := expectedUnitPrice * buyQuantity
	_check(gunpowderBuy.success and gunpowderBuy.totalPrice == expectedTotal and context.party.money == 2000 - expectedTotal, "buying %d Gunpowder Sticks costs unit price times quantity (%d), got %s" % [buyQuantity, expectedTotal, str(gunpowderBuy)])
	_check(context.party.inventory.size() == 1 and str(context.party.inventory[0].definitionId) == "gunpowder_stick" and int(context.party.inventory[0].quantity) == buyQuantity, "purchased consumables stack through ItemCatalog")
	var remainingAfterBuy := expectedInitialStock - buyQuantity
	var remaining = _findOffer(context.vendors.getVendorSnapshot("lazysprings_gunstore").offers, "gunpowder_stick")
	_check(int(remaining.get("stock", 0)) == remainingAfterBuy, "fixed consumable stock decrements by the bought quantity")

	var exported = context.vendors.exportState()
	var imported = _makeGunstoreContext(1111, 500)
	var importResult = imported.vendors.importState(exported)
	_check(importResult.success, "exported fixed gunstock state imports")
	var importedSnapshot = imported.vendors.getVendorSnapshot("lazysprings_gunstore")
	_check(importedSnapshot.offers == context.vendors.getVendorSnapshot("lazysprings_gunstore").offers, "imported offers preserve remaining fixed stock and rolled offers")
	var finalBuy = imported.vendors.buy("lazysprings_gunstore", "gunpowder_stick", remainingAfterBuy)
	_check(finalBuy.success and _findOffer(imported.vendors.getVendorSnapshot("lazysprings_gunstore").offers, "gunpowder_stick").is_empty(), "remaining fixed stock can be bought down to zero after import")

	var malformed = exported.duplicate(true)
	for offer in malformed.stock["lazysprings_gunstore"].offers:
		if str(offer.get("offerId", "")) == "gunpowder_stick":
			offer["stock"] = 0
	_check(!imported.vendors.importState(malformed).success, "non-positive fixed stock is rejected on import")

	context.locations.departForTrail()
	var next = context.vendors.getVendorSnapshot("lazysprings_gunstore")
	var nextFixedLasso := false
	for offer in next.offers:
		if bool(offer.get("fixed", false)) and str(offer.get("definitionId", "")) == "cowboy_lasso":
			nextFixedLasso = true
	_check(next.offers != snapshot.offers and int(_findOffer(next.offers, "gunpowder_stick").get("stock", 0)) == expectedInitialStock and !nextFixedLasso, "fixed gun offers reset to catalog stock with the departure cycle and no Lasso returns as fixed stock")
	_releaseGunstoreContext(context)
	_releaseGunstoreContext(imported)


func _makeGunstoreContext(seed: int, money: int) -> Dictionary:
	var itemCatalog = ItemCatalogScript.new()
	var party = PartyScript.new()
	party.configureInventory(itemCatalog)
	party.inventory = []
	party._nextInstanceNumber = 1
	party.money = money
	party.setInventoryManagementAllowed(true)
	var itemGenerator = ItemGenerationScript.new()
	var locations = FakeLocations.new()
	var vendors = VendorsScript.new()
	vendors.configure(VendorCatalogScript.new(), party, itemGenerator, VendorPricingScript.new(), locations, seed, null, itemCatalog)
	return {
		"vendors": vendors,
		"party": party,
		"itemGenerator": itemGenerator,
		"locations": locations,
	}


func _findOffer(offers: Array, offerOrDefinitionId: String) -> Dictionary:
	for offer in offers:
		if offer is Dictionary and (str(offer.get("offerId", "")) == offerOrDefinitionId or str(offer.get("definitionId", "")) == offerOrDefinitionId):
			return offer
	return {}


func _gunstoreState(context: Dictionary) -> Dictionary:
	return {
		"money": context.party.money,
		"inventory": context.party.inventory.duplicate(true),
		"stock": context.vendors._stockByVendor.duplicate(true),
		"departureId": context.vendors._activeDepartureId,
	}


func _releaseGunstoreContext(context: Dictionary) -> void:
	context.vendors.free()
	context.locations.free()
	context.itemGenerator.free()
	context.party.free()


func _makeCatalog():
	var catalog = VendorCatalogScript.new()
	catalog.vendors = {
		"test_gunsmith": {
			"vendorId": "test_gunsmith", "kind": "gun", "displayName": "Test Gunsmith",
			"parentLocationId": "Lazysprings", "zoneId": "wild_west", "roomScene": ROOM_SCENE,
			"stock": { "mode": "rolled", "itemType": "weapon", "count": 6 },
		},
		"test_equipment": {
			"vendorId": "test_equipment", "kind": "equipment", "displayName": "Test Outfitter",
			"parentLocationId": "Lazysprings", "zoneId": "wild_west", "roomScene": ROOM_SCENE,
			"stock": { "mode": "rolled", "itemType": "equipment", "count": 4 },
		},
		"test_general": {
			"vendorId": "test_general", "kind": "general", "displayName": "Test General",
			"parentLocationId": "Lazysprings", "zoneId": "wild_west", "roomScene": ROOM_SCENE,
			"stock": { "mode": "fixed", "offers": [
				{ "offerId": "paregoric", "definitionId": "paregoric", "unitPrice": 20 },
			] },
		},
		"bad_count": {
			"vendorId": "bad_count", "kind": "gun", "displayName": "Bad Count",
			"parentLocationId": "Lazysprings", "zoneId": "wild_west", "roomScene": ROOM_SCENE,
			"stock": { "mode": "rolled", "itemType": "weapon", "count": 0 },
		},
		"bad_type": {
			"vendorId": "bad_type", "kind": "equipment", "displayName": "Bad Type",
			"parentLocationId": "Lazysprings", "zoneId": "wild_west", "roomScene": ROOM_SCENE,
			"stock": { "mode": "rolled", "itemType": "weapon", "count": 2 },
		},
	}
	return catalog


func _check(condition: bool, message: String) -> void:
	if !condition:
		failures += 1
		printerr("CHECK FAILED: ", message)
