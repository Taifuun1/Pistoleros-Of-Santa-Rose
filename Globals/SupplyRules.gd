extends RefCounted

## Pure Supply projections and planning helpers. No Party, scene, RNG-state or
## signal mutation belongs here. Design source: Docs/Supply Feature.md and
## Docs/System Design/Iterative/Supply Feature Implementation Plan.md §4.2.

const SupplyBalanceScript = preload("res://Data/Supplies/SupplyBalance.gd")
const ItemCatalogScript = preload("res://Data/Items/ItemCatalog.gd")

## Actual Overworld travel contract: raw displacement units convert isometrically
## against the 24x12 tileset; teleports/return-jumps (>256 units) are rejected.
const TILES_PER_SUPPLY_TRIGGER := 20
const MAX_TRAVEL_DELTA_UNITS := 256.0
const TILE_WIDTH_UNITS := 24.0
const TILE_HEIGHT_UNITS := 12.0


static func tileDistance(delta: Vector2) -> float:
	if !is_finite(delta.x) or !is_finite(delta.y):
		return 0.0
	var rawLength := delta.length()
	if rawLength <= 0.0 or rawLength > MAX_TRAVEL_DELTA_UNITS:
		return 0.0
	var xTiles := delta.x / TILE_WIDTH_UNITS
	var yTiles := delta.y / TILE_HEIGHT_UNITS
	return sqrt(xTiles * xTiles + yTiles * yTiles)


static func projectTotals(
	inventory: Array,
	catalog: Dictionary,
	wagonDamageLevel: int = 0,
	activeDurations: Array = []
) -> Dictionary:
	var prog := 0
	var fettle := 0
	var kilter := 0
	var campsRemaining := 0
	for entryValue in inventory:
		if !(entryValue is Dictionary):
			continue
		var entry := entryValue as Dictionary
		var definition := _definition(catalog, str(entry.get("definitionId", "")))
		if definition.is_empty() or str(definition.get("itemType", "")) != "supply":
			continue
		var quantityValue = entry.get("quantity", null)
		if typeof(quantityValue) != TYPE_INT or int(quantityValue) <= 0:
			continue
		var quantity := int(quantityValue)
		var kind := str(definition.get("supplyKind", ""))
		if _eligibleForTrack(definition, "prog"):
			prog += quantity
		elif _eligibleForTrack(definition, "fettle"):
			fettle += quantity
		elif _eligibleForTrack(definition, "kilter"):
			kilter += quantity
		if kind == "camp":
			campsRemaining += quantity
	return {
		"ok": true,
		"prog": prog,
		"fettle": fettle,
		"kilter": kilter,
		"campsRemaining": campsRemaining,
		"wagonDamageLevel": clampi(wagonDamageLevel, 0, SupplyBalanceScript.WAGON_MAX_LEVEL),
		"activeDurations": activeDurations.duplicate(true),
	}


static func planAutomaticConsumption(
	track: String,
	triggerId: String,
	inventory: Array,
	catalog: Dictionary
) -> Dictionary:
	var result := {
		"ok": false,
		"reason": "",
		"triggered": false,
		"track": track,
		"consumed": [],
		"stacks": [],
		"penalty": "",
		"feedback": [],
	}
	if !SupplyBalanceScript.AUTOMATIC_TRACKS.has(track):
		result["reason"] = "invalid_track"
		return result
	if triggerId.strip_edges().is_empty():
		result["reason"] = "invalid_trigger"
		return result
	var chance := _rollChanceForTrack(track)
	var chanceRoll := _stableHash("%s|%s|chance" % [track, triggerId]) % 1000
	if chanceRoll >= int(round(chance * 1000.0)):
		result["ok"] = true
		return result
	result["triggered"] = true
	result["ok"] = true

	var eligibleIds := _eligibleDefinitionIds(track, catalog)
	var available := {}
	var totalAvailable := 0
	for definitionId in eligibleIds:
		var quantity := _inventoryQuantityForDefinition(inventory, str(definitionId))
		available[definitionId] = quantity
		totalAvailable += quantity
	if totalAvailable <= 0:
		result["penalty"] = _emptyPenaltyForTrack(track)
		return result

	for definitionIdValue in eligibleIds:
		var definitionId := str(definitionIdValue)
		var quantity := int(available.get(definitionId, 0))
		if quantity <= 0:
			continue
		var definition := _definition(catalog, definitionId)
		var autoUse = definition.get("autoUseUnits", [])
		if !_isAutoUseRange(autoUse):
			continue
		var required := _rollRange(
			triggerId,
			track,
			definitionId,
			int((autoUse as Array)[0]),
			int((autoUse as Array)[1])
		)
		var take := mini(required, quantity)
		if take <= 0:
			continue
		available[definitionId] = quantity - take
		var entry := {
			"definitionId": definitionId,
			"quantity": take,
			"unitPrice": int(definition.get("unitPrice", 0)),
		}
		(result["consumed"] as Array).append(entry)
		_appendStackPlan(result["stacks"], inventory, definitionId, take)
		(result["feedback"] as Array).append(entry.duplicate())
		if take == required:
			break
	result["penalty"] = ""
	return result


static func previewMeal(selection: Array, partyLevel: int, targetMemberKeys: Array = []) -> Dictionary:
	var level := maxi(1, partyLevel)
	var caps := SupplyBalanceScript.mealCapsForLevel(level)
	var totals := {}
	var capped := {}
	var effects := {}
	for statKey in SupplyBalanceScript.MEAL_STAT_KEYS:
		totals[statKey] = 0
	var result := {
		"ok": false,
		"reason": "",
		"partyLevel": level,
		"ingredientTotals": totals,
		"caps": caps,
		"cappedTotals": capped,
		"effects": effects,
		"duration": {
			"tiles": SupplyBalanceScript.MEAL_TILE_DURATION,
			"shootouts": SupplyBalanceScript.MEAL_SHOOTOUT_DURATION,
		},
		"targetScope": "party",
		"targetMemberKeys": targetMemberKeys.duplicate(),
	}
	var catalogInstance = ItemCatalogScript.new()
	var catalog: Dictionary = catalogInstance.definitions
	for entryValue in selection:
		if !(entryValue is Dictionary):
			result["reason"] = "invalid_selection"
			return result
		var entry := entryValue as Dictionary
		var definitionIdValue = entry.get("definitionId", null)
		if typeof(definitionIdValue) != TYPE_STRING or str(definitionIdValue) == "":
			result["reason"] = "invalid_selection"
			return result
		var quantityValue = entry.get("quantity", null)
		if typeof(quantityValue) != TYPE_INT or int(quantityValue) <= 0:
			result["reason"] = "invalid_quantity"
			return result
		for keyValue in entry:
			if !["definitionId", "quantity", "instanceId"].has(str(keyValue)):
				result["reason"] = "invalid_selection"
				return result
		var definition := _definition(catalog, str(definitionIdValue))
		if definition.is_empty():
			result["reason"] = "unknown_item"
			return result
		if str(definition.get("itemType", "")) != "supply" or str(definition.get("supplyKind", "")) != "chuck":
			result["reason"] = "not_ingredient"
			return result
		var activation = definition.get("activation", null)
		if !(activation is Dictionary) or str((activation as Dictionary).get("kind", "")) != "meal_ingredient":
			result["reason"] = "not_ingredient"
			return result
		var statKey := str((activation as Dictionary).get("stat", ""))
		if !SupplyBalanceScript.MEAL_STAT_KEYS.has(statKey):
			result["reason"] = "invalid_ingredient"
			return result
		var amountValue = (activation as Dictionary).get("amount", null)
		if typeof(amountValue) != TYPE_INT or int(amountValue) <= 0:
			result["reason"] = "invalid_ingredient"
			return result
		totals[statKey] = int(totals[statKey]) + int(amountValue) * int(quantityValue)
	for statKey in SupplyBalanceScript.MEAL_STAT_KEYS:
		var total := int(totals.get(statKey, 0))
		var cap := int(caps.get(statKey, 0))
		var cappedValue := mini(total, cap)
		capped[statKey] = cappedValue
		if SupplyBalanceScript.RESISTANCE_STATS.has(statKey):
			effects[statKey] = float(cappedValue) / 100.0
		else:
			effects[statKey] = int(cappedValue)
	result["ok"] = true
	return result


static func wagonEffects(level: int) -> Dictionary:
	var normalized := clampi(level, 0, SupplyBalanceScript.WAGON_MAX_LEVEL)
	var tier := SupplyBalanceScript.wagonTier(normalized)
	var baseModifier := int(tier.get("baseStatModifier", 0))
	var styleSandModifier := int(tier.get("styleSandModifier", 0))
	var speedPercent := int(tier.get("speedPercent", 0))
	var rawMultiplier := 1.0 + float(speedPercent) / 100.0
	return {
		"ok": true,
		"level": normalized,
		"state": str(tier.get("state", "")),
		"baseStatModifier": baseModifier,
		"speedPercent": speedPercent,
		"speedModifier": float(speedPercent) / 100.0,
		"rawSpeedMultiplier": rawMultiplier,
		"effectiveSpeedMultiplier": maxf(SupplyBalanceScript.WAGON_SPEED_FLOOR, rawMultiplier),
		"styleSandModifier": styleSandModifier,
		"statEffects": {
			"mxHp": baseModifier,
			"sixShootin": baseModifier,
			"highTailin": baseModifier,
			"taffyin": baseModifier,
			"style": styleSandModifier,
			"sand": styleSandModifier,
		},
	}


static func previewRepair(level: int, toolQuantity: int) -> Dictionary:
	var result := {
		"ok": false,
		"reason": "",
		"fromLevel": level,
		"toLevel": level,
		"repaired": false,
		"toolQuantity": maxi(0, toolQuantity),
		"toolsRemaining": maxi(0, toolQuantity),
	}
	if level < 0 or level > SupplyBalanceScript.WAGON_MAX_LEVEL:
		result["reason"] = "invalid_level"
		return result
	if level <= 0:
		result["reason"] = "not_damaged"
		return result
	if toolQuantity <= 0:
		result["reason"] = "no_tools"
		return result
	result["ok"] = true
	result["toLevel"] = maxi(0, level - SupplyBalanceScript.TOOL_REPAIR_AMOUNT)
	result["repaired"] = true
	result["toolsRemaining"] = toolQuantity - 1
	return result


static func advanceDuration(
	duration: Dictionary,
	actualTiles: float,
	completedShootouts: int
) -> Dictionary:
	var result := {
		"ok": false,
		"reason": "",
		"remainingTiles": 0.0,
		"remainingShootouts": 0,
		"expired": false,
	}
	var remainingTilesValue = duration.get("remainingTiles", null)
	var remainingShootoutsValue = duration.get("remainingShootouts", null)
	if (
		(typeof(remainingTilesValue) != TYPE_INT and typeof(remainingTilesValue) != TYPE_FLOAT)
		or typeof(remainingShootoutsValue) != TYPE_INT
	):
		result["reason"] = "invalid_duration"
		return result
	if !(actualTiles >= 0.0) or completedShootouts < 0:
		result["reason"] = "invalid_input"
		return result
	var remainingTiles := maxf(0.0, float(remainingTilesValue) - actualTiles)
	var remainingShootouts := maxi(0, int(remainingShootoutsValue) - completedShootouts)
	result["ok"] = true
	result["remainingTiles"] = remainingTiles
	result["remainingShootouts"] = remainingShootouts
	result["expired"] = remainingTiles <= 0.0 or remainingShootouts <= 0
	return result


static func _definition(catalog: Dictionary, definitionId: String) -> Dictionary:
	var definition = catalog.get(definitionId, null)
	return definition if definition is Dictionary else {}


static func _isAutoUseRange(value) -> bool:
	if !(value is Array):
		return false
	var range: Array = value
	if range.size() != 2:
		return false
	if typeof(range[0]) != TYPE_INT or typeof(range[1]) != TYPE_INT:
		return false
	return int(range[0]) >= 1 and int(range[1]) >= int(range[0])


static func _eligibleForTrack(definition: Dictionary, track: String) -> bool:
	if str(definition.get("itemType", "")) != "supply":
		return false
	if str(definition.get("supplyTrack", "")) != track:
		return false
	if !SupplyBalanceScript.tierAllowsAutomaticUse(str(definition.get("priceTier", ""))):
		return false
	if !_isAutoUseRange(definition.get("autoUseUnits", null)):
		return false
	var kind := str(definition.get("supplyKind", ""))
	match track:
		"prog":
			return SupplyBalanceScript.PROG_KINDS.has(kind)
		"fettle":
			return SupplyBalanceScript.FETTLE_KINDS.has(kind)
		"kilter":
			return SupplyBalanceScript.KILTER_KINDS.has(kind)
	return false


static func _eligibleDefinitionIds(track: String, catalog: Dictionary) -> Array:
	var ids := []
	for definitionIdValue in catalog:
		var definition := _definition(catalog, str(definitionIdValue))
		if _eligibleForTrack(definition, track):
			ids.append(str(definitionIdValue))
	ids.sort_custom(_compareEligibleIds.bind(catalog))
	return ids


static func _compareEligibleIds(a, b, catalog: Dictionary) -> bool:
	var defA := _definition(catalog, str(a))
	var defB := _definition(catalog, str(b))
	var priceA := int(defA.get("unitPrice", 0))
	var priceB := int(defB.get("unitPrice", 0))
	if priceA != priceB:
		return priceA < priceB
	return str(a) < str(b)


static func _inventoryQuantityForDefinition(inventory: Array, definitionId: String) -> int:
	var total := 0
	for entryValue in inventory:
		if !(entryValue is Dictionary):
			continue
		var entry := entryValue as Dictionary
		if str(entry.get("itemType", "")) != "supply":
			continue
		if str(entry.get("definitionId", "")) != definitionId:
			continue
		var quantityValue = entry.get("quantity", null)
		if typeof(quantityValue) == TYPE_INT and int(quantityValue) > 0:
			total += int(quantityValue)
	return total


static func _appendStackPlan(stacks, inventory: Array, definitionId: String, quantity: int) -> void:
	var remaining := quantity
	for entryValue in inventory:
		if remaining <= 0:
			return
		if !(entryValue is Dictionary):
			continue
		var entry := entryValue as Dictionary
		if str(entry.get("itemType", "")) != "supply" or str(entry.get("definitionId", "")) != definitionId:
			continue
		var entryQuantityValue = entry.get("quantity", null)
		if typeof(entryQuantityValue) != TYPE_INT or int(entryQuantityValue) <= 0:
			continue
		var take := mini(int(entryQuantityValue), remaining)
		(stacks as Array).append({
			"instanceId": str(entry.get("instanceId", "")),
			"definitionId": definitionId,
			"quantity": take,
		})
		remaining -= take


static func _rollChanceForTrack(track: String) -> float:
	match track:
		"prog":
			return SupplyBalanceScript.PROG_ROLL_CHANCE
		"fettle":
			return SupplyBalanceScript.FETTLE_ROLL_CHANCE
		"kilter":
			return SupplyBalanceScript.KILTER_ROLL_CHANCE
	return 0.0


static func _emptyPenaltyForTrack(track: String) -> String:
	match track:
		"prog":
			return SupplyBalanceScript.PENALTY_PROG_STARVATION
		"kilter":
			return SupplyBalanceScript.PENALTY_KILTER_DAMAGE
	return ""


static func _rollRange(
	triggerId: String,
	track: String,
	definitionId: String,
	minValue: int,
	maxValue: int
) -> int:
	var span := maxValue - minValue + 1
	if span <= 1:
		return minValue
	var roll := _stableHash("%s|%s|%s|amount" % [track, triggerId, definitionId]) % span
	return minValue + roll


static func deterministicHash(text: String) -> int:
	return _stableHash(text)


static func _stableHash(text: String) -> int:
	var hashValue := 2166136261
	for index in text.length():
		hashValue = hashValue ^ text.unicode_at(index)
		hashValue = (hashValue * 16777619) & 0xFFFFFFFF
	return hashValue
