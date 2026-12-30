extends RefCounted
class_name CharacterStatCalculator

## Pure equipment/stat projection (Docs/System Design/Journal/Inventory and
## Equipment.md). It never reads autoloads or mutates the member/equipment it is
## given. Only combat modifiers already supported by the fight pipeline are
## applied; other authored affixes remain item text.

const CombatStatRegistryScript = preload("res://Globals/CombatStatRegistry.gd")
const ModifierDataScript = preload("res://Data/Events/ModifierData.gd")
const WeaponDataScript = preload("res://Data/Items/WeaponData.gd")
const CylinderPatternsScript = preload("res://Globals/CylinderPatterns.gd")
const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")

const LEAD_FAMILIES = ["revolver", "rifle", "shotgun"]
const EXPLOSIVE_TYPES = ["gunpowder", "liquid", "shrapnel"]
const EQUIPMENT_SLOTS = [
	"weapon", "headwear", "bandana", "duster", "belt", "trousers", "justins",
]
const STAT_LABELS = {
	"mxHp": "MxHP",
	"sixShootin": "Six Shootin'",
	"highTailin": "High Tailin'",
	"taffyin": "Taffyin'",
	"lasso": "Lasso",
	"style": "Style",
	"sand": "Sand",
	"bleed": "Bleed",
	"poison": "Poison",
}
## Ordered rows for the Journal character sheet. `sentinel` marks the existing
## -1 "unknown stat" value that the UI projects as unavailable rather than -1.
const STAT_ROWS = [
	{ "group": "Vitality", "path": "mxHp", "label": "MxHP", "format": "integer" },
	{ "group": "Core", "path": "stats.sixShootin", "label": "Six Shootin'", "format": "integer", "sentinel": true },
	{ "group": "Core", "path": "stats.highTailin", "label": "High Tailin'", "format": "integer", "sentinel": true },
	{ "group": "Core", "path": "stats.taffyin", "label": "Taffyin'", "format": "integer", "sentinel": true },
	{ "group": "Lead", "path": "stats.damage.lead.revolver", "label": "Revolver", "format": "integer", "sentinel": true },
	{ "group": "Lead", "path": "stats.damage.lead.rifle", "label": "Rifle", "format": "integer", "sentinel": true },
	{ "group": "Lead", "path": "stats.damage.lead.shotgun", "label": "Shotgun", "format": "integer", "sentinel": true },
	{ "group": "Explosive", "path": "stats.damage.explosive.gunpowder", "label": "Gunpowder", "format": "integer", "sentinel": true },
	{ "group": "Explosive", "path": "stats.damage.explosive.liquid", "label": "Liquid", "format": "integer", "sentinel": true },
	{ "group": "Explosive", "path": "stats.damage.explosive.shrapnel", "label": "Shrapnel", "format": "integer", "sentinel": true },
	{ "group": "Offense", "path": "stats.damage.lasso", "label": "Lasso", "format": "integer", "sentinel": true },
	{ "group": "Defense", "path": "stats.defense.style", "label": "Style", "format": "integer" },
	{ "group": "Defense", "path": "stats.defense.sand", "label": "Sand", "format": "integer" },
	{ "group": "Resistances", "path": "stats.resistances.bleed", "label": "Bleed", "format": "percent" },
	{ "group": "Resistances", "path": "stats.resistances.poison", "label": "Poison", "format": "percent" },
	{ "group": "Weapon", "path": "weapon.weapon", "label": "Family", "format": "text" },
	{ "group": "Weapon", "path": "weapon.baseDamage", "label": "Damage", "format": "integer" },
	{ "group": "Loadout", "path": "beltSpace", "label": "Belt space", "format": "integer" },
]

const CORE_MINIMUM := 1


static func core_value(stats: Dictionary, key: String, coreOverrides: Dictionary = {}) -> int:
	var value = int(coreOverrides.get(key, stats.get(key, -1)))
	return maxi(CORE_MINIMUM, value)


static func lead_value(modifiedSixShootin: int) -> int:
	return maxi(0, floori(float(modifiedSixShootin) / 2.0))


static func style_value(actorStyle: int, modifiedTaffyin: int) -> int:
	return actorStyle + floori(float(modifiedTaffyin) / 2.0)


static func class_sand(classData: Dictionary) -> int:
	var defense = classData.get("defense", {})
	return int(defense.get("sand", 0)) if defense is Dictionary else 0


static func class_explosive(classData: Dictionary) -> int:
	return int(classData.get("explosiveBase", 0))


static func sand_value(actorSand: int, classData: Dictionary) -> int:
	return actorSand + class_sand(classData)


static func explosive_value(actorExplosive: int, classData: Dictionary) -> int:
	return maxi(0, maxi(0, actorExplosive) + class_explosive(classData))


static func modifier_stat_path(statPath: String) -> String:
	var key = statPath.trim_prefix("stats.")
	if key == "defense.style":
		return "style"
	if key == "defense.sand":
		return "sand"
	return key


static func derived_stat_base(statPath: String, stats: Dictionary, classData: Dictionary, coreOverrides: Dictionary = {}) -> int:
	var key = modifier_stat_path(statPath)
	if key == "sixShootin" or key == "highTailin" or key == "taffyin":
		return core_value(stats, key, coreOverrides)
	if key.begins_with("damage.lead."):
		return lead_value(core_value(stats, "sixShootin", coreOverrides))
	if key == "style":
		var defense = stats.get("defense", {})
		var actorStyle = int(defense.get("style", 0)) if defense is Dictionary else 0
		return style_value(actorStyle, core_value(stats, "taffyin", coreOverrides))
	if key == "sand":
		var defense = stats.get("defense", {})
		var actorSand = int(defense.get("sand", 0)) if defense is Dictionary else 0
		return sand_value(actorSand, classData)
	if key.begins_with("damage.explosive."):
		var explosive = stats.get("damage", {}).get("explosive", {})
		var amount = int(explosive.get(key.get_slice(".", 2), -1)) if explosive is Dictionary else -1
		return explosive_value(amount, classData)
	var value = _valueAt({"stats": stats}, "stats.%s" % key)
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return int(value)
	var fallback = _valueAt({"stats": stats}, key)
	return int(fallback) if typeof(fallback) == TYPE_INT or typeof(fallback) == TYPE_FLOAT else 0


static func event_total(eventModifiers, statPath: String) -> int:
	if !(eventModifiers is Array):
		return 0
	var key = modifier_stat_path(statPath)
	var total := 0
	for entryValue in eventModifiers:
		if entryValue is Dictionary and modifier_stat_path(str(entryValue.get("stat", ""))) == key:
			total += int(entryValue.get("amount", 0))
	return total


static func event_total_float(eventModifiers, statPath: String) -> float:
	if !(eventModifiers is Array):
		return 0.0
	var key = modifier_stat_path(statPath)
	var total := 0.0
	for entryValue in eventModifiers:
		if entryValue is Dictionary and modifier_stat_path(str(entryValue.get("stat", ""))) == key:
			total += float(entryValue.get("amount", 0.0))
	return total


static func derived_persistent_value(statPath: String, stats: Dictionary, classData: Dictionary, eventModifiers = []) -> int:
	var key = modifier_stat_path(statPath)
	if key == "sixShootin" or key == "highTailin" or key == "taffyin":
		var raw = int(stats.get(key, -1)) + event_total(eventModifiers, key)
		return maxi(CORE_MINIMUM, raw)
	if key.begins_with("damage.lead."):
		var six = maxi(CORE_MINIMUM, int(stats.get("sixShootin", -1)) + event_total(eventModifiers, "sixShootin"))
		return maxi(0, lead_value(six) + event_total(eventModifiers, key))
	if key == "style":
		var defense = stats.get("defense", {})
		var actorStyle = int(defense.get("style", 0)) if defense is Dictionary else 0
		var taffyin = maxi(CORE_MINIMUM, int(stats.get("taffyin", -1)) + event_total(eventModifiers, "taffyin"))
		return style_value(actorStyle, taffyin) + event_total(eventModifiers, key)
	if key == "sand":
		var defense = stats.get("defense", {})
		var actorSand = int(defense.get("sand", 0)) if defense is Dictionary else 0
		return sand_value(actorSand, classData) + event_total(eventModifiers, key)
	if key.begins_with("damage.explosive."):
		var explosive = stats.get("damage", {}).get("explosive", {})
		var amount = int(explosive.get(key.get_slice(".", 2), -1)) if explosive is Dictionary else -1
		return maxi(0, explosive_value(amount, classData) + event_total(eventModifiers, key))
	return derived_stat_base(key, stats, classData) + event_total(eventModifiers, key)


func calculate(member: Dictionary, classData: Dictionary, replacementSlot := "", replacementItem = null, context := {}) -> Dictionary:
	var result = member.duplicate(true)
	var stats = _normalizedStats(result.get("stats", {}))
	result["stats"] = stats
	var equipment = _equipmentWithReplacement(result.get("equipment", {}), replacementSlot, replacementItem)
	result["equipment"] = equipment.duplicate(true)

	var mxHpBonus = 0
	for slot in equipment:
		var item = equipment[slot]
		if !(item is Dictionary):
			continue
		var itemStats = item.get("stats", {})
		if !(itemStats is Dictionary):
			continue
		# Flat core stats share the supported-equipment registry so the calculator
		# and combat read the same affix names.
		for affix in CombatStatRegistryScript.FLAT_EQUIPMENT_AFFIXES:
			if affix == "mxHp":
				mxHpBonus += int(itemStats.get(affix, 0))
			else:
				stats[affix] += int(itemStats.get(affix, 0))
		stats.defense.style += int(itemStats.get("style", 0))
		stats.defense.sand += int(itemStats.get("sand", 0))
		for pattern in CylinderPatternsScript.fromItemStats(itemStats):
			stats["cylinderPatterns"].append((pattern as Array).duplicate())
		_applySupportedAffixes(stats, itemStats)

	# Attrition is injected: Off Trail ignores accumulated journey injury for
	# the effective MxHP projection. The calculator never reads Locations.
	var injuryDamage = int(result.get("injuryDamage", 0)) if bool(context.get("applyAttrition", true)) else 0
	var baseMaxHp = maxi(1, int(result.get("baseMaxHp", result.get("mxHp", result.get("hp", 1)))) + mxHpBonus)
	var injuryRate = maxi(1, int(result.get("injuryRate", 4)))
	var injuryPenalty = int(floor(float(injuryDamage) / injuryRate))
	var mxHp = maxi(1, baseMaxHp - injuryPenalty)
	result["baseMaxHp"] = baseMaxHp
	result["injuryPenalty"] = injuryPenalty
	result["mxHp"] = mxHp
	result["hp"] = mxHp

	var weaponItem = equipment.get("weapon", null)
	if weaponItem is Dictionary:
		var family = str(weaponItem.get("family", ""))
		var weaponStats = weaponItem.get("stats", {})
		var familyDamage = int(weaponStats.get(family + "Damage", 0)) if weaponStats is Dictionary else 0
		result["weapon"] = {
			"type": _weaponType(family),
			"weapon": family,
			"baseDamage": int(weaponItem.get("baseDamage", 0)) + familyDamage,
			"definitionId": str(weaponItem.get("definitionId", "")),
		}
	elif !result.has("weapon"):
		result["weapon"] = { "type": null, "weapon": null, "baseDamage": 0, "definitionId": "" }

	var classBeltSpace = int(classData.get("beltSpace", -1))
	if classBeltSpace < 0:
		result["beltSpace"] = -1
	else:
		var belt = equipment.get("belt", null)
		var beltBonus = int(belt.get("beltSpace", 0)) if belt is Dictionary else 0
		result["beltSpace"] = classBeltSpace + beltBonus
	return result


## Aggregates the supported equipment affixes into the projected stats
## using their canonical paths. Percent reductions keep raw percent integers;
## the potency reduction maps onto the documented bleed/poison resistance seam.
func _applySupportedAffixes(stats: Dictionary, itemStats: Dictionary) -> void:
	var explosivePairs = {
		"gunpowderDamage": "gunpowder",
		"liquidSkullDamage": "liquid",
		"shrapnelDamage": "shrapnel",
	}
	for affix in explosivePairs:
		var amount = int(itemStats.get(affix, 0))
		if amount == 0:
			continue
		var path = str(explosivePairs[affix])
		var current = int(stats.damage.explosive.get(path, 0))
		# A negative base is the unknown-stat sentinel; equipment adds its own
		# amount instead of adding onto -1.
		stats.damage.explosive[path] = amount if current < 0 else current + amount
	for affix in ["initiative", "damageVsMarked", "damagePiercing",
			"damageTakenReduction", "damageTakenReductionTaunting",
			"mxHpHealTauntingPerTurn", "lootGold", "lootItems"]:
		stats[affix] += int(itemStats.get(affix, 0))
	if int(itemStats.get("silenceImmunity", 0)) > 0:
		stats["silenceImmunity"] = 1
	var potency = int(itemStats.get("negativeEffectPotencyReduction", 0))
	if potency > 0:
		stats.resistances.bleed = float(stats.resistances.bleed) + float(potency) / 100.0
		stats.resistances.poison = float(stats.resistances.poison) + float(potency) / 100.0


## Pure Journal character-sheet projection. It uses the same calculate() result
## as fight setup, reports persisted Base values, and never mutates its inputs.
func projectCharacter(member: Dictionary, classData: Dictionary, context := {}) -> Dictionary:
	var effective = calculate(member, classData, "", null, context)
	var baseStats = _normalizedStats(member.get("stats", {}))
	var effectiveStats = effective.get("stats", {})
	var eventModifiers = context.get("eventStatModifiers", [])
	var baseWeapon = _baseWeapon(member)
	var modifiers = _projectModifiers(member, classData, effective, eventModifiers)
	var weaponContributions = _weaponContributions(member)
	var rows = []
	for specValue in STAT_ROWS:
		var spec = specValue as Dictionary
		var path = str(spec.get("path", ""))
		var baseValue = null
		var effectiveValue = null
		match path:
			"mxHp":
				baseValue = _storedBaseMaxHp(member)
				var persistentBaseMxHp = _intValue(effective.get("baseMaxHp", effective.get("mxHp", 0)))
				effectiveValue = maxi(1, persistentBaseMxHp + event_total(eventModifiers, "mxHp") - _intValue(effective.get("injuryPenalty", 0)))
			"weapon.weapon":
				baseValue = str(baseWeapon.get("weapon", ""))
				effectiveValue = str(_effectiveWeapon(effective).get("weapon", ""))
			"weapon.baseDamage":
				baseValue = _intValue(baseWeapon.get("baseDamage", 0))
				effectiveValue = _intValue(_effectiveWeapon(effective).get("baseDamage", 0))
			"beltSpace":
				baseValue = _baseBeltSpace(classData)
				var effectiveBelt = _intValue(effective.get("beltSpace", -1))
				effectiveValue = effectiveBelt if effectiveBelt >= 0 else null
			"stats.resistances.bleed", "stats.resistances.poison":
				baseValue = _projectStatValue(_valueAt({"stats": baseStats}, path), spec)
				var resistanceValue = float(_valueAt(effective, path)) + event_total_float(eventModifiers, path)
				effectiveValue = _projectStatValue(resistanceValue, spec)
			_:
				baseValue = derived_stat_base(path, baseStats, classData)
				if _is_derived_stat(path):
					effectiveValue = derived_persistent_value(path, effectiveStats, classData, eventModifiers)
				else:
					effectiveValue = derived_stat_base(path, effectiveStats, classData) + event_total(eventModifiers, path)
		var contributions = _statContributions(path, baseValue, effectiveValue, modifiers, weaponContributions)
		rows.append({
			"group": str(spec.get("group", "")),
			"path": path,
			"label": str(spec.get("label", "")),
			"base": baseValue,
			"effective": effectiveValue,
			"format": str(spec.get("format", "integer")),
			"contributions": contributions,
		})
	return {
		"hp": _intValue(effective.get("hp", 0)),
		"mxHp": _intValue(effective.get("mxHp", 0)),
		"statRows": rows,
		"modifiers": modifiers,
	}


func _is_derived_stat(path: String) -> bool:
	var key = modifier_stat_path(path)
	return key == "sixShootin" or key == "highTailin" or key == "taffyin" \
		or key.begins_with("damage.lead.") or key == "style" or key == "sand" \
		or key.begins_with("damage.explosive.")


func _statContributions(path: String, baseValue, effectiveValue, modifiers: Array, weaponContributions: Array) -> Array:
	var contributions := []
	for modifierValue in modifiers:
		var modifier = modifierValue as Dictionary
		if str(modifier.get("kind", "")) == "class":
			continue
		for effectValue in modifier.get("effects", []):
			var effect = effectValue as Dictionary
			if str(effect.get("path", "")) != path:
				continue
			contributions.append({
				"kind": str(modifier.get("kind", "")),
				"sourceId": str(modifier.get("sourceId", "")),
				"name": str(modifier.get("name", "")),
				"amount": effect.get("amount", null),
				"format": str(effect.get("format", "integer")),
				"detail": str(modifier.get("detail", "")),
			})
	for contributionValue in weaponContributions:
		var contribution = contributionValue as Dictionary
		if str(contribution.get("path", "")) != path:
			continue
		contributions.append({
			"kind": str(contribution.get("kind", "weapon")),
			"sourceId": str(contribution.get("sourceId", "")),
			"name": str(contribution.get("name", "")),
			"amount": contribution.get("amount", null),
			"format": str(contribution.get("format", "integer")),
			"detail": str(contribution.get("detail", "")),
		})
	if (baseValue is int or baseValue is float) and (effectiveValue is int or effectiveValue is float):
		var key = modifier_stat_path(path)
		var derivedSource := ""
		if key.begins_with("damage.lead."):
			derivedSource = "sixShootin"
		elif key == "style":
			derivedSource = "taffyin"
		if !derivedSource.is_empty():
			var directTotal := 0
			for contribution in contributions:
				directTotal += int(contribution.get("amount", 0))
			var derivedAmount = int(effectiveValue) - int(baseValue) - directTotal
			if derivedAmount != 0:
				contributions.insert(0, {
					"kind": "core-derived",
					"sourceId": derivedSource,
					"name": STAT_LABELS[derivedSource],
					"amount": derivedAmount,
					"format": "integer",
					"detail": "Converted to %s" % STAT_LABELS.get(key, str(path).get_slice(".", -1)),
				})
		var total := int(baseValue)
		for contribution in contributions:
			if str(contribution.get("format", "integer")) != "text":
				total += int(contribution.get("amount", 0))
		var remainder = int(effectiveValue) - total
		if remainder != 0:
			contributions.append({
				"kind": "core-derived",
				"sourceId": "minimum",
				"name": "Minimum",
				"amount": remainder,
				"format": "integer",
				"detail": "Clamped to the stat's minimum",
			})
	return contributions


func _weaponContributions(member: Dictionary) -> Array:
	var equipment = member.get("equipment", null)
	if !(equipment is Dictionary):
		return []
	var weapon = equipment.get("weapon", null)
	if !(weapon is Dictionary):
		return []
	var slot = "weapon"
	var item = weapon as Dictionary
	var sourceId = str(item.get("instanceId", item.get("definitionId", "")))
	var itemName = str(item.get("name", item.get("baseName", slot.capitalize())))
	if itemName.is_empty():
		itemName = slot.capitalize()
	var family = str(item.get("family", ""))
	return [
		{
			"path": "weapon.weapon",
			"kind": "weapon",
			"sourceId": sourceId,
			"name": itemName,
			"amount": family,
			"format": "text",
			"detail": "",
		},
		{
			"path": "weapon.baseDamage",
			"kind": "weapon",
			"sourceId": sourceId,
			"name": itemName,
			"amount": _intValue(item.get("baseDamage", 0)),
			"format": "integer",
			"detail": "",
		},
	]


func _projectStatValue(value, spec: Dictionary):
	if value == null:
		return null
	var format = str(spec.get("format", "integer"))
	if format == "percent":
		return float(value) if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT else null
	if format == "text":
		return str(value)
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return null
	var number = int(value)
	if bool(spec.get("sentinel", false)) and number == -1:
		return null
	return number


func _storedBaseMaxHp(member: Dictionary):
	for key in ["baseMaxHp", "mxHp", "hp"]:
		var value = member.get(key, null)
		if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
			return int(value)
	return null


## Canonical equipment has no unequipped Base weapon; legacy members without an
## equipment Dictionary keep their existing weapon for compatibility.
func _baseWeapon(member: Dictionary) -> Dictionary:
	if member.get("equipment", null) is Dictionary:
		return {}
	var weapon = member.get("weapon", null)
	return weapon if weapon is Dictionary else {}


func _effectiveWeapon(effective: Dictionary) -> Dictionary:
	var weapon = effective.get("weapon", {})
	return weapon if weapon is Dictionary else {}


func _baseBeltSpace(classData: Dictionary):
	var value = classData.get("beltSpace", null)
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return null
	var space = int(value)
	return space if space >= 0 else null


func _intValue(value, fallback := 0) -> int:
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return int(value)
	return fallback


## Fixed-row comparison in display order. Unchanged rows are omitted so this is
## the "changed stats" list; current summaries render the full projection.
func compare(current: Dictionary, projected: Dictionary, classData: Dictionary = {}) -> Array:
	var rows = []
	for spec in [
		{ "path": "mxHp", "label": "MxHP" },
		{ "path": "stats.sixShootin", "label": "Six Shootin'" },
		{ "path": "stats.highTailin", "label": "High Tailin'" },
		{ "path": "stats.taffyin", "label": "Taffyin'" },
		{ "path": "stats.defense.style", "label": "Style" },
		{ "path": "stats.defense.sand", "label": "Sand" },
		{ "path": "weapon.baseDamage", "label": "Damage" },
		{ "path": "beltSpace", "label": "Belt space" },
		{ "path": "stats.damage.explosive.gunpowder", "label": "Gunpowder" },
		{ "path": "stats.damage.explosive.liquid", "label": "Liquid" },
		{ "path": "stats.damage.explosive.shrapnel", "label": "Shrapnel" },
		{ "path": "stats.initiative", "label": "Initiative" },
		{ "path": "stats.damageVsMarked", "label": "vs. Marked" },
		{ "path": "stats.damagePiercing", "label": "Piercing" },
		{ "path": "stats.cylinderPatterns", "label": "Cylinder pattern" },
		{ "path": "stats.damageTakenReduction", "label": "Damage taken" },
		{ "path": "stats.damageTakenReductionTaunting", "label": "Reduction taunting" },
		{ "path": "stats.mxHpHealTauntingPerTurn", "label": "Heal taunting" },
		{ "path": "stats.resistances.bleed", "label": "Bleed resist" },
		{ "path": "stats.resistances.poison", "label": "Poison resist" },
		{ "path": "stats.silenceImmunity", "label": "Silence immunity" },
		{ "path": "stats.lootGold", "label": "Loot gold" },
		{ "path": "stats.lootItems", "label": "Loot items" },
	]:
		var before
		var after
		if str(spec.path) == "stats.cylinderPatterns":
			var beforePatterns = CylinderPatternsScript.normalizePatterns(_valueAt(current, "stats.cylinderPatterns"))
			var afterPatterns = CylinderPatternsScript.normalizePatterns(_valueAt(projected, "stats.cylinderPatterns"))
			if _patternsEqual(beforePatterns, afterPatterns):
				continue
			rows.append({
				"path": spec.path,
				"label": spec.label,
				"before": CylinderPatternsScript.formatPatterns(beforePatterns),
				"after": CylinderPatternsScript.formatPatterns(afterPatterns),
				"delta": 0,
				"format": "pattern",
			})
			continue
		if str(spec.path).begins_with("stats.") and _is_derived_stat(str(spec.path)):
			before = derived_persistent_value(str(spec.path), current.get("stats", {}), classData)
			after = derived_persistent_value(str(spec.path), projected.get("stats", {}), classData)
		else:
			before = _valueAt(current, spec.path)
			after = _valueAt(projected, spec.path)
		if before == after:
			continue
		rows.append({ "path": spec.path, "label": spec.label, "before": before, "after": after, "delta": after - before })
	var beforeFamily = str(_valueAt(current, "weapon.weapon"))
	var afterFamily = str(_valueAt(projected, "weapon.weapon"))
	if beforeFamily != afterFamily:
		rows.append({
			"path": "weapon.weapon",
			"label": "Weapon family",
			"before": beforeFamily,
			"after": afterFamily,
			"delta": 0,
		})
	return rows


func _projectModifiers(member: Dictionary, classData: Dictionary, effective: Dictionary, eventModifiers = []) -> Array:
	var modifiers = []
	var injury = _injuryModifier(member, effective)
	if !injury.is_empty():
		modifiers.append(injury)
	var classModifier = _classModifier(member, classData)
	if !classModifier.is_empty():
		modifiers.append(classModifier)
	for eventModifier in _projectEventModifiers(eventModifiers):
		modifiers.append(eventModifier)
	modifiers.append_array(_equipmentModifiers(member))
	return modifiers


func _projectEventModifiers(eventModifiers) -> Array:
	var modifiers := []
	if !(eventModifiers is Array):
		return modifiers
	var byInstance := {}
	var order := []
	for entryValue in eventModifiers:
		if !(entryValue is Dictionary):
			continue
		var entry: Dictionary = entryValue
		var instanceId = str(entry.get("instance_id", ""))
		if instanceId == "":
			continue
		if !byInstance.has(instanceId):
			var definitionId = str(entry.get("definition_id", ""))
			byInstance[instanceId] = {
				"kind": "event",
				"sourceId": instanceId,
				"name": _modifierDisplayName(definitionId),
				"slot": "",
				"effects": [],
				"shootoutsLeft": int(entry.get("remaining_shootouts", 0)),
				"tilesLeft": float(entry.get("remaining_tiles", 0.0)),
				"detail": "",
			}
			order.append(instanceId)
		elif float(entry.get("remaining_tiles", 0.0)) > 0.0:
			byInstance[instanceId]["tilesLeft"] = float(entry.get("remaining_tiles", 0.0))
		if int(byInstance[instanceId].get("shootoutsLeft", 0)) <= 0:
			byInstance[instanceId]["shootoutsLeft"] = int(entry.get("remaining_shootouts", 0))
		var statKey = str(entry.get("stat", ""))
		var path = "mxHp" if statKey == "mxHp" else "stats.%s" % modifier_stat_path(statKey)
		var displayAmount = float(entry.get("amount", 0.0)) if statKey.begins_with("resistances.") else int(entry.get("amount", 0))
		byInstance[instanceId].effects.append(_effect(
			path,
			_eventStatLabel(statKey),
			displayAmount,
			"percent" if statKey.begins_with("resistances.") else "integer"
		))
	for instanceId in order:
		modifiers.append(byInstance[instanceId])
	return modifiers


func _modifierDisplayName(definitionId: String) -> String:
	if definitionId == "supply_meal":
		return "Meal"
	if definitionId == "supply_wagon":
		return "Wagon"
	var catalog = ItemCatalogScript.new()
	var definition: Dictionary = catalog.getDefinition(definitionId)
	if !definition.is_empty() and str(definition.get("itemType", "")) == "supply":
		return str(definition.get("name", definitionId))
	return ModifierDataScript.displayName(definitionId)


func _eventStatLabel(statKey: String) -> String:
	var key = modifier_stat_path(statKey)
	if key.begins_with("damage.lead."):
		return "%s Lead" % key.get_slice(".", 2).capitalize()
	if key.begins_with("damage.explosive."):
		return "%s Explosive" % key.get_slice(".", 2).capitalize()
	return str(STAT_LABELS.get(key, key.capitalize()))


func _injuryModifier(member: Dictionary, effective: Dictionary) -> Dictionary:
	if _intValue(member.get("injuryDamage", 0)) <= 0:
		return {}
	var amount = -_intValue(effective.get("injuryPenalty", 0))
	var detail = "No MxHP lost yet" if amount == 0 else "Town entry resets journey injuries; camp items reduce them."
	return _makeModifier(
		"injury", "injury", "Journey injury", "",
		[_effect("mxHp", STAT_LABELS["mxHp"], amount)], 0, detail
	)


func _classModifier(member: Dictionary, classData: Dictionary) -> Dictionary:
	var className = str(classData.get("name", member.get("characterClass", "")))
	if className.is_empty():
		className = "Class"
	var effects := []
	var sand := class_sand(classData)
	if sand != 0:
		effects.append(_effect("stats.defense.sand", STAT_LABELS["sand"], sand))
	var explosive := class_explosive(classData)
	if explosive != 0:
		for damageType in EXPLOSIVE_TYPES:
			effects.append(_effect(
				"stats.damage.explosive.%s" % damageType,
				"%s Explosive" % damageType.capitalize(),
				explosive
			))
	if effects.is_empty():
		return {}
	return _makeModifier("class", className, className, "", effects, 0, "")


func _equipmentModifiers(member: Dictionary) -> Array:
	var modifiers = []
	var equipment = member.get("equipment", {})
	if !(equipment is Dictionary):
		return modifiers
	for slot in EQUIPMENT_SLOTS:
		var item = equipment.get(slot, null)
		if !(item is Dictionary):
			continue
		var effects = _itemEffects(slot, item as Dictionary)
		if effects.is_empty():
			continue
		var sourceId = str(item.get("instanceId", item.get("definitionId", "")))
		var itemName = str(item.get("name", item.get("baseName", slot.capitalize())))
		if itemName.is_empty():
			itemName = slot.capitalize()
		modifiers.append(_makeModifier("equipment", sourceId, itemName, slot, effects, 0, ""))
	return modifiers


## Supported equipment effects only, in the same order calculate() applies them.
func _itemEffects(slot: String, item: Dictionary) -> Array:
	var effects = []
	var stats = item.get("stats", {})
	if stats is Dictionary:
		_appendEffect(effects, "stats.sixShootin", STAT_LABELS["sixShootin"], _intValue(stats.get("sixShootin", 0)))
		_appendEffect(effects, "stats.highTailin", STAT_LABELS["highTailin"], _intValue(stats.get("highTailin", 0)))
		_appendEffect(effects, "stats.taffyin", STAT_LABELS["taffyin"], _intValue(stats.get("taffyin", 0)))
		_appendEffect(effects, "stats.defense.style", STAT_LABELS["style"], _intValue(stats.get("style", 0)))
		_appendEffect(effects, "stats.defense.sand", STAT_LABELS["sand"], _intValue(stats.get("sand", 0)))
		_appendEffect(effects, "mxHp", STAT_LABELS["mxHp"], _intValue(stats.get("mxHp", 0)))
		_appendEffect(effects, "stats.damage.explosive.gunpowder", "Gunpowder", _intValue(stats.get("gunpowderDamage", 0)))
		_appendEffect(effects, "stats.damage.explosive.liquid", "Liquid", _intValue(stats.get("liquidSkullDamage", 0)))
		_appendEffect(effects, "stats.damage.explosive.shrapnel", "Shrapnel", _intValue(stats.get("shrapnelDamage", 0)))
		_appendEffect(effects, "stats.initiative", "Initiative", _intValue(stats.get("initiative", 0)))
		_appendEffect(effects, "stats.damageVsMarked", "vs. Marked", _intValue(stats.get("damageVsMarked", 0)))
		_appendEffect(effects, "stats.damagePiercing", "Piercing", _intValue(stats.get("damagePiercing", 0)))
		var cylinderPatterns = CylinderPatternsScript.fromItemStats(stats)
		if !cylinderPatterns.is_empty():
			effects.append(_effect("stats.cylinderPatterns", "Cylinder pattern", CylinderPatternsScript.formatPatterns(cylinderPatterns), "text"))
		_appendEffect(effects, "stats.damageTakenReduction", "Damage taken", _intValue(stats.get("damageTakenReduction", 0)))
		_appendEffect(effects, "stats.damageTakenReductionTaunting", "Reduction taunting", _intValue(stats.get("damageTakenReductionTaunting", 0)))
		_appendEffect(effects, "stats.mxHpHealTauntingPerTurn", "Heal taunting", _intValue(stats.get("mxHpHealTauntingPerTurn", 0)))
		var negativeEffectReduction := float(_intValue(stats.get("negativeEffectPotencyReduction", 0))) / 100.0
		if negativeEffectReduction > 0.0:
			effects.append(_effect("stats.resistances.bleed", "Bleed resist", negativeEffectReduction, "percent"))
			effects.append(_effect("stats.resistances.poison", "Poison resist", negativeEffectReduction, "percent"))
		_appendEffect(effects, "stats.lootGold", "Loot gold", _intValue(stats.get("lootGold", 0)))
		_appendEffect(effects, "stats.lootItems", "Loot items", _intValue(stats.get("lootItems", 0)))
		if _intValue(stats.get("silenceImmunity", 0)) > 0:
			effects.append(_effect("stats.silenceImmunity", "Silence immunity", 1))
		if slot == "weapon":
			var family = str(item.get("family", ""))
			if !family.is_empty():
				_appendEffect(effects, "weapon.baseDamage", "Damage", _intValue(stats.get(family + "Damage", 0)))
	if slot == "belt":
		_appendEffect(effects, "beltSpace", "Belt space", _intValue(item.get("beltSpace", 0)))
	return effects


func _appendEffect(effects: Array, path: String, label: String, amount: int) -> void:
	if amount == 0:
		return
	effects.append(_effect(path, label, amount))


func _statPath(stat: String) -> String:
	return "mxHp" if stat == "mxHp" else "stats.%s" % stat


func _effect(path: String, label: String, amount, format := "integer") -> Dictionary:
	return { "path": path, "label": label, "amount": amount, "format": format }


func _makeModifier(kind: String, sourceId: String, name: String, slot: String, effects: Array, shootoutsLeft: int, detail: String) -> Dictionary:
	return {
		"kind": kind,
		"sourceId": sourceId,
		"name": name,
		"slot": slot,
		"effects": effects.duplicate(true),
		"shootoutsLeft": shootoutsLeft,
		"detail": detail,
	}


func _equipmentWithReplacement(equipmentValue, replacementSlot: String, replacementItem) -> Dictionary:
	var equipment = equipmentValue.duplicate(true) if equipmentValue is Dictionary else {}
	if replacementSlot != "":
		equipment[replacementSlot] = replacementItem.duplicate(true) if replacementItem is Dictionary else null
	return equipment


static func _weaponType(weaponFamily: String) -> String:
	return WeaponDataScript.weaponTypeForFamily(weaponFamily)


func _normalizedStats(statsValue) -> Dictionary:
	var stats = statsValue.duplicate(true) if statsValue is Dictionary else {}
	stats["sixShootin"] = int(stats.get("sixShootin", -1))
	stats["highTailin"] = int(stats.get("highTailin", -1))
	stats["taffyin"] = int(stats.get("taffyin", -1))
	var damage = stats.get("damage", {})
	if !(damage is Dictionary):
		damage = {}
	damage = damage.duplicate(true)
	var lead = damage.get("lead", {})
	if !(lead is Dictionary):
		lead = {}
	for family in LEAD_FAMILIES:
		lead[family] = int(lead.get(family, -1))
	damage["lead"] = lead
	var explosive = damage.get("explosive", {})
	if !(explosive is Dictionary):
		explosive = {}
	for damageType in EXPLOSIVE_TYPES:
		explosive[damageType] = int(explosive.get(damageType, -1))
	damage["explosive"] = explosive
	damage["lasso"] = int(damage.get("lasso", 0))
	stats["damage"] = damage
	var defense = stats.get("defense", {})
	if !(defense is Dictionary):
		defense = {}
	stats["defense"] = {
		"style": int(defense.get("style", 0)),
		"sand": int(defense.get("sand", 0)),
	}
	var resistances = stats.get("resistances", {})
	if !(resistances is Dictionary):
		resistances = {}
	stats["resistances"] = {
		"bleed": float(resistances.get("bleed", 0.0)),
		"poison": float(resistances.get("poison", 0.0)),
	}
	# Supported equipment-only affixes default to zero so the
	# aggregation and combat reads never touch a missing key.
	for affix in ["initiative", "damageVsMarked", "damagePiercing",
			"damageTakenReduction", "damageTakenReductionTaunting",
			"mxHpHealTauntingPerTurn", "lootGold", "lootItems"]:
		stats[affix] = int(stats.get(affix, 0))
	# The authored affix key belongs to item payloads; project pattern sources
	# through the canonical stats.cylinderPatterns lane and never a scalar.
	stats.erase("cylinderIncrease")
	stats["cylinderPatterns"] = CylinderPatternsScript.normalizePatterns(stats.get("cylinderPatterns", null))
	stats["silenceImmunity"] = 1 if int(stats.get("silenceImmunity", 0)) > 0 else 0
	return stats


static func _patternsEqual(left: Array, right: Array) -> bool:
	if left.size() != right.size():
		return false
	for index in left.size():
		if left[index] != right[index]:
			return false
	return true


static func _valueAt(data: Dictionary, path: String):
	var current = data
	for part in path.split("."):
		if !(current is Dictionary):
			return null
		current = current.get(part, null)
		if current == null:
			return null
	return current
