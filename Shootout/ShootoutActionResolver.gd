class_name ShootoutActionResolver
extends RefCounted


const CylinderManagerScript = preload("res://Shootout/ShootoutCylinderManager.gd")

const DAMAGE_NUMBER_OFFSET = Vector2(-4, -48)

# Attack abilities advance the Cylinder (decided); everything else doesn't.
const ATTACK_ABILITY_CATEGORY = "attack_ability"

# Damage number label per hit quality.
const CHAMBER_COLORS = ["white", "orange", "red", "yellow"]

var shootout


func init(shootoutRoot) -> void:
	shootout = shootoutRoot

# Data lookups resolve the Shootout autoload through the tree (matching the
# Rodeo manager pattern) so headless test fakes can inject dictionaries on the
# fake shootout root instead.
func getDataSet(dataSet: String) -> Dictionary:
	var injected = shootout.get(dataSet)
	if injected is Dictionary:
		return injected
	var globals = shootout.get_node_or_null("/root/Shootout")
	if globals != null and globals.get(dataSet) is Dictionary:
		return globals.get(dataSet)
	return {}

## The shared target-set entry point (Docs/System Design/Shootout/Positions and
## Targeting.md). The act's Cylinder roll, belt consumption and other per-act
## costs happen exactly once, then the result applies to every living target in
## order. Empty/dead-only sets consume nothing.
func resolveActTargets(actType: String, actName: String, actingActor, targetActors: Array) -> void:
	match actType:
		"Moves":
			resolveMoveTargets(actName, actingActor, targetActors)
		"Items":
			resolveItemTargets(actName, actingActor, targetActors)

func resolveMove(moveName: String, actingActor, targetActor) -> void:
	resolveMoveTargets(moveName, actingActor, [targetActor])

func resolveMoveTargets(moveName: String, actingActor, targetActors: Array) -> void:
	var moveData = getDataSet("movesData").get(moveName, null)
	if moveData == null:
		push_warning("ShootoutActionResolver: unknown move '{moveName}'".format({ "moveName": moveName }))
		return
	var targets = _livingTargetActors(targetActors)
	if targets.is_empty():
		return
	var category = str(moveData.get("category", "ability"))
	if category == ATTACK_ABILITY_CATEGORY:
		var quality = getHitQuality(actingActor)
		if quality is String:
			resolveSpecialChamber(quality, actingActor, targets[0])
			return
		if quality == CylinderManagerScript.CHAMBER_MISS:
			for targetActor in targets:
				applyHitDamage(targetActor, 0, quality)
			advanceCylinder(actingActor)
			return
		var damageType = str(moveData.get("damageType", actingActor.weapon.get("type", "")))
		for targetActor in targets:
			var preview = calculateMoveDamage(moveData, actingActor, targetActor, quality)
			applyHitDamage(targetActor, int(preview.damage), quality)
			_commitIncomingEffects(targetActor, str(preview.damageType), actingActor)
			applyActEffects(moveData.get("effects", []), targetActor, actingActor.name, actingActor)
		advanceCylinder(actingActor)
	elif category == "duck":
		for targetActor in targets:
			applyActEffects(moveData.get("effects", []), targetActor, actingActor.name, actingActor)
	else:
		for targetActor in targets:
			applyActEffects(moveData.get("effects", []), targetActor, actingActor.name, actingActor)

func previewMoveDamage(moveName: String, actingActor, targetActor, quality = -1) -> Dictionary:
	var moveData = getDataSet("movesData").get(moveName, null)
	if !(moveData is Dictionary):
		return emptyDamageResult()
	if str(moveData.get("category", "ability")) != ATTACK_ABILITY_CATEGORY:
		return emptyDamageResult(str(moveData.get("damageType", "")))
	var resolvedQuality = getHitQuality(actingActor) if quality == -1 else quality
	if resolvedQuality is String or int(resolvedQuality) == CylinderManagerScript.CHAMBER_MISS:
		var result = emptyDamageResult(str(moveData.get("damageType", actingActor.weapon.get("type", ""))))
		result["quality"] = resolvedQuality
		return result
	return calculateMoveDamage(moveData, actingActor, targetActor, int(resolvedQuality))

func emptyDamageResult(damageType := "") -> Dictionary:
	return {
		"damage": 0,
		"quality": CylinderManagerScript.CHAMBER_MISS,
		"damageType": damageType,
		"offense": 0.0,
		"preDefense": 0.0,
		"afterFamilyDefense": 0.0,
		"afterDamageScaling": 0.0,
		"blocked": 0.0,
		"afterOutgoing": 0.0,
		"afterIncoming": 0.0,
	}

func calculateMoveDamage(moveData: Dictionary, actingActor, targetActor, quality: int) -> Dictionary:
	var damageScaling := float(moveData.get("damageScaling", 1.0))
	var damageType = str(moveData.get("damageType", actingActor.weapon.get("type", "")))
	var offense = float(actingActor.weapon.get("baseDamage", 0)) + offensiveStat(actingActor)
	var preDefense = offense * float(CylinderManagerScript.CHAMBER_DAMAGE_MULT[quality])
	var afterFamily = applyWeaponFamilyRule(preDefense, actingActor.weapon, targetDefense(targetActor))
	var scaled = afterFamily * damageScaling
	var blocked = maxf(0.0, preDefense * damageScaling - scaled)
	var afterOutgoing = applyOutgoingModifiers(actingActor, scaled, blocked, damageType)
	var afterIncoming = applyIncomingModifiers(targetActor, afterOutgoing, damageType, false, actingActor)
	return {
		"damage": maxi(0, floori(afterIncoming)),
		"quality": quality,
		"damageType": damageType,
		"offense": offense,
		"preDefense": preDefense,
		"afterFamilyDefense": afterFamily,
		"afterDamageScaling": scaled,
		"blocked": blocked,
		"afterOutgoing": afterOutgoing,
		"afterIncoming": afterIncoming,
	}

func _commitIncomingEffects(targetActor, damageType: String, actingActor) -> void:
	var effectManager = shootout.get("effectManager")
	if effectManager != null and effectManager.has_method("commitIncomingEffects"):
		effectManager.commitIncomingEffects(targetActor, damageType, actingActor)

func resolveItem(itemName: String, actingActor, targetActor) -> void:
	resolveItemTargets(itemName, actingActor, [targetActor])

func resolveItemTargets(itemName: String, actingActor, targetActors: Array) -> void:
	var itemData = getDataSet("itemsData").get(itemName, null)
	if itemData == null:
		push_warning("ShootoutActionResolver: unknown item '{itemName}'".format({ "itemName": itemName }))
		return
	var targets = _livingTargetActors(targetActors)
	if targets.is_empty():
		return
	if !_consumeBeltItem(actingActor, itemName):
		return
	var amount = int(itemData.get("baseAmount", 0))
	var damageType = str(itemData.get("damageType", ""))
	if amount > 0 and damageType != "":
		for targetActor in targets:
			var preview = calculateItemDamage(itemData, actingActor, targetActor)
			applyHitDamage(targetActor, int(preview.damage), CylinderManagerScript.CHAMBER_HIT)
			_commitIncomingEffects(targetActor, str(preview.damageType), actingActor)
			applyActEffects(itemData.get("effects", []), targetActor, actingActor.name, actingActor)
		return
	var effectManager = shootout.get("effectManager")
	for targetActor in targets:
		if effectManager != null and effectManager.has_method("healActor"):
			effectManager.healActor(targetActor.name, amount)
		else:
			targetActor.hp = mini(targetActor.hp + amount, targetActor.mxHp)
			shootout.spawnDamageNumber("+{amount}".format({ "amount": amount }), "green", targetActor.position + DAMAGE_NUMBER_OFFSET)
		applyActEffects(itemData.get("effects", []), targetActor, actingActor.name, actingActor)


func calculateItemDamage(itemData: Dictionary, actingActor, targetActor) -> Dictionary:
	var damageType = str(itemData.get("damageType", ""))
	var statPath = "damage.%s" % damageType.trim_prefix("stats.damage.")
	var statBase = 0
	if shootout != null and shootout.has_method("getCombatStat"):
		statBase = int(shootout.getCombatStat(actingActor, statPath))
	else:
		var pieces = statPath.split(".")
		var damageStats = actingActor.stats.get("damage", {})
		var typeStats = damageStats.get(pieces[1], {}) if pieces.size() > 2 else {}
		statBase = int(typeStats.get(pieces[2], 0)) if typeStats is Dictionary else 0
		statBase += classExplosiveBase(actingActor)
	var offense = float(itemData.get("baseAmount", 0)) + float(statBase)
	var weaponProfile = { "type": "explosive", "weapon": "explosive" }
	var afterFamily = applyWeaponFamilyRule(offense, weaponProfile, targetDefense(targetActor))
	var blocked = maxf(0.0, offense - afterFamily)
	var afterOutgoing = applyOutgoingModifiers(actingActor, afterFamily, blocked, damageType, float(itemData.get("damagePiercing", 0)))
	var afterIncoming = applyIncomingModifiers(targetActor, afterOutgoing, damageType, false, actingActor)
	return {
		"damage": maxi(0, floori(afterIncoming)),
		"damageType": damageType,
		"offense": offense,
		"afterFamilyDefense": afterFamily,
		"blocked": blocked,
		"afterOutgoing": afterOutgoing,
		"afterIncoming": afterIncoming,
	}


## Dead targets are dropped before any cost is charged. The same actor may
## appear more than once when taunt redirects several protected positions to it
## (Decided Open Question 4): each redirected position keeps its own hit.
func _livingTargetActors(targetActors: Array) -> Array:
	var living := []
	for targetActor in targetActors:
		if targetActor != null and is_instance_valid(targetActor) and int(targetActor.get("hp")) > 0:
			living.append(targetActor)
	return living


## Consumes one use. Party actors consume the matching reservation and report it
## for the one-shot Party write-back; enemy actor belts keep the legacy name-only
## behavior. A reservation mismatch consumes nothing.
func _consumeBeltItem(actingActor, itemName: String) -> bool:
	var reservations = actingActor.get("beltReservations")
	if reservations is Array and !reservations.is_empty():
		for reservationValue in reservations:
			if !(reservationValue is Dictionary):
				continue
			var reservation: Dictionary = reservationValue
			if str(reservation.get("combatId", "")) != itemName or int(reservation.get("quantity", 0)) <= 0:
				continue
			reservation["quantity"] = int(reservation.quantity) - 1
			_eraseOneBeltName(actingActor, itemName)
			if shootout != null and shootout.has_method("recordBeltConsumption"):
				shootout.recordBeltConsumption(str(reservation.get("instanceId", "")), itemName)
			return true
		push_warning("ShootoutActionResolver: '{itemName}' has no matching Party belt reservation.".format({ "itemName": itemName }))
		return false
	_eraseOneBeltName(actingActor, itemName)
	return true


func _eraseOneBeltName(actingActor, itemName: String) -> void:
	var belt = actingActor.items
	if belt is Array:
		belt.erase(itemName)

## The read-only weapon/shared attack pipeline (Docs/System Design/Shootout/
## Damage and Stats.md and Phase 2 of the stats implementation plan).
## Journey injuries (Docs/System Design/Shootout/Death Injury and Retreat.md):
## all damage accumulates on the actor node; the shootout root writes it back
## to the party at fight end. Only nodes with the field are tracked.
func recordInjury(targetActor, damage: int) -> void:
	if targetActor.get("injuryDamage") != null:
		targetActor.injuryDamage += damage

func offensiveStat(actingActor) -> float:
	if actingActor.weapon.type == "lasso" or actingActor.weapon.type == "melee":
		return 0.0
	var statPath = "damage.{type}.{weapon}".format({
		"type": actingActor.weapon.type,
		"weapon": actingActor.weapon.weapon
	})
	if shootout != null and shootout.has_method("getCombatStat"):
		return float(shootout.getCombatStat(actingActor, statPath))
	var base = float(actingActor.stats.damage[actingActor.weapon.type][actingActor.weapon.weapon])
	if actingActor.weapon.type == "explosive":
		base += classExplosiveBase(actingActor)
	return modifiedStat(actingActor, statPath, base)


## Shared stat read: the shootout root applies Rodeo modifiers first and effect
## modifiers second. Headless fakes without the root helper fall back to Rodeo.
func modifiedStat(actor, statPath: String, baseValue):
	if shootout != null and shootout.has_method("getCombatStat"):
		return shootout.getCombatStat(actor, statPath)
	if shootout != null and shootout.has_method("getModifiedStat"):
		return shootout.getModifiedStat(actor, statPath, baseValue)
	var rodeoManager = shootout.get("rodeoManager")
	if rodeoManager != null and rodeoManager.has_method("getStatModifier"):
		return rodeoManager.getStatModifier(actor, statPath, baseValue)
	return baseValue

func classExplosiveBase(actingActor) -> int:
	var cylinderManager = shootout.get("cylinderManager")
	if cylinderManager == null:
		return 0
	var characterClass = actingActor.get("characterClass")
	if characterClass == null or !cylinderManager.classesData.has(characterClass):
		return 0
	return int(cylinderManager.classesData[characterClass].get("explosiveBase", 0))

func targetDefense(targetActor) -> Dictionary:
	if shootout != null and shootout.has_method("getCombatStat"):
		return {
			"style": int(shootout.getCombatStat(targetActor, "style")),
			"sand": int(shootout.getCombatStat(targetActor, "sand")),
		}
	var stats = targetActor.get("stats")
	var defense = {}
	if stats is Dictionary:
		defense = stats.get("defense", { "style": 0, "sand": 0 })
	if !(defense is Dictionary):
		defense = { "style": 0, "sand": 0 }
	return {
		"style": int(modifiedStat(targetActor, "style", int(defense.get("style", 0)))),
		"sand": int(modifiedStat(targetActor, "sand", int(defense.get("sand", 0)))),
	}

# Weapon family rules (Docs/Combat.md): revolvers lose the higher of Style/Sand,
# rifles gain Style but lose Sand, shotguns gain Sand but lose Style;
# explosives, lassos and melee don't interact with defense.
func applyWeaponFamilyRule(damage: float, weapon: Dictionary, defense: Dictionary) -> float:
	var style = int(defense.get("style", 0))
	var sand = int(defense.get("sand", 0))
	match weapon.get("weapon", ""):
		"revolver":
			return damage - maxi(style, sand)
		"rifle":
			return damage + style - sand
		"shotgun":
			return damage + sand - style
		"explosive", "gunpowder", "liquid", "shrapnel":
			return damage - maxi(style, sand)
	return damage

# Effect hooks: damage piercing/decrease (outgoing; piercing can only reclaim
# the amount actually blocked by defense) and marks/flat modifiers (incoming).
# The Effects system implements these; the guards keep plain fakes working.
func applyOutgoingModifiers(actingActor, damage: float, blocked := 0.0, damageType := "", bonusPiercing := 0.0) -> float:
	var effectManager = shootout.get("effectManager")
	if effectManager != null and effectManager.has_method("applyOutgoingModifiers"):
		return effectManager.applyOutgoingModifiers(actingActor, damage, blocked, damageType, bonusPiercing)
	return damage

func applyIncomingModifiers(targetActor, damage: float, damageType := "", consume := true, actingActor = null) -> float:
	var effectManager = shootout.get("effectManager")
	if effectManager != null and effectManager.has_method("applyIncomingModifiers"):
		return effectManager.applyIncomingModifiers(targetActor, damage, damageType, consume, actingActor)
	return damage

# Instant damage/healing resolves first, then the act's effect list is applied.
# An effect may author `target: "self"` to land on the acting actor instead of
# the selected target (the Gunslinger's attack-and-reload); every other effect
# lands on the resolved target.
func applyActEffects(effectList, targetActor, sourceName: String, actingActor = null) -> void:
	if !(effectList is Array) or targetActor == null:
		return
	var effectManager = shootout.get("effectManager")
	if effectManager == null or !effectManager.has_method("applyEffect"):
		return
	for effect in effectList:
		var effectTarget = targetActor
		if actingActor != null and effect is Dictionary and str((effect as Dictionary).get("target", "")) == "self":
			effectTarget = actingActor
		effectManager.applyEffect(effectTarget.name, effect, sourceName)

func getHitQuality(actingActor):
	var cylinderManager = shootout.get("cylinderManager")
	if cylinderManager == null or !cylinderManager.has_method("hitQuality"):
		return CylinderManagerScript.CHAMBER_HIT
	return cylinderManager.hitQuality(actingActor.name)

func advanceCylinder(actingActor) -> void:
	var cylinderManager = shootout.get("cylinderManager")
	if cylinderManager != null and cylinderManager.has_method("advance"):
		cylinderManager.advance(actingActor.name)
		if shootout.has_method("refreshActorStats"):
			shootout.refreshActorStats(actingActor.name)

# Reload spends the Move without attacking; Jammed fails the attack and applies
# the authored class payload (target: self by default). Both consume the Chamber.
func resolveSpecialChamber(quality: String, actingActor, targetActor = null) -> void:
	match quality:
		"reload":
			shootout.spawnDamageNumber("Reload", "white", actingActor.position + DAMAGE_NUMBER_OFFSET)
		"jammed":
			var payload := _jammedPayload(actingActor)
			if payload.is_empty():
				push_warning("ShootoutActionResolver: '{actor}' has no authored Jammed payload".format({ "actor": actingActor.actorName }))
			else:
				var jammedTarget = targetActor if str(payload.get("target", "self")) == "selectedActor" else actingActor
				applyActEffects(payload.get("effects", []), jammedTarget, actingActor.name, actingActor)
			shootout.spawnDamageNumber("Jammed!", "yellow", actingActor.position + DAMAGE_NUMBER_OFFSET)
		_:
			push_warning("ShootoutActionResolver: unknown special chamber '{quality}'".format({ "quality": quality }))
	advanceCylinder(actingActor)


## Jammed buff/debuff source (Docs/System Design/Shootout/Cylinders.md): class
## data may author `jammed: { target: "self"|"selectedActor", effects: [...] }`.
func _jammedPayload(actingActor) -> Dictionary:
	var cylinderManager = shootout.get("cylinderManager")
	if cylinderManager == null:
		return {}
	var classData = cylinderManager.get("classesData")
	if !(classData is Dictionary):
		return {}
	var payload = classData.get(actingActor.get("characterClass"), {}).get("jammed", null)
	return payload if payload is Dictionary else {}

func applyHitDamage(targetActor, damage: int, quality: int) -> void:
	var label = "Miss" if quality == CylinderManagerScript.CHAMBER_MISS else str(damage)
	targetActor.hp -= damage
	recordInjury(targetActor, damage)
	shootout.spawnDamageNumber(label, CHAMBER_COLORS[quality], targetActor.position + DAMAGE_NUMBER_OFFSET)

func applyDamage(targetActor, damage) -> void:
	targetActor.hp -= damage
	recordInjury(targetActor, damage)
	shootout.spawnDamageNumber(damage, "red", targetActor.position + DAMAGE_NUMBER_OFFSET)
