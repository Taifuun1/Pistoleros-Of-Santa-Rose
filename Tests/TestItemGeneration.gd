extends Node

## Scene-run validation for the item generation system.
## Run as TestItemGeneration.tscn.

const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const WeaponDataScript = preload("res://Data/Items/WeaponData.gd")
const CylinderPatternsScript = preload("res://Globals/CylinderPatterns.gd")

var failures = 0


func _ready() -> void:
	_run()


func _run() -> void:
	seed(12345)
	var generator = load("res://Globals/ItemGeneration.gd").new()
	generator._loadData()

	print("--- Seeded rarity smoke over 1000 rolls ---")
	var counts = {}
	for i in 1000:
		var rarity = generator.rollRarity()
		counts[rarity] = counts.get(rarity, 0) + 1
	var observedTotal := 0
	for rarity in counts:
		_check(["common", "uncommon", "rare", "epic"].has(str(rarity)), "seeded rarity roll returns a configured tier, got %s" % str(rarity))
		observedTotal += int(counts[rarity])
	_check(observedTotal == 1000 and counts.size() > 0, "seeded rarity smoke exercises configured tiers and returns a tier every roll, got %s" % str(counts))

	print("\n--- Stable definition ids are unique and non-empty ---")
	var weaponIds = {}
	for family in generator.weaponData.weaponFamilies:
		for base in generator.weaponData.weaponFamilies[family]:
			var weaponId = str(base.get("id", ""))
			_check(weaponId != "", "weapon base missing id: %s" % base["name"])
			_check(not weaponIds.has(weaponId), "duplicate weapon id: %s" % weaponId)
			weaponIds[weaponId] = true
	var equipmentIds = {}
	for slot in generator.equipmentData.genericBases:
		var genericId = str(generator.equipmentData.genericBases[slot].get("id", ""))
		_check(genericId != "", "generic equipment missing id: %s" % slot)
		_check(not equipmentIds.has(genericId), "duplicate equipment id: %s" % genericId)
		equipmentIds[genericId] = true
	for zoneKey in generator.equipmentData.zones:
		for entry in generator.equipmentData.zones[zoneKey]["items"]:
			var entryId = str(entry.get("id", ""))
			_check(entryId != "", "zone equipment missing id: %s" % entry["name"])
			_check(not equipmentIds.has(entryId), "duplicate equipment id: %s" % entryId)
			equipmentIds[entryId] = true

	print("\n--- Item catalog validates the production definitions ---")
	var catalog = ItemCatalogScript.new()
	var catalogErrors = catalog.validate()
	_check(catalogErrors.is_empty(), "catalog errors: %s" % [catalogErrors])
	var paregoric = catalog.getDefinition("paregoric")
	_check(paregoric.get("stackLimit", 0) == 5, "Paregoric stack limit must be 5")
	_check(paregoric.get("combatId", "") == "Paregoric", "Paregoric combatId mismatch")
	_check(catalog.makeStackable("paregoric", 3).get("quantity", 0) == 3, "makeStackable quantity mismatch")
	_check(catalog.makeStackable("missing", 1).is_empty(), "unknown stackable should return {}")

	print("\n--- One weapon per forced rarity ---")
	for rarity in ["common", "uncommon", "rare", "epic"]:
		var item = generator.generateWeapon({ "rarity": rarity })
		print(item["name"], " | baseDamage: ", item["baseDamage"], " | stats: ", item["stats"])
		_checkItem(item, "weapon", rarity)

	print("\n--- One weapon per family ---")
	for family in ["revolver", "rifle", "shotgun"]:
		var item = generator.generateWeapon({ "family": family, "rarity": "rare" })
		print(item["name"])
		_check(item["family"] == family, "family mismatch: %s" % item["name"])

	print("\n--- Per-weapon base stat ranges drive the rolled base damage ---")
	var sampleWeapons := { "revolver": "colt_paterson", "rifle": "winchester_37", "shotgun": "colt_1839" }
	for family in sampleWeapons:
		var definitionId := str(sampleWeapons[family])
		var weaponBase: Dictionary = generator.weaponData.getWeaponBase(definitionId)
		var damageRange = weaponBase.get("baseStats", {}).get("damage", null)
		_check(damageRange is Dictionary and (damageRange as Dictionary).has("min") and (damageRange as Dictionary).has("max"), "weapon base '%s' authors a damage range" % definitionId)
		if !(damageRange is Dictionary):
			continue
		for rarity in ["common", "uncommon", "rare", "epic"]:
			var bonus := int(WeaponDataScript.RARITY_STAT_BONUS.get(rarity, 0))
			var observed := {}
			var rangeRng := RandomNumberGenerator.new()
			rangeRng.seed = 20261220
			for i in 25:
				var rolled = generator.generateWeapon({ "definitionId": definitionId, "family": family, "rarity": rarity, "rng": rangeRng })
				var damage := int(rolled.get("baseDamage", -1))
				var low := int(damageRange["min"]) + bonus
				var high := int(damageRange["max"]) + bonus
				_check(damage >= low and damage <= high, "'%s' %s base damage %d stays inside the weapon range %d..%d" % [definitionId, rarity, damage, low, high])
				observed[damage] = true
			print("%s %s rolled damage values: %s" % [definitionId, rarity, observed.keys()])

	print("\n--- Equipment per zone ---")
	for zoneKey in generator.getZoneKeys():
		var item = generator.generateEquipment({ "zone": zoneKey, "rarity": "uncommon" })
		print(item["name"], " | slot: ", item["slot"], " | zone: ", item["zone"])
		_checkItem(item, "equipment", "uncommon")

	print("\n--- All legendaries ---")
	for legendaryKey in generator.getLegendaryKeys():
		var item = generator.generateLegendary(legendaryKey)
		print(item["name"], " | ", item["rarityName"], " | stats: ", item["stats"])
		_check(item["rarity"] == "legendary", "legendary rarity wrong: %s" % legendaryKey)
		_check(item["definitionId"] == legendaryKey, "legendary definitionId mismatch: %s" % legendaryKey)
		_check(item["quantity"] == 1, "legendary quantity must be one: %s" % legendaryKey)
		_check(item["prefix"].is_empty() and item["suffix"].is_empty(), "legendary has no rolled affixes: %s" % legendaryKey)
	_check(generator.generateLegendary("does_not_exist").is_empty(), "unknown legendary should return {}")

	print("\n--- Name format matches doc example shape ---")
	var example = generator.generateWeapon({ "rarity": "rare", "family": "revolver" })
	_check(" " in example["name"], "name should contain spaces")
	_check(!example["prefix"].is_empty() and example["name"].begins_with("Well-Kept " + example["prefix"]["name"]), "rare weapon name starts with rarity + prefix, got %s" % example["name"])
	_check(!example["suffix"].is_empty() and example["name"].ends_with(example["suffix"]["name"]), "rare weapon name ends with suffix, got %s" % example["name"])

	print("\n--- Sprite rolling ---")
	for i in 10:
		var weapon = generator.generateWeapon({ "rarity": "common" })
		_check(weapon["sprite"] != "" and ResourceLoader.exists(weapon["sprite"]), "weapon sprite missing: %s" % weapon["name"])
	for i in 10:
		var equipment = generator.generateEquipment({ "rarity": "common" })
		if generator.equipmentData.spritePools[equipment["slot"]].is_empty():
			_check(equipment["sprite"] == "", "equipment sprite should be empty for slot %s" % equipment["slot"])
		else:
			_check(equipment["sprite"] != "" and ResourceLoader.exists(equipment["sprite"]), "equipment sprite missing: %s" % equipment["name"])
	for legendaryKey in generator.getLegendaryKeys():
		var legendary = generator.generateLegendary(legendaryKey)
		_check(legendary["sprite"] == "" or ResourceLoader.exists(legendary["sprite"]), "legendary sprite invalid: %s" % legendaryKey)

	print("\n--- Zone equipment names have no possessives ---")
	for zoneKey in generator.getZoneKeys():
		for entry in generator.equipmentData.zones[zoneKey]["items"]:
			_check(not entry["name"].contains("'"), "possessive in zone item name: %s" % entry["name"])

	print("\n--- ItemStats display mapping ---")
	var itemStats = load("res://Nodes/Item Stats/ItemStats.tscn").instantiate()
	var weaponItem = generator.generateWeapon({ "rarity": "rare", "family": "revolver" })
	itemStats.displayItem(weaponItem)
	print(itemStats.nameLabel.get_parsed_text(), " | ", itemStats.familyLabel.get_parsed_text())
	_check(itemStats.nameLabel.get_parsed_text() == weaponItem["name"], "name label mismatch: '%s'" % itemStats.nameLabel.get_parsed_text())
	_check(itemStats.icon.texture != null and itemStats.icon.texture.resource_path == weaponItem["sprite"], "icon texture mismatch")
	_check(itemStats.familyLabel.get_parsed_text().contains(weaponItem["familyNoun"]), "family label mismatch")
	# Rare weapon: Damage line + prefix + suffix = 3 modifier lines
	_check(itemStats.modifierLabels[0].visible and itemStats.modifierLabels[2].visible and not itemStats.modifierLabels[3].visible, "modifier visibility wrong for rare weapon")
	_check(not itemStats.uniqueModifierLabel.visible, "unique modifier should be hidden for a rolled item")

	# Color coding: rarity part, affix category parts, white base name, keywords
	var nameText = itemStats.nameLabel.rawText
	_check(nameText.contains("[color=%s]" % itemStats.nameLabel.colors["rare"]), "rarity color missing in name")
	_check(nameText.contains("[color=%s]" % itemStats.nameLabel.colors["white"]), "base name color missing in name")
	if not weaponItem["prefix"].is_empty():
		var category = generator.affixData.stats[weaponItem["prefix"]["stat"]]["category"]
		_check(nameText.contains("[color=%s]" % itemStats.nameLabel.colors[category]), "prefix category color missing in name")
	if not weaponItem["suffix"].is_empty():
		var category = generator.affixData.stats[weaponItem["suffix"]["stat"]]["category"]
		_check(nameText.contains("[color=%s]" % itemStats.nameLabel.colors[category]), "suffix category color missing in name")
	_check(itemStats.modifierLabels[0].rawText.contains("[color=%s]" % itemStats.nameLabel.colors["keyword"]), "keyword highlight missing in modifier line")

	var legendaryItem = generator.generateLegendary("the_undertakers_coat")
	itemStats.displayItem(legendaryItem)
	_check(itemStats.nameLabel.rawText.contains("[color=%s]" % itemStats.nameLabel.colors["legendary"]), "legendary name color missing")
	_check(itemStats.uniqueModifierLabel.visible and itemStats.uniqueModifierLabel.get_parsed_text().begins_with("Unique: "), "unique prefix missing")
	_check(itemStats.uniqueModifierLabel.get_parsed_text().contains(legendaryItem["lore"]), "legendary lore not shown")
	_check(itemStats.uniqueModifierLabel.rawText.contains("[color=%s]" % itemStats.uniqueModifierLabel.colors["unique"]), "unique color missing")
	_check(itemStats.icon.texture != null and itemStats.icon.texture.resource_path == legendaryItem["sprite"], "legendary icon mismatch")

	var spritelessItem = { "itemType": "equipment", "slot": "bandana", "name": "Trail-Worn Bandana", "rarity": "common", "sprite": "", "stats": {} }
	itemStats.displayItem(spritelessItem)
	_check(itemStats.icon.texture != null and itemStats.icon.texture.resource_path == "res://Assets/Icons/PlaceholderIcon.png", "placeholder icon not used")

	_testPatternPresentation(generator, itemStats)
	itemStats.free()
	_testInjectedRng(generator)

	_testAffixEligibility(generator)
	_testCylinderPatternAffixes(generator)

	generator.free()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	get_tree().quit(failures)


## Injected RNG: identical seeds roll identical items, different seeds generally
## diverge, and the global RNG stream is left untouched. Null rng keeps the
## existing global-RNG behavior.


## Only registry-eligible affixes may roll. The pools are audited
## directly and a seeded roll sweep proves no excluded stat re-enters generation.
func _testAffixEligibility(generator) -> void:
	print("\n--- Affix generation eligibility (commit 12) ---")
	var registry = load("res://Globals/CombatStatRegistry.gd")
	var excluded = {}
	for statKey in generator.affixData.EXCLUDED_AFFIXES:
		excluded[statKey] = true
		_check(registry.isGenerationEligible(statKey) == false, "excluded stat '%s' is not generation-eligible" % statKey)
	for category in generator.affixData.prefixes:
		for affixName in generator.affixData.prefixes[category]:
			var statKey = str(generator.affixData.prefixes[category][affixName])
			_check(!excluded.has(statKey), "pool affix '%s' no longer rolls excluded stat '%s'" % [affixName, statKey])
			_check(registry.isGenerationEligible(statKey), "pool affix '%s' rolls a registry-eligible stat" % affixName)
	for affixName in generator.affixData.suffixes:
		var statKey = str(generator.affixData.suffixes[affixName])
		_check(!excluded.has(statKey), "pool affix '%s' no longer rolls excluded stat '%s'" % [affixName, statKey])
		_check(registry.isGenerationEligible(statKey), "pool affix '%s' rolls a registry-eligible stat" % affixName)
	var rng = RandomNumberGenerator.new()
	rng.seed = 20261117
	var rolledStats = {}
	for i in 200:
		var itemType = "weapon" if i % 2 == 0 else "equipment"
		var item = generator.generateItem({ "itemType": itemType, "rarity": "rare", "rng": rng })
		for affixKey in ["prefix", "suffix"]:
			var affix = item.get(affixKey, {})
			if affix is Dictionary and !(affix as Dictionary).is_empty():
				var rolledKey = str((affix as Dictionary).get("stat", ""))
				rolledStats[rolledKey] = true
				_check(registry.isGenerationEligible(rolledKey), "rolled affix stat '%s' is generation-eligible" % rolledKey)
	_check(rolledStats.size() >= 8, "the sweep exercises a real affix spread, got %d stats" % rolledStats.size())
## Cylinder pattern affixes: authored pools are canonical, rolls stay inside the
## chosen rarity's pool, repeated seeds are deterministic, and returned patterns
## are copies that never mutate authored data.
func _testCylinderPatternAffixes(generator) -> void:
	print("\n--- Cylinder pattern affix schema and generation ---")
	var pools = generator.affixData.stats.get("cylinderIncrease", {}).get("value", {})
	_check(pools is Dictionary and !(pools as Dictionary).is_empty(), "cylinderIncrease authors per-rarity pattern choices")
	for rarityKey in ["common", "uncommon", "rare", "epic"]:
		var choices = pools.get(rarityKey, null)
		_check(choices is Array and !(choices as Array).is_empty(), "cylinderIncrease rarity '%s' has pattern choices" % rarityKey)
		if !(choices is Array):
			continue
		for choice in choices:
			var pattern = choice.get("pattern", null) if choice is Dictionary else null
			_check(CylinderPatternsScript.isValidPattern(pattern), "cylinderIncrease %s candidate '%s' is a canonical pattern" % [rarityKey, str(pattern)])
			_check(choice is Dictionary and int(choice.get("price", 0)) > 0, "cylinderIncrease %s candidate '%s' has a positive authored price" % [rarityKey, str(pattern)])
			if CylinderPatternsScript.isValidPattern(pattern):
				_check(generator.affixData.patternPrice("cylinderIncrease", pattern) == int(choice.get("price", -1)), "authored price lookup resolves %s" % str(pattern))
	_check(generator.affixData.patternPrice("cylinderIncrease", [3, 3]) == -1, "an unauthored pattern has no authored price")

	for rarityKey in ["common", "uncommon", "rare", "epic"]:
		var rngA = RandomNumberGenerator.new()
		rngA.seed = 8080
		var rngB = RandomNumberGenerator.new()
		rngB.seed = 8080
		var firstPattern = generator._rollAffixValue("cylinderIncrease", rarityKey, rngA)
		var secondPattern = generator._rollAffixValue("cylinderIncrease", rarityKey, rngB)
		_check(firstPattern == secondPattern, "identical rng seeds roll the same %s pattern, got %s vs %s" % [rarityKey, str(firstPattern), str(secondPattern)])
		_check(CylinderPatternsScript.isValidPattern(firstPattern), "rolled %s pattern is canonical, got %s" % [rarityKey, str(firstPattern)])
		var inPool := false
		var choices = pools.get(rarityKey, [])
		for choice in choices:
			if choice is Dictionary and choice.get("pattern", null) == firstPattern:
				inPool = true
				break
		_check(inPool, "rolled %s pattern belongs to that rarity's authored pool, got %s" % [rarityKey, str(firstPattern)])
		if firstPattern is Array and !(firstPattern as Array).is_empty():
			var original = (firstPattern as Array)[0]
			(firstPattern as Array)[0] = 99
			_check(((choices[0] as Dictionary).get("pattern", []) as Array)[0] != 99, "rolled pattern is a copy and never mutates the authored pool")
			(firstPattern as Array)[0] = original
			_check(absi(int(firstPattern[0])) <= 3, "restored pattern stays in range")

	var patternSweep = RandomNumberGenerator.new()
	patternSweep.seed = 20261230
	var foundPatternAffix := 0
	for i in 250:
		var itemType = "weapon" if i % 2 == 0 else "equipment"
		var rarity = ["common", "uncommon", "rare", "epic"][i % 4]
		var item = generator.generateItem({ "itemType": itemType, "rarity": rarity, "rng": patternSweep })
		for affixKey in ["prefix", "suffix"]:
			var affix = item.get(affixKey, {})
			if affix is Dictionary and str((affix as Dictionary).get("stat", "")) == "cylinderIncrease":
				foundPatternAffix += 1
				var value = (affix as Dictionary).get("value", null)
				_check(CylinderPatternsScript.isValidPattern(value), "generated cylinderIncrease affix uses a pattern, got %s" % str(value))
		if item.get("stats", {}).has("cylinderIncrease"):
			var stored = item.stats.cylinderIncrease
			_check(CylinderPatternsScript.storedValueIsValid(stored) and typeof(stored) != TYPE_INT, "generated weapon/equipment stats store a pattern, never a legacy scalar, got %s" % str(stored))
	_check(foundPatternAffix > 0, "the seeded sweep rolls cylinderIncrease affixes, got %d" % foundPatternAffix)


func _testPatternPresentation(generator, itemStats) -> void:
	print("\n--- Cylinder pattern item presentation ---")
	var patternItem = {
		"itemType": "weapon",
		"slot": "weapon",
		"family": "revolver",
		"familyNoun": "Revolver",
		"baseDamage": 3,
		"name": "Well-Kept Deadeye's Test Revolver",
		"baseName": "Test Revolver",
		"rarity": "rare",
		"rarityName": "Well-Kept",
		"sprite": "",
		"prefix": { "name": "Deadeye's", "stat": "cylinderIncrease", "value": [1, 0, 1] },
		"suffix": {},
		"stats": { "cylinderIncrease": [1, 0, 1] },
	}
	itemStats.displayItem(patternItem)
	var readable := false
	var flatArtifact := false
	for label in itemStats.modifierLabels:
		if !label.visible:
			continue
		var text: String = label.get_parsed_text()
		if text.contains("[1, 0, 1]") and text.contains("Cylinder pattern"):
			readable = true
		if text.contains("+") and text.contains("Cylinder") and text.contains("1"):
			flatArtifact = true
	_check(readable, "ItemStats shows the Cylinder pattern readably, got %s" % [itemStats.modifierLabels[0].get_parsed_text()])
	_check(!flatArtifact, "ItemStats never shows the old flat '+N Cylinder increase' artifact")

	var legacyItem = patternItem.duplicate(true)
	legacyItem["name"] = "Trail-Worn Legacy Test Revolver"
	legacyItem["rarity"] = "common"
	legacyItem["rarityName"] = "Trail-Worn"
	legacyItem["prefix"] = { "name": "Deadeye's", "stat": "cylinderIncrease", "value": 2 }
	legacyItem["stats"] = { "cylinderIncrease": 2 }
	itemStats.displayItem(legacyItem)
	var legacyReadable := false
	for label in itemStats.modifierLabels:
		if label.visible and label.get_parsed_text().contains("Legacy value - inactive"):
			legacyReadable = true
	_check(legacyReadable, "ItemStats renders legacy scalar cylinderIncrease as inactive")


func _testInjectedRng(generator) -> void:
	print("\n--- Injected RNG determinism ---")
	var firstRng = RandomNumberGenerator.new()
	firstRng.seed = 424242
	var secondRng = RandomNumberGenerator.new()
	secondRng.seed = 424242
	var first = generator.generateItem({ "rng": firstRng })
	var second = generator.generateItem({ "rng": secondRng })
	_check(first == second, "identical injected seeds produce identical items")

	var differentRng = RandomNumberGenerator.new()
	differentRng.seed = 424243
	var different = generator.generateItem({ "rng": differentRng })
	_check(first != different, "different injected seeds generally diverge")

	seed(9090)
	var expectedGlobal = randi()
	seed(9090)
	var isolatedRng = RandomNumberGenerator.new()
	isolatedRng.seed = 7
	generator.generateWeapon({ "rng": isolatedRng })
	generator.generateEquipment({ "rng": isolatedRng })
	_check(randi() == expectedGlobal, "injected generation does not advance the global RNG")

	var lootFirst = RandomNumberGenerator.new()
	lootFirst.seed = 555
	var lootSecond = RandomNumberGenerator.new()
	lootSecond.seed = 555
	var lootTable = {
		"name": "T", "rolls": 3, "money": { "min": 1, "max": 10, "chance": 0.5 },
		"entries": [
			{ "kind": "weapon", "rarity": ["rare"], "weight": 1 },
			{ "kind": "equipment", "rarity": ["uncommon"], "weight": 1 },
		],
	}
	_check(generator.generateLoot(lootTable, {}, lootFirst) == generator.generateLoot(lootTable, {}, lootSecond), "identical injected loot seeds produce identical loot")

	seed(12321)
	var firstGlobal = generator.generateWeapon()
	seed(12321)
	var secondGlobal = generator.generateWeapon()
	_check(firstGlobal == secondGlobal, "no-rng generation preserves deterministic global-RNG behavior")


func _checkItem(item: Dictionary, itemType: String, rarity: String) -> void:
	_check(item["itemType"] == itemType, "itemType wrong: %s" % item["name"])
	_check(item["rarity"] == rarity, "rarity wrong: %s" % item["name"])
	_check(item.has("name") and item["name"] != "", "missing name")
	_check(str(item.get("definitionId", "")) != "", "missing definitionId: %s" % item["name"])
	_check(item.get("quantity", 0) == 1, "gear quantity must be one: %s" % item["name"])
	_check(not (item.get("prefix", {}) as Dictionary).is_empty() and not (item.get("suffix", {}) as Dictionary).is_empty(), "gear fills both configured affix slots for %s" % rarity)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("CHECK FAILED: ", message)
