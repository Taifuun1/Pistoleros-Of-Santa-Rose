extends RefCounted
class_name VendorCatalog

## Stable vendor definitions (Docs/System Design/Iterative/Location Vendors
## Implementation.md, Vendor catalog). Production vendors cover the Lazysprings
## resupply street; later towns add their own entries, and tests inject fixtures.
## Display names are never keys, and stock rules reference only known Zone ids,
## item definitions and room scenes.

const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const SecretMapDataScript = preload("res://Data/Overworld/SecretMapData.gd")
const ZoneCatalogScript = preload("res://Overworld/OverworldZoneCatalog.gd")
const WeaponDataScript = preload("res://Data/Items/WeaponData.gd")

const KINDS = ["general", "gun", "equipment", "bank", "newspaper"]
const FIXED_KINDS = ["general"]
const ROLLED_KINDS = ["gun", "equipment"]
const NO_STOCK_KINDS = ["bank", "newspaper"]
const ROLLED_ITEM_TYPE = { "gun": "weapon", "equipment": "equipment" }

## Production vendors: the Lazysprings resupply street. Each kind maps to its
## authored interior; later towns add their own entries.
var vendors = {
	"lazysprings_general": {
		"vendorId": "lazysprings_general",
		"kind": "general",
		"displayName": "Lazysprings General Store",
		"parentLocationId": "Lazysprings",
		"zoneId": "wild_west",
		"roomScene": "res://Location/Vendors/Interiors/LazyspringsGeneralStore.tscn",
		"stock": { "mode": "fixed", "offers": [
			{ "offerId": "paregoric", "definitionId": "paregoric", "unitPrice": 20 },
			{ "offerId": "doctors_kit", "definitionId": "multi_heal", "unitPrice": 55 },
			{ "offerId": "laudanum", "definitionId": "laudanum", "unitPrice": 30 },
			{ "offerId": "smelling_salts", "definitionId": "smelling_salts", "unitPrice": 25 },
			{ "offerId": "nettle_pouch", "definitionId": "nettle_pouch", "unitPrice": 35 },
			{ "offerId": "frontier_cache_map", "definitionId": "frontier_cache_map", "unitPrice": 120 },
			# Ordinary supplies are unlimited general-store offers at their
			# canonical authored price (Docs/Supply Feature.md §8).
			{ "offerId": "apple", "definitionId": "apple", "unitPrice": 3 },
			{ "offerId": "bread", "definitionId": "bread", "unitPrice": 3 },
			{ "offerId": "beans", "definitionId": "beans", "unitPrice": 3 },
			{ "offerId": "cabbage", "definitionId": "cabbage", "unitPrice": 3 },
			{ "offerId": "carrot", "definitionId": "carrot", "unitPrice": 6 },
			{ "offerId": "corn", "definitionId": "corn", "unitPrice": 6 },
			{ "offerId": "ham", "definitionId": "ham", "unitPrice": 8 },
			{ "offerId": "peach", "definitionId": "peach", "unitPrice": 8 },
			{ "offerId": "spam", "definitionId": "spam", "unitPrice": 8 },
			{ "offerId": "tomato", "definitionId": "tomato", "unitPrice": 8 },
			{ "offerId": "barley", "definitionId": "barley", "unitPrice": 8 },
			{ "offerId": "salt", "definitionId": "salt", "unitPrice": 8 },
			{ "offerId": "apple_jack", "definitionId": "apple_jack", "unitPrice": 15 },
			{ "offerId": "cider", "definitionId": "cider", "unitPrice": 5 },
			{ "offerId": "gin", "definitionId": "gin", "unitPrice": 15 },
			{ "offerId": "sarsaparilla", "definitionId": "sarsaparilla", "unitPrice": 12 },
			{ "offerId": "whiskey", "definitionId": "whiskey", "unitPrice": 5 },
			{ "offerId": "church_goers", "definitionId": "church_goers", "unitPrice": 8 },
			{ "offerId": "gold_rush", "definitionId": "gold_rush", "unitPrice": 8 },
			{ "offerId": "good_samaritan", "definitionId": "good_samaritan", "unitPrice": 8 },
			{ "offerId": "virginio", "definitionId": "virginio", "unitPrice": 8 },
			{ "offerId": "wild_west", "definitionId": "wild_west", "unitPrice": 8 },
			{ "offerId": "bare_ankle", "definitionId": "bare_ankle", "unitPrice": 12 },
			{ "offerId": "curvy_cowgirl", "definitionId": "curvy_cowgirl", "unitPrice": 12 },
			{ "offerId": "rough_rider", "definitionId": "rough_rider", "unitPrice": 12 },
			{ "offerId": "saloon_madam", "definitionId": "saloon_madam", "unitPrice": 25 },
			{ "offerId": "wagon_parts", "definitionId": "wagon_parts", "unitPrice": 5 },
			{ "offerId": "wagon_tools", "definitionId": "wagon_tools", "unitPrice": 10 },
		], "fixedOffers": [
			# Camp is general-store bounded stock: two per store per Trail cycle.
			{ "offerId": "camp", "definitionId": "camp", "stock": 2, "unitPrice": 20 },
		] },
	},
	"lazysprings_gunstore": {
		"vendorId": "lazysprings_gunstore",
		"kind": "gun",
		"displayName": "Lazysprings Gunstore",
		"parentLocationId": "Lazysprings",
		"zoneId": "wild_west",
		"roomScene": "res://Location/Vendors/Interiors/LazyspringsGunstore.tscn",
		"stock": { "mode": "rolled", "itemType": "weapon", "count": 6, "fixedOffers": [
			{ "offerId": "gunpowder_stick", "definitionId": "gunpowder_stick", "stock": 8, "unitPrice": 35 },
			{ "offerId": "liquid_skull_bottle", "definitionId": "liquid_skull_bottle", "stock": 8, "unitPrice": 40 },
			{ "offerId": "shrapnel_kaboom", "definitionId": "shrapnel_kaboom", "stock": 8, "unitPrice": 45 },
		] },
	},
	"lazysprings_outfitter": {
		"vendorId": "lazysprings_outfitter",
		"kind": "equipment",
		"displayName": "Lazysprings Outfitter",
		"parentLocationId": "Lazysprings",
		"zoneId": "wild_west",
		"roomScene": "res://Location/Vendors/Interiors/LazyspringsOutfitter.tscn",
		"stock": { "mode": "rolled", "itemType": "equipment", "count": 5 },
	},
	"lazysprings_bank": {
		"vendorId": "lazysprings_bank",
		"kind": "bank",
		"displayName": "Lazysprings Bank",
		"parentLocationId": "Lazysprings",
		"zoneId": "wild_west",
		"roomScene": "res://Location/Vendors/Interiors/LazyspringsBank.tscn",
	},
	"lazysprings_newspaper": {
		"vendorId": "lazysprings_newspaper",
		"kind": "newspaper",
		"displayName": "Lazysprings Newspaper",
		"parentLocationId": "Lazysprings",
		"zoneId": "wild_west",
		"roomScene": "res://Location/Vendors/Interiors/LazyspringsNewspaper.tscn",
	},
}


func hasVendor(vendorId: String) -> bool:
	return vendors.has(vendorId)


func getVendor(vendorId: String) -> Dictionary:
	if !vendors.has(vendorId):
		return {}
	return vendors[vendorId].duplicate(true)


func getFixedOffers(vendorId: String) -> Array:
	if !vendors.has(vendorId):
		return []
	var stock = vendors[vendorId].get("stock", {})
	if !(stock is Dictionary):
		return []
	var offers = []
	var catalogOffers = stock.get("offers", null)
	if catalogOffers is Array:
		offers.append_array(catalogOffers.duplicate(true))
	var fixedOffers = stock.get("fixedOffers", null)
	if fixedOffers is Array:
		offers.append_array(fixedOffers.duplicate(true))
	return offers


## Validates the catalog and its injected data dependencies. Recognized
## dependency keys: zoneCatalog, itemCatalog, secretMapData, mapData, weaponData.
func validate(dependencies := {}) -> Array:
	var errors = []
	var zoneCatalog = dependencies.get("zoneCatalog", null)
	if zoneCatalog == null:
		zoneCatalog = ZoneCatalogScript.new()
	var itemCatalog = dependencies.get("itemCatalog", null)
	if itemCatalog == null:
		itemCatalog = ItemCatalogScript.new()
	var secretMapData = dependencies.get("secretMapData", null)
	if secretMapData == null:
		secretMapData = SecretMapDataScript.new()
	var weaponData = dependencies.get("weaponData", null)
	if weaponData == null:
		weaponData = WeaponDataScript.new()
	var mapData = dependencies.get("mapData", null)

	errors.append_array(zoneCatalog.validate())
	errors.append_array(itemCatalog.validate())
	errors.append_array(secretMapData.validate(itemCatalog, mapData))

	for vendorId in vendors:
		var vendor = vendors[vendorId]
		if !(vendor is Dictionary):
			errors.append("vendor '%s' must be a Dictionary" % vendorId)
			continue
		if str(vendor.get("vendorId", "")) != vendorId:
			errors.append("vendor '%s': vendorId must match its key" % vendorId)
		var kind = str(vendor.get("kind", ""))
		if !KINDS.has(kind):
			errors.append("vendor '%s': unknown kind '%s'" % [vendorId, kind])
		if str(vendor.get("displayName", "")) == "":
			errors.append("vendor '%s': missing displayName" % vendorId)
		if str(vendor.get("parentLocationId", "")) == "":
			errors.append("vendor '%s': missing parentLocationId" % vendorId)
		var zoneId = str(vendor.get("zoneId", ""))
		if !zoneCatalog.hasZone(zoneId):
			errors.append("vendor '%s': unknown Zone id '%s'" % [vendorId, zoneId])
		var roomScene = str(vendor.get("roomScene", ""))
		if !roomScene.begins_with("res://") or !ResourceLoader.exists(roomScene):
			errors.append("vendor '%s': room scene does not exist" % vendorId)
		errors.append_array(_validateStock(vendorId, kind, vendor.get("stock", null), itemCatalog, secretMapData, weaponData))
	return errors


func _validateStock(vendorId: String, kind: String, stock, itemCatalog, secretMapData, weaponData) -> Array:
	var errors = []
	var prefix = "vendor '%s' stock" % vendorId
	if NO_STOCK_KINDS.has(kind):
		if stock != null:
			errors.append("%s: %s vendors must not declare stock" % [prefix, kind])
		return errors
	if !(stock is Dictionary):
		errors.append("%s: must be a Dictionary" % prefix)
		return errors
	var mode = str(stock.get("mode", ""))
	if FIXED_KINDS.has(kind):
		if mode != "fixed":
			errors.append("%s: %s vendors require mode 'fixed'" % [prefix, kind])
			return errors
		errors.append_array(_validateFixedOffers(prefix, stock.get("offers", null), itemCatalog, secretMapData, weaponData, false))
		if stock.has("fixedOffers"):
			errors.append_array(_validateFixedOffers(prefix + " fixedOffers", stock.get("fixedOffers", null), itemCatalog, secretMapData, weaponData, true))
		return errors
	if ROLLED_KINDS.has(kind):
		if mode != "rolled":
			errors.append("%s: %s vendors require mode 'rolled'" % [prefix, kind])
			return errors
		var expectedType = ROLLED_ITEM_TYPE[kind]
		var itemType = str(stock.get("itemType", ""))
		if itemType != expectedType:
			errors.append("%s: %s vendors require itemType '%s'" % [prefix, kind, expectedType])
		var count = stock.get("count", null)
		if typeof(count) != TYPE_INT or int(count) <= 0:
			errors.append("%s: count must be a positive integer" % prefix)
		if stock.has("fixedOffers"):
			errors.append_array(_validateFixedOffers(prefix + " fixedOffers", stock.get("fixedOffers", null), itemCatalog, secretMapData, weaponData, true))
		return errors
	errors.append("%s: unsupported vendor kind '%s'" % [prefix, kind])
	return errors


func _validateFixedOffers(prefix: String, offers, itemCatalog, secretMapData, weaponData, requireStock: bool) -> Array:
	var errors = []
	if !(offers is Array) or offers.is_empty():
		errors.append("%s: fixed stock requires a non-empty offers Array" % prefix)
		return errors
	var seenOffers = {}
	for index in offers.size():
		var offer = offers[index]
		if !(offer is Dictionary):
			errors.append("%s offer %d: must be a Dictionary" % [prefix, index])
			continue
		var offerId = str(offer.get("offerId", ""))
		if offerId == "":
			errors.append("%s offer %d: missing offerId" % [prefix, index])
		elif seenOffers.has(offerId):
			errors.append("%s: duplicate offerId '%s'" % [prefix, offerId])
		seenOffers[offerId] = true
		var definitionId = str(offer.get("definitionId", ""))
		var definition = itemCatalog.getDefinition(definitionId) if definitionId != "" else {}
		if definition.is_empty():
			if definitionId == "" or !requireStock or weaponData == null or weaponData.getWeaponBase(definitionId).is_empty():
				errors.append("%s offer '%s': unknown item definition" % [prefix, offerId])
		elif definition.get("itemType", "") == "map":
			var mapId = str(definition.get("effect", {}).get("mapId", ""))
			if !secretMapData.hasMap(mapId):
				errors.append("%s offer '%s': map definition '%s' has no reveal data" % [prefix, offerId, mapId])
		var unitPrice = offer.get("unitPrice", null)
		if typeof(unitPrice) != TYPE_INT or int(unitPrice) <= 0:
			errors.append("%s offer '%s': unitPrice must be a positive integer" % [prefix, offerId])
		elif !definition.is_empty() and str(definition.get("itemType", "")) == "supply":
			if int(unitPrice) != int(definition.get("unitPrice", -1)):
				errors.append("%s offer '%s': supply unitPrice must match the authored %d" % [prefix, offerId, int(definition.get("unitPrice", 0))])
			if str(definition.get("supplyKind", "")) == "camp" and !requireStock:
				errors.append("%s offer '%s': Camp must be a bounded fixedOffers entry" % [prefix, offerId])
		if requireStock:
			var remaining = offer.get("stock", null)
			if typeof(remaining) != TYPE_INT or int(remaining) <= 0:
				errors.append("%s offer '%s': stock must be a positive integer" % [prefix, offerId])
	return errors
