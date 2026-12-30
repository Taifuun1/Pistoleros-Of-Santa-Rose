extends SceneTree

## Headless validation for canonical equipment stats and the equip command
## (Docs/System Design/Journal/Inventory and Equipment.md).
## Run with: godot --headless --script res://Tests/TestEquipmentStats.gd

const CharacterStatCalculatorScript = preload("res://Globals/CharacterStatCalculator.gd")
const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")
const PartyScript = preload("res://Globals/Party.gd")

var failures = 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var calculator = CharacterStatCalculatorScript.new()
	testCalculator(calculator)
	testParty()
	if failures == 0:
		print("\nALL CHECKS PASSED")
	else:
		print("\n%d CHECK(S) FAILED" % failures)
	quit(failures)


func testCalculator(calculator) -> void:
	print("--- Calculator: supported modifiers ---")
	var member = _member()
	var classData = { "beltSpace": 1 }
	var current = calculator.calculate(member, classData)
	_check(current.mxHp == 15, "base 12 + 4 MxHP - 1 injury = 15, got %d" % current.mxHp)
	_check(current.hp == 15, "current HP equals effective MxHP outside Shootouts")
	_check(current.stats.sixShootin == 3, "Six Shootin' starts from base")
	_check(current.stats.highTailin == 7, "weapon High Tailin' adds to base")
	_check(current.stats.taffyin == 2, "Taffyin' starts from base")
	_check(current.stats.defense.style == 5 and current.stats.defense.sand == 3, "gear Style/Sand add to defense")
	_check(current.weapon.weapon == "rifle" and current.weapon.baseDamage == 9, "rifle base 4 + rifle damage 5 = 9")
	_check(current.beltSpace == 2, "class belt 1 + belt item 1 = 2")
	_check(current.stats.damageTakenReduction == 99, "supported reduction affix projects as a stat")
	_check(!current.stats.has("mxEn"), "excluded legacy affix is not applied as a stat")
	_check(member.stats.highTailin == 6 and member.equipment.weapon.stats.rifleDamage == 5, "source member is not mutated")

	print("\n--- Calculator: HP clamp, injected attrition and replacement preview ---")
	member.hp = 99
	var clamped = calculator.calculate(member, classData)
	_check(clamped.hp == 15, "HP clamps down to effective MxHP")
	member.hp = 5
	_check(calculator.calculate(member, classData).hp == 15, "outside Shootouts HP always equals effective MxHP")
	member.hp = 12
	var offTrail = calculator.calculate(member, classData, "", null, { "applyAttrition": false })
	_check(offTrail.mxHp == 16 and offTrail.hp == 16, "Off-Trail projection ignores accumulated journey injury")
	_check(calculator.calculate(member, classData).mxHp == 15, "On-Trail projection applies journey injury")
	_check(member.injuryDamage == 4, "attrition context does not mutate source members")

	var revolver = _weapon("revolver", 6, { "revolverDamage": 3, "rifleDamage": 50, "mxHp": 2 })
	var projected = calculator.calculate(member, classData, "weapon", revolver)
	_check(projected.weapon.weapon == "revolver" and projected.weapon.baseDamage == 9, "only matching family damage applies")
	_check(str(projected.weapon.get("definitionId", "")) == "test_weapon", "the projected weapon keeps its base definition id")
	_check(projected.mxHp == 17, "replacement weapon MxHP is previewed")
	var deltas = calculator.compare(current, projected)
	_check(!_hasDelta(deltas, "weapon.baseDamage", 0), "same base damage is omitted from changed rows")
	var familyRows = deltas.filter(func(row): return row.path == "weapon.weapon")
	_check(familyRows.size() == 1 and familyRows[0].before == "rifle" and familyRows[0].after == "revolver", "weapon family change has its own row")
	_check(deltas.filter(func(row): return row.path == "mxHp")[0].delta == 2, "MxHP delta is projected")

	print("\n--- Calculator: legacy member without equipment ---")
	var legacy = { "hp": 12, "baseMaxHp": 12, "injuryDamage": 4, "injuryRate": 4,
		"stats": { "sixShootin": 3, "highTailin": 6 }, "weapon": { "type": "lead", "weapon": "rifle", "baseDamage": 4 } }
	var legacyData = calculator.calculate(legacy, {})
	_check(legacyData.mxHp == 11 and legacyData.hp == 11, "legacy injury behavior is preserved")
	_check(legacyData.stats.defense.style == 0 and legacyData.stats.damage.lead.revolver == -1, "missing stat containers get safe defaults")
	_check(legacyData.weapon.weapon == "rifle" and legacyData.weapon.baseDamage == 4, "legacy weapon is preserved")
	_check(legacyData.beltSpace == -1, "unknown class leaves belt space uncapped")

	print("\n--- Calculator: commit-12 supported affixes ---")
	var affixGear = _duster("Affix Duster", 0, {
		"gunpowderDamage": 7, "liquidSkullDamage": 5, "shrapnelDamage": 3,
		"initiative": 4, "damageVsMarked": 3, "damagePiercing": 2, "cylinderIncrease": [1, 0, 1],
		"damageTakenReduction": 10, "damageTakenReductionTaunting": 15,
		"mxHpHealTauntingPerTurn": 2, "silenceImmunity": 1,
		"lootGold": 25, "lootItems": 30, "negativeEffectPotencyReduction": 20,
	})
	var affixMember = _member()
	affixMember.equipment.duster = affixGear
	var affixStats = calculator.calculate(affixMember, classData).stats
	_check(affixStats.damage.explosive.gunpowder == 8 and affixStats.damage.explosive.liquid == 6 and affixStats.damage.explosive.shrapnel == 4, "explosive damage affixes join the shared damage stats, got %s" % [affixStats.damage.explosive])
	_check(affixStats.initiative == 4 and affixStats.damageVsMarked == 3 and affixStats.damagePiercing == 2, "flat combat affixes project onto their canonical stats")
	_check(affixStats.cylinderPatterns == [[1, 0, 1]], "cylinderIncrease projects into stats.cylinderPatterns, got %s" % [affixStats.cylinderPatterns])
	_check(!affixStats.has("cylinderIncrease"), "no flat scalar cylinderIncrease stat is accumulated")
	affixStats.cylinderPatterns[0][0] = 99
	_check(affixGear.stats.cylinderIncrease == [1, 0, 1], "projected pattern arrays are copies and never mutate item data")
	affixStats = calculator.calculate(affixMember, classData).stats
	_check(affixStats.damageTakenReduction == 10 and affixStats.damageTakenReductionTaunting == 15 and affixStats.mxHpHealTauntingPerTurn == 2, "percent/heal affixes keep raw percent and flat values")
	_check(affixStats.silenceImmunity == 1, "the silenceImmunity flag projects as 1")
	_check(affixStats.lootGold == 25 and affixStats.lootItems == 30, "loot percents project for the fight loot merge")
	_check(is_equal_approx(float(affixStats.resistances.bleed), 0.2) and is_equal_approx(float(affixStats.resistances.poison), 0.2), "potency reduction maps onto the bleed/poison resistance seam")
	_check(!affixStats.has("mxEn") and !affixStats.has("lassoDamage"), "excluded legacy affixes stay item text")
	var affixCurrent = calculator.calculate(_member(), classData)
	var affixDeltas = calculator.compare(affixCurrent, calculator.calculate(affixMember, classData))
	for expectedPath in ["stats.damage.explosive.gunpowder", "stats.initiative", "stats.damageVsMarked", "stats.damagePiercing", "stats.cylinderPatterns", "stats.damageTakenReduction", "stats.resistances.bleed", "stats.silenceImmunity", "stats.lootGold", "stats.lootItems"]:
		_check(_hasRow(affixDeltas, expectedPath), "compare surfaces the changed row %s" % expectedPath)
	_check(!_hasRow(affixDeltas, "stats.cylinderIncrease"), "compare never surfaces a flat cylinderIncrease row")
	var patternRow = affixDeltas.filter(func(row): return row.path == "stats.cylinderPatterns")[0]
	_check(str(patternRow.get("format", "")) == "pattern" and str(patternRow.before) == "None" and str(patternRow.after) == "[1, 0, 1]", "pattern compare row is readable, got %s" % [patternRow])
	_check(!_hasRow(affixDeltas, "stats.highTailin"), "unchanged rows stay omitted")

	print("\n--- Calculator: legacy scalar cylinderIncrease stays inactive ---")
	var legacyPatternMember = _member()
	legacyPatternMember.equipment.duster = _duster("Legacy Duster", 0, { "cylinderIncrease": 2 })
	var legacyPatternStats = calculator.calculate(legacyPatternMember, classData).stats
	_check(legacyPatternStats.cylinderPatterns == [], "legacy scalar never infers a pattern, got %s" % [legacyPatternStats.cylinderPatterns])
	_check(!legacyPatternStats.has("cylinderIncrease"), "legacy scalar is not projected as a flat stat")

	print("\n--- Phase 4: Party weapon type comes from family config ---")
	var lassoMember = _member()
	lassoMember.equipment.weapon = _weapon("lasso", 3, {})
	var lassoProjection = calculator.calculate(lassoMember, classData)
	_check(lassoProjection.weapon.weapon == "lasso" and lassoProjection.weapon.type == "lasso", "lasso family projects lasso weapon type")
	_check(lassoProjection.weapon.baseDamage == 3, "fixed Cowboy Lasso damage projects as base damage")

	print("\n--- Phase 1: derived stats, class Sand/Explosive and preview parity ---")
	var derivedClass = { "name": "Gunslinger", "beltSpace": 1, "defense": { "sand": 2 }, "explosiveBase": 3 }
	var derivedMember = _member()
	var derivedSheet = calculator.projectCharacter(derivedMember, derivedClass)
	_check(_valueAt(derivedSheet, "stats.damage.lead.rifle", "base") == 1 and _valueAt(derivedSheet, "stats.damage.lead.rifle", "effective") == 1, "Six Shootin' 3 derives Lead 1 instead of authored Lead values")
	_check(_valueAt(derivedSheet, "stats.defense.style", "base") == 3 and _valueAt(derivedSheet, "stats.defense.style", "effective") == 6, "Style derives from Taffyin' before direct gear")
	_check(_valueAt(derivedSheet, "stats.defense.sand", "base") == 3 and _valueAt(derivedSheet, "stats.defense.sand", "effective") == 5, "class Sand is added once in Base and Effective")
	_check(_valueAt(derivedSheet, "stats.damage.explosive.shrapnel", "base") == 4 and _valueAt(derivedSheet, "stats.damage.explosive.shrapnel", "effective") == 4, "class Explosive is added once in Base and Effective")
	var styleMember = member.duplicate(true)
	var styleWeapon = styleMember.equipment.weapon.duplicate(true)
	styleWeapon.stats = { "rifleDamage": 5, "taffyin": 2 }
	var projectedWithTaff = calculator.calculate(styleMember, classData, "weapon", styleWeapon)
	var previewDeltas = calculator.compare(calculator.calculate(styleMember, classData), projectedWithTaff, { "sand": 0 })
	_check(_hasRow(previewDeltas, "stats.highTailin") and _valueDelta(previewDeltas, "stats.taffyin") == 2, "preview shows direct core changes")
	_check(_valueDelta(previewDeltas, "stats.defense.style") == 1, "preview compares derived Style after Taffyin' 2 becomes 4")


func testParty() -> void:
	var catalog = ItemCatalogScript.new()
	var classes = { "Gunslinger": { "beltSpace": 1 } }
	print("\n--- Party: canonical starter and snapshot ---")
	var starter = PartyScript.new()
	starter.configureInventory(catalog, classes)
	var starterWalker = starter.party["Walker Langley"]
	_check(!starterWalker.has("weapon"), "legacy weapon field is removed")
	_check(starterWalker.equipment.weapon.instanceId == "starter_walker_weapon", "starter weapon is a canonical gear instance")
	_check(starterWalker.equipment.headwear == null and starterWalker.equipment.justins == null, "all empty slots are explicit")
	var starterFight = starter.getFightData("Walker Langley")
	_check(starterFight.weapon.weapon == "revolver" and starterFight.weapon.baseDamage == 9, "starter fight weapon is projected from the authored actor weapon")
	_check(str(starterFight.weapon.get("definitionId", "")) == "cattleman", "starter fight weapon carries its authored weapon base id")
	_check(starterFight.beltSpace == 1, "starter Gunslinger belt space is computed")
	var snapshot = starter.getInventorySnapshot()
	_check(snapshot.members.size() == 1, "snapshot includes party members")
	_check(snapshot.members[0].equipment.weapon.instanceId == "starter_walker_weapon", "snapshot exposes deep equipment copies")
	_check(snapshot.members[0].fightData.weapon.baseDamage == 9, "snapshot includes current fight projection")
	starter.free()

	print("\n--- Party: preview and atomic equip into an empty slot ---")
	var party = PartyScript.new()
	party.configureInventory(catalog, classes)
	party.inventory = []
	party._nextInstanceNumber = 1
	party.setInventoryManagementAllowed(true)
	var inventorySignals = []
	var equipmentSignals = []
	party.inventoryChanged.connect(func(): inventorySignals.append(true))
	party.equipmentChanged.connect(func(_memberKey): equipmentSignals.append(true))

	var highDuster = party.addItem(_duster("Duster High", 10, { "cylinderIncrease": [1, 0, 1] }))
	var highId = highDuster.acceptedInstanceIds[0]
	var preview = party.getEquipmentPreview("Walker Langley", highId)
	_check(preview.success and preview.slot == "duster", "duster preview resolves its slot")
	_check(preview.projected.mxHp == 22 and preview.current.mxHp == 12, "preview projects +10 MxHP without committing")
	_check(preview.projected.equipment.duster.name == "Duster High", "preview includes the hypothetical item")
	_check(preview.projected.stats.cylinderPatterns == [[1, 0, 1]], "preview projects the equipment Cylinder pattern")
	_check(_hasDelta(preview.deltas, "mxHp", 10), "preview reports the MxHP delta")
	var result = party.equipItem("Walker Langley", highId)
	_check(result.success and result.slot == "duster" and result.returnedInstanceId == "", "empty-slot equip succeeds")
	_check(party.inventory.is_empty(), "equipping from an empty slot consumes the inventory entry")
	_check(party.party["Walker Langley"].equipment.duster.instanceId == highId, "candidate becomes canonical equipment")
	_check(inventorySignals.size() == 2 and equipmentSignals.size() == 1, "one inventory signal per mutation and one equipment signal")
	var fightData = party.getFightData("Walker Langley")
	_check(fightData.mxHp == preview.projected.mxHp, "committed stats match preview")
	_check(fightData.stats.cylinderPatterns == preview.projected.stats.cylinderPatterns, "committed Cylinder patterns match preview")
	fightData.stats.cylinderPatterns[0][0] = 99
	_check(party.party["Walker Langley"].equipment.duster.stats.cylinderIncrease == [1, 0, 1], "fight projection never mutates Party-owned pattern arrays")

	print("\n--- Party: replacement, HP clamp and returned gear ---")
	var walker = party.party["Walker Langley"]
	walker.hp = fightData.mxHp
	var lowDuster = party.addItem(_duster("Duster Low", 0))
	var lowId = lowDuster.acceptedInstanceIds[0]
	preview = party.getEquipmentPreview("Walker Langley", lowId)
	_check(preview.projected.mxHp == 12, "replacement preview drops MxHP to 12")
	result = party.equipItem("Walker Langley", lowId)
	_check(result.success and result.returnedInstanceId == highId, "replacement returns the old instance id")
	_check(walker.equipment.duster.instanceId == lowId, "replacement installs the candidate")
	_check(party.inventory[0].instanceId == highId, "old gear occupies the candidate's inventory index")
	_check(walker.hp == 12, "lower MxHP clamps persistent HP without healing")
	_check(party.getInventorySnapshot().members[0].equipment.duster.instanceId == lowId, "snapshot follows committed equipment")

	print("\n--- Party: full inventory replacement and validation ---")
	var fullParty = PartyScript.new()
	fullParty.configureInventory(catalog, classes)
	fullParty.setInventoryManagementAllowed(true)
	fullParty.party["Walker Langley"]["equipment"]["duster"] = _withInstance(_duster("Old Duster", 0), "old_duster")
	var fullCandidate = _withInstance(_duster("Full Candidate", 0), "candidate_duster")
	fullParty.inventory = [fullCandidate]
	for index in 23:
		fullParty.inventory.append({ "instanceId": "filler_%d" % index, "definitionId": "paregoric", "itemType": "consumable", "quantity": 1 })
	_check(fullParty.inventory.size() == 24, "replacement setup starts at full capacity")
	result = fullParty.equipItem("Walker Langley", "candidate_duster")
	_check(result.success and fullParty.inventory.size() == 24, "replacement works at full capacity without growth")
	_check(fullParty.inventory[0].instanceId == "old_duster", "old gear takes the candidate's exact index")
	_check(fullParty.party["Walker Langley"].equipment.duster.instanceId == "candidate_duster", "full-capacity candidate is equipped")
	result = fullParty.equipItem("Walker Langley", "missing")
	_check(!result.success and result.reason == "unknown_item", "unknown equipment id is rejected")
	result = fullParty.equipItem("Missing Member", "old_duster")
	_check(!result.success and result.reason == "unknown_member", "unknown member is rejected")
	fullParty.setInventoryManagementAllowed(false)
	result = fullParty.equipItem("Walker Langley", "old_duster")
	_check(!result.success and result.reason == "management_unavailable", "equip fails closed outside allowed scenes")

	print("\n--- Party: belt-space rejection ---")
	var beltParty = PartyScript.new()
	beltParty.configureInventory(catalog, classes)
	beltParty.inventory = []
	beltParty._nextInstanceNumber = 1
	beltParty.setInventoryManagementAllowed(true)
	var beltOne = beltParty.addItem(_belt(1))
	var beltOneId = beltOne.acceptedInstanceIds[0]
	_check(beltParty.equipItem("Walker Langley", beltOneId).success, "belt with room is equipped")
	beltParty.party["Walker Langley"].beltReservations = [
		{ "instanceId": "reserved_a", "combatId": "Paregoric", "quantity": 1 },
		{ "instanceId": "reserved_b", "combatId": "Paregoric", "quantity": 1 },
	]
	var beltZero = beltParty.addItem(_belt(0))
	var beltZeroId = beltZero.acceptedInstanceIds[0]
	preview = beltParty.getEquipmentPreview("Walker Langley", beltZeroId)
	_check(preview.success and !preview.beltValid and preview.reason == "belt_loadout_too_large", "preview flags an invalid belt loadout")
	result = beltParty.equipItem("Walker Langley", beltZeroId)
	_check(!result.success and result.reason == "belt_loadout_too_large", "commit rejects an invalid belt loadout")
	_check(beltParty.party["Walker Langley"].equipment.belt.instanceId == beltOneId, "rejected belt swap leaves equipment unchanged")
	_check(beltParty._inventoryRules.inventoryIndex(beltParty.inventory, beltZeroId) >= 0, "rejected candidate stays in inventory")

	fullParty.free()
	beltParty.free()
	party.free()


func _member() -> Dictionary:
	return {
		"actorName": "Test Member",
		"characterClass": "Gunslinger",
		"hp": 12,
		"baseMaxHp": 12,
		"injuryDamage": 4,
		"injuryRate": 4,
		"beltReservations": [
			{ "instanceId": "test_reserved", "combatId": "Paregoric", "quantity": 1 },
		],
		"stats": {
			"sixShootin": 3, "highTailin": 6, "taffyin": 2,
			"damage": {
				"lead": { "revolver": 1, "rifle": 1, "shotgun": 1 },
				"explosive": { "gunpowder": 1, "liquid": 1, "shrapnel": 1 },
			},
			"defense": { "style": 2, "sand": 1 },
			"resistances": { "bleed": 0.0, "poison": 0.0 },
		},
		"equipment": {
			"weapon": _weapon("rifle", 4, { "rifleDamage": 5, "revolverDamage": 99, "highTailin": 1 }),
			"headwear": null,
			"bandana": null,
			"duster": _duster("Test Duster", 4, { "style": 3, "sand": 2, "damageTakenReduction": 99 }),
			"belt": _belt(1),
			"trousers": null,
			"justins": null,
		},
	}


func _weapon(family: String, baseDamage: int, stats: Dictionary) -> Dictionary:
	return {
		"definitionId": "test_weapon",
		"quantity": 1,
		"itemType": "weapon",
		"name": "Test Weapon",
		"baseName": "Test Weapon",
		"family": family,
		"baseDamage": baseDamage,
		"stats": stats.duplicate(true),
	}


func _duster(itemName: String, mxHp: int, extraStats := {}) -> Dictionary:
	var stats = { "style": 1, "sand": 1, "mxHp": mxHp }
	for key in extraStats:
		stats[key] = extraStats[key]
	return {
		"definitionId": "test_duster",
		"quantity": 1,
		"itemType": "equipment",
		"slot": "duster",
		"name": itemName,
		"baseName": itemName,
		"stats": stats,
	}


func _belt(space: int) -> Dictionary:
	return {
		"definitionId": "test_belt",
		"quantity": 1,
		"itemType": "equipment",
		"slot": "belt",
		"name": "Test Belt",
		"baseName": "Test Belt",
		"beltSpace": space,
		"stats": {},
	}


func _withInstance(item: Dictionary, instanceId: String) -> Dictionary:
	var result = item.duplicate(true)
	result["instanceId"] = instanceId
	return result


func _valueAt(sheet: Dictionary, path: String, column: String):
	for row in sheet.get("statRows", []):
		if row.path == path:
			return row.get(column, null)
	return null


func _valueDelta(rows: Array, path: String) -> int:
	for row in rows:
		if row.path == path:
			return int(row.delta)
	return 0


func _hasRow(rows: Array, path: String) -> bool:
	for row in rows:
		if row.path == path:
			return true
	return false


func _hasDelta(rows: Array, path: String, delta: int) -> bool:
	for row in rows:
		if row.path == path and int(row.delta) == delta:
			return true
	return false


func _check(condition: bool, message: String) -> void:
	if !condition:
		failures += 1
		printerr("CHECK FAILED: ", message)


