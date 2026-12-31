extends SceneTree

## Headless validation for the Location vendor data foundations (Docs/System
## Design/Location Vendors Implementation.md): item/map/Zone/vendor
## schemas, cross-data references and the pricing value model.
## Run with: godot --headless --script res://Tests/TestVendorData.gd

const VendorCatalogScript = preload("res://Data/Vendors/VendorCatalog.gd")
const VendorPricingScript = preload("res://Data/Vendors/VendorPricing.gd")
const SecretMapDataScript = preload("res://Data/Overworld/SecretMapData.gd")
const EncounterPoolDataScript = preload("res://Data/Shootout/EncounterPoolData.gd")
const ZoneCatalogScript = preload("res://Overworld/OverworldZoneCatalog.gd")
const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const InventoryRulesScript = preload("res://Globals/InventoryRules.gd")
const ItemGenerationScript = preload("res://Globals/ItemGeneration.gd")
const NewspaperDataScript = preload("res://Data/Vendors/NewspaperData.gd")

const ROOM_SCENE := "res://UI/Journal/Journal.tscn"
const MAP_MANIFEST := "res://Data/Overworld/OverworldMapData.tres"

var failures = 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var zoneCatalog = ZoneCatalogScript.new()
	var itemCatalog = ItemCatalogScript.new()
	var secretMaps = SecretMapDataScript.new()
	var mapData = load(MAP_MANIFEST)

	print("--- Production data lint ---")
	var catalog = VendorCatalogScript.new()
	_check(catalog.validate({ "zoneCatalog": zoneCatalog, "itemCatalog": itemCatalog, "secretMapData": secretMaps, "mapData": mapData }).is_empty(), "production vendor data validates")
	var generalOfferIds := []
	for offer in catalog.getFixedOffers("lazysprings_general"):
		generalOfferIds.append(str(offer.get("offerId", "")))
	_check(!generalOfferIds.has("canyon_cache_map") and generalOfferIds.has("frontier_cache_map"), "the obsolete Canyon Cache Map offer is removed")
	var gunstoreOffers := {}
	for offer in catalog.getFixedOffers("lazysprings_gunstore"):
		gunstoreOffers[str(offer.get("definitionId", ""))] = offer
	_check(gunstoreOffers.size() == 3, "the gunstore exposes three fixed offers alongside rolled gear")
	_check(int(gunstoreOffers.get("gunpowder_stick", {}).get("stock", 0)) == 8 and int(gunstoreOffers.get("gunpowder_stick", {}).get("unitPrice", 0)) == 35, "Gunpowder Stick is stocked at 8 for 35")
	_check(int(gunstoreOffers.get("liquid_skull_bottle", {}).get("stock", 0)) == 8 and int(gunstoreOffers.get("liquid_skull_bottle", {}).get("unitPrice", 0)) == 40, "Liquid Skull Bottle is stocked at 8 for 40")
	_check(int(gunstoreOffers.get("shrapnel_kaboom", {}).get("stock", 0)) == 8 and int(gunstoreOffers.get("shrapnel_kaboom", {}).get("unitPrice", 0)) == 45, "Shrapnel Kaboom is stocked at 8 for 45")
	_check(!gunstoreOffers.has("cowboy_lasso"), "the gunstore no longer guarantees a fixed Cowboy Lasso offer")
	_testItemCatalog(itemCatalog)
	_testSecretMaps(secretMaps, itemCatalog, mapData)
	_testEncounterPools(zoneCatalog)
	_testNewspaperData(zoneCatalog, _authoredPools())
	_testVendorFixtures(zoneCatalog, itemCatalog, secretMaps, mapData)
	_testPricing()
	_testMapInventory()

	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	quit(failures)


func _encounterNames() -> Array:
	var names := []
	for fileName in DirAccess.get_files_at("res://Data/Shootout/Encounters"):
		if fileName.ends_with(".gd"):
			names.append(fileName.get_basename())
	return names


func _authoredPools():
	var pools = EncounterPoolDataScript.new()
	pools.loadProductionPools()
	return pools


func _testItemCatalog(itemCatalog) -> void:
	print("\n--- Item catalog functional definitions ---")
	_check(itemCatalog.validate().is_empty(), "item catalog validates: %s" % [itemCatalog.validate()])
	var combatNames = {}
	for fileName in DirAccess.get_files_at("res://Data/Shootout/Items"):
		if !fileName.ends_with(".gd"):
			continue
		var entry = load("res://Data/Shootout/Items/" + fileName).new()
		combatNames[str(entry.data.get("name", ""))] = true
		entry.free()
	for definitionId in itemCatalog.definitions:
		var definition = itemCatalog.getDefinition(definitionId)
		if definition.itemType == "consumable":
			_check(combatNames.has(definition.combatId), "consumable '%s' resolves combat item '%s'" % [definitionId, definition.combatId])
	_check(itemCatalog.getDefinition("multi_heal").combatId == "multiHeal", "Doctor's Kit maps to the MultiHeal combat item")
	_check(itemCatalog.getDefinition("frontier_cache_map").itemType == "map", "map item type is supported")
	_check(!itemCatalog.definitions.has("canyon_cache_map"), "the obsolete Canyon Cache Map item is removed")

	var broken = ItemCatalogScript.new()
	broken.definitions["bad_map"] = {
		"definitionId": "bad_map", "itemType": "map", "name": "Bad Map", "category": "maps",
		"description": "Invalid fixture.", "stackLimit": 1, "droppable": true, "sprite": "",
		"effect": { "kind": "reveal_map", "mapId": "" },
	}
	_check(!broken.validate().is_empty(), "map without mapId fails item validation")
	broken = ItemCatalogScript.new()
	broken.definitions["paregoric"]["combatId"] = ""
	_check(!broken.validate().is_empty(), "consumable without combatId fails item validation")


func _testSecretMaps(secretMaps, itemCatalog, mapData) -> void:
	print("\n--- Secret maps ---")
	_check(secretMaps.validate(itemCatalog, mapData).is_empty(), "production secret maps validate: %s" % [secretMaps.validate(itemCatalog, mapData)])
	var targets = secretMaps.getMapTargets("frontier_cache_map")
	_check(!targets.is_empty(), "production map has authored targets")
	for mapId in secretMaps.maps:
		var mapTargets = secretMaps.getMapTargets(mapId)
		_check(!mapTargets.is_empty(), "production map '%s' has authored targets" % mapId)
		for target in mapTargets:
			_check(!mapData.resolveLocation(target.targetId).is_empty(), "map target '%s' resolves in the manifest" % target.targetId)
			# Only manifest Locations authored as secret are revealable.
			var entry: Dictionary = mapData.resolveSecretLocation(target.targetId)
			_check(!entry.is_empty() and str(entry.get("secret_id", "")) == target.targetId, "map target '%s' is authored as a secret Location" % target.targetId)
	_check(secretMaps.getMapTargets("frontier_cache_map").size() == 2 and targets[0].reward == "sapphire" and targets[1].reward == "emerald", "the frontier cache map authors both hidden caches and their rewards")
	_check(mapData.resolveSecretLocation("Gold Run").is_empty(), "Gold Run is not a secret Location")
	_check(!mapData.resolveLocation("Gold Run").is_empty() and str(mapData.resolveLocation("Gold Run").get("map_visibility", "always")) == "always", "Gold Run is an ordinary always-visible town")
	var alwaysVisible = SecretMapDataScript.new()
	alwaysVisible.maps["always_map"] = { "mapId": "always_map", "targetIds": ["Lazysprings"] }
	alwaysVisible.targets["Lazysprings"] = { "targetId": "Lazysprings", "kind": "location", "displayName": "Lazysprings", "icon": "secret_location" }
	_check(!alwaysVisible.validate(itemCatalog, mapData).is_empty(), "revealing an always-visible Location fails lint")

	var badMap = SecretMapDataScript.new()
	badMap.maps["broken"] = { "mapId": "broken", "targetIds": ["missing_target"] }
	badMap.maps["dup"] = { "mapId": "dup", "targetIds": ["missing_target", "missing_target"] }
	_check(!badMap.validate(itemCatalog, mapData).is_empty(), "unknown/duplicate targets fail map validation")

	var badItem = ItemCatalogScript.new()
	badItem.definitions["frontier_cache_map"]["effect"]["mapId"] = "does_not_exist"
	_check(!secretMaps.validate(badItem, mapData).is_empty(), "item reveal referencing a missing map fails cross-data lint")

	var secretItem = SecretMapDataScript.new()
	secretItem.targets["cache_one"] = { "targetId": "cache_one", "kind": "secret_item", "displayName": "Cache", "icon": "secret_item", "chunk": Vector2i(3, 14), "tile": Vector2i(40, 40), "reward": "paregoric" }
	secretItem.maps["cache_map"] = { "mapId": "cache_map", "targetIds": ["cache_one"] }
	_check(secretItem.validate(null, null).is_empty(), "valid secret-item target passes schema lint")
	secretItem.targets["cache_one"]["tile"] = Vector2i(99, 99)
	_check(!secretItem.validate(null, null).is_empty(), "out-of-chunk secret-item tile fails lint")


func _testEncounterPools(zoneCatalog) -> void:
	print("\n--- Encounter-pool schema ---")
	var productionPools = EncounterPoolDataScript.new()
	var authoredErrors := productionPools.validateAuthoredPools(zoneCatalog, _encounterNames())
	_check(authoredErrors.is_empty(), "authored Zone pools validate: %s" % [authoredErrors])
	_check(!productionPools.pools.is_empty(), "at least one Zone publishes a pool")
	_check(productionPools.getEntries("unpublished_zone").is_empty() and productionPools.getPublicEntries("unpublished_zone").is_empty(), "missing pools never fall back to a default encounter")

	var pools = EncounterPoolDataScript.new()
	var validEncounterId := "WildWestRaiders"
	pools.pools["wild_west"] = { "zoneId": "wild_west", "entries": [
		{ "encounter": "res://Data/Shootout/Encounters/WildWestRaiders.gd", "weight": 1 },
		{ "encounter": "res://Data/Shootout/Encounters/WildWestRaiders.gd", "weight": 2, "newspaperPublic": false },
	] }
	_check(pools.validate(zoneCatalog, [validEncounterId]).is_empty(), "valid pool fixture passes lint")
	_check(pools.getPublicEntries("wild_west").size() == 1, "newspaperPublic=false entries are excluded from reports")

	var badPools = EncounterPoolDataScript.new()
	badPools.pools["unknown_zone"] = { "zoneId": "unknown_zone", "entries": [{ "encounter": "res://missing.gd", "weight": 0 }] }
	_check(!badPools.validate(zoneCatalog, []).is_empty(), "unknown Zone, missing encounter and zero weight fail lint")


func _testNewspaperData(zoneCatalog, encounterPools) -> void:
	print("\n--- Newspaper copy ---")
	var copy = NewspaperDataScript.new()
	var errors := copy.validate(zoneCatalog, encounterPools)
	_check(errors.is_empty(), "authored newspaper copy validates: %s" % [errors])
	_check(copy.hasZone("wild_west") and copy.getHeadline("wild_west") != "" and copy.getEditorial("wild_west") != "", "the Wild West Zone has a headline and editorial")
	_check(!copy.getGeneralTips("wild_west").is_empty(), "the Wild West Zone has general tips")
	for entry in encounterPools.getPublicEntries("wild_west"):
		var encounterId := str(entry.get("encounter", "")).get_file().get_basename()
		_check(!copy.getEncounterTips("wild_west", encounterId).is_empty(), "published encounter '%s' has authored tips" % encounterId)

	var badCopy = NewspaperDataScript.new()
	badCopy.zones["missing_zone"] = { "zoneId": "missing_zone", "headline": "H", "editorial": "E" }
	_check(!badCopy.validate(zoneCatalog, null).is_empty(), "an unknown Zone fails copy lint")
	badCopy = NewspaperDataScript.new()
	badCopy.zones["wild_west"]["headline"] = ""
	_check(!badCopy.validate(zoneCatalog, null).is_empty(), "a missing headline fails copy lint")
	badCopy = NewspaperDataScript.new()
	badCopy.zones["wild_west"]["generalTips"] = [""]
	_check(!badCopy.validate(zoneCatalog, null).is_empty(), "an empty tip fails copy lint")
	badCopy = NewspaperDataScript.new()
	badCopy.zones["wild_west"]["encounterTips"] = { "DoesNotExist": ["tip"] }
	_check(!badCopy.validate(zoneCatalog, encounterPools).is_empty(), "tips for an unpublished encounter fail copy lint")


func _testVendorFixtures(zoneCatalog, itemCatalog, secretMaps, mapData) -> void:
	print("\n--- Vendor catalog fixtures ---")
	var fixture = _validVendors()
	var catalog = VendorCatalogScript.new()
	catalog.vendors = fixture
	var dependencies = { "zoneCatalog": zoneCatalog, "itemCatalog": itemCatalog, "secretMapData": secretMaps, "mapData": mapData }
	_check(catalog.validate(dependencies).is_empty(), "valid vendor fixtures pass lint: %s" % [catalog.validate(dependencies)])
	_check(catalog.getFixedOffers("test_general").size() == 2, "fixed offers expose authored order")
	_check(catalog.getFixedOffers("test_gunsmith").size() == 2, "rolled vendors expose their fixed offers")

	var mutations = [
		["unknown_zone", func(v): v["test_general"]["zoneId"] = "missing_zone"],
		["missing_room", func(v): v["test_general"]["roomScene"] = "res://missing.tscn"],
		["general_rolled", func(v): v["test_general"]["stock"]["mode"] = "rolled"],
		["gun_fixed", func(v): v["test_gunsmith"]["stock"]["mode"] = "fixed"],
		["gun_wrong_type", func(v): v["test_gunsmith"]["stock"]["itemType"] = "equipment"],
		["bad_count", func(v): v["test_gunsmith"]["stock"]["count"] = 0],
		["bad_price", func(v): v["test_general"]["stock"]["offers"][0]["unitPrice"] = 0],
		["duplicate_offer", func(v): v["test_general"]["stock"]["offers"][1]["offerId"] = "paregoric"],
		["unknown_item", func(v): v["test_general"]["stock"]["offers"][0]["definitionId"] = "missing_item"],
		["bank_stock", func(v): v["test_bank"]["stock"] = { "mode": "fixed", "offers": [] }],
		["fixed_offer_stock", func(v): v["test_gunsmith"]["stock"]["fixedOffers"][0]["stock"] = 0],
		["fixed_offer_price", func(v): v["test_gunsmith"]["stock"]["fixedOffers"][0]["unitPrice"] = 0],
		["fixed_offer_definition", func(v): v["test_gunsmith"]["stock"]["fixedOffers"][1]["definitionId"] = "missing_weapon"],
		["fixed_offer_duplicate", func(v): v["test_gunsmith"]["stock"]["fixedOffers"][1]["offerId"] = "gunpowder_stick"],
	]
	for entry in mutations:
		var mutated = fixture.duplicate(true)
		entry[1].call(mutated)
		var mutatedCatalog = VendorCatalogScript.new()
		mutatedCatalog.vendors = mutated
		_check(!mutatedCatalog.validate(dependencies).is_empty(), "vendor mutation '%s' fails lint" % entry[0])

	var emptyMaps = SecretMapDataScript.new()
	emptyMaps.maps = {}
	emptyMaps.targets = {}
	var mapOfferCatalog = VendorCatalogScript.new()
	mapOfferCatalog.vendors = { "test_general": {
		"vendorId": "test_general", "kind": "general", "displayName": "General", "parentLocationId": "Lazysprings",
		"zoneId": "wild_west", "roomScene": ROOM_SCENE,
		"stock": { "mode": "fixed", "offers": [{ "offerId": "map", "definitionId": "frontier_cache_map", "unitPrice": 75 }] },
	}}
	_check(!mapOfferCatalog.validate({ "zoneCatalog": zoneCatalog, "itemCatalog": itemCatalog, "secretMapData": emptyMaps }).is_empty(), "map offer without reveal data fails lint")


func _validVendors() -> Dictionary:
	return {
		"test_general": {
			"vendorId": "test_general", "kind": "general", "displayName": "Test General",
			"parentLocationId": "Lazysprings", "zoneId": "wild_west", "roomScene": ROOM_SCENE,
			"stock": { "mode": "fixed", "offers": [
				{ "offerId": "paregoric", "definitionId": "paregoric", "unitPrice": 20 },
				{ "offerId": "frontier_cache_map", "definitionId": "frontier_cache_map", "unitPrice": 75 },
			] },
		},
		"test_gunsmith": {
			"vendorId": "test_gunsmith", "kind": "gun", "displayName": "Test Gunsmith",
			"parentLocationId": "Lazysprings", "zoneId": "wild_west", "roomScene": ROOM_SCENE,
			"stock": { "mode": "rolled", "itemType": "weapon", "count": 6, "fixedOffers": [
				{ "offerId": "gunpowder_stick", "definitionId": "gunpowder_stick", "stock": 8, "unitPrice": 35 },
				{ "offerId": "cowboy_lasso", "definitionId": "cowboy_lasso", "stock": 1, "unitPrice": 120 },
			] },
		},
		"test_bank": {
			"vendorId": "test_bank", "kind": "bank", "displayName": "Test Bank",
			"parentLocationId": "Lazysprings", "zoneId": "wild_west", "roomScene": ROOM_SCENE,
		},
	}


func _testPricing() -> void:
	print("\n--- Vendor pricing ---")
	var pricing = VendorPricingScript.new()
	_check(pricing.validateData().is_empty(), "pricing data validates: %s" % [pricing.validateData()])
	var baseValue := int(pricing.weaponData.baseValues.get("cattleman", 0))
	var patternPrice := 4
	_check(baseValue > 0, "the worked pattern-pricing example names an authored weapon base")
	var patternInput := {
		"definitionId": "cattleman", "itemType": "weapon", "rarity": "common",
		"prefix": { "name": "Deadeye's", "stat": "cylinderIncrease", "value": [1, 0] },
		"suffix": {}, "stats": { "cylinderIncrease": [1, 0] },
	}
	var patternQuote: Dictionary = pricing.quoteGear(patternInput)
	_check(patternQuote.success and patternQuote.gearValue == baseValue + patternPrice, "pattern pricing adds the authored affix value to the weapon base, got %s" % str(patternQuote))
	var rareInput := patternInput.duplicate(true)
	rareInput["rarity"] = "rare"
	var rareQuote: Dictionary = pricing.quoteGear(rareInput)
	_check(rareQuote.success and rareQuote.gearValue == int(round(baseValue * 2.25)) + patternPrice, "rarity scales the base while keeping the authored pattern price, got %s" % str(rareQuote))
	var legacyInput := patternInput.duplicate(true)
	legacyInput["prefix"]["value"] = 2
	legacyInput["stats"] = { "cylinderIncrease": 2 }
	var patternLegacyQuote: Dictionary = pricing.quoteGear(legacyInput)
	_check(patternLegacyQuote.success and patternLegacyQuote.gearValue == baseValue + patternPrice, "legacy scalar stays sellable at the flat point fallback, got %s" % str(patternLegacyQuote))
	var unauthoredInput := patternInput.duplicate(true)
	unauthoredInput["prefix"]["value"] = [3, 3]
	unauthoredInput["stats"] = { "cylinderIncrease": [3, 3] }
	_check(pricing.quoteGear(unauthoredInput).reason == "invalid_affix", "an unauthored pattern fails closed instead of inventing a price")
	var malformedInput := patternInput.duplicate(true)
	malformedInput["prefix"]["value"] = [9, 0]
	_check(pricing.quoteGear(malformedInput).reason == "invalid_affix", "a malformed pattern affix fails pricing closed")
	var generator = ItemGenerationScript.new()
	for rarity in ["common", "uncommon", "rare", "epic"]:
		var weapon = generator.generateWeapon({ "rarity": rarity, "family": "revolver" })
		var weaponQuote = pricing.quoteGear(weapon)
		_check(weaponQuote.success, "weapon '%s' quotes" % rarity)
		_check(weaponQuote.buyPrice >= 1 and weaponQuote.sellPrice >= 1, "prices are positive for %s" % rarity)
		_check(weaponQuote.sellPrice <= weaponQuote.buyPrice, "sale never exceeds purchase for %s" % rarity)
		if weaponQuote.buyPrice > 1:
			_check(weaponQuote.sellPrice < weaponQuote.buyPrice, "no arbitrage when purchase is above 1 for %s" % rarity)
		var equipment = generator.generateEquipment({ "rarity": rarity })
		_check(pricing.quoteGear(equipment).success, "equipment '%s' quotes" % rarity)
	var legendary = generator.generateLegendary("widowmaker")
	_check(pricing.quoteGear(legendary).success, "legendary quotes from its base value")

	var missing = generator.generateWeapon({ "rarity": "common", "family": "revolver" })
	missing["definitionId"] = "missing_weapon"
	var missingQuote = pricing.quoteGear(missing)
	_check(!missingQuote.success and missingQuote.reason == "missing_base_value", "missing base value fails closed")
	var badAffix = generator.generateWeapon({ "rarity": "common", "family": "revolver" })
	badAffix["prefix"]["stat"] = "missing_stat"
	_check(pricing.quoteGear(badAffix).reason == "unknown_affix", "unknown affix stat fails closed")
	var legacy = generator.generateWeapon({ "rarity": "common", "family": "revolver" })
	legacy["prefix"] = { "name": "Rattlesnake's", "stat": "poisonAffliction", "value": 5 }
	var legacyQuote = pricing.quoteGear(legacy)
	_check(legacyQuote.success, "a legacy excluded affix keeps its record and stays sellable, got reason '%s'" % str(legacyQuote.reason))

	var brokenPricing = VendorPricingScript.new()
	brokenPricing.weaponData.baseValues.erase("cattleman")
	_check(!brokenPricing.validateData().is_empty(), "missing authored value fails pricing lint")
	brokenPricing = VendorPricingScript.new()
	brokenPricing.globalSellRatio = 1.0
	_check(!brokenPricing.validateData().is_empty(), "sell ratio at/above 1 fails pricing lint")
	generator.free()


func _testMapInventory() -> void:
	print("\n--- Map inventory support ---")
	var catalog = ItemCatalogScript.new()
	var rules = InventoryRulesScript.new()
	var plan = rules.planAdd([], [catalog.makeStackable("frontier_cache_map", 1)], 2, catalog, 1)
	_check(plan.success and plan.inventory.size() == 1, "map items are valid stackable inventory entries")
	_check(plan.inventory[0].itemType == "map", "map item identity survives planning")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("CHECK FAILED: ", message)
