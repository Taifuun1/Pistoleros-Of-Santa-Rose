class_name ShootoutCylinderManager
extends RefCounted

## The Cylinder system (Docs/System Design/Shootout/Cylinders.md): builds each
## actor's final Cylinder from character/class/weapon Magazines, tracks the
## current Chamber, and decides hit quality for weapon attacks.

const WeaponDataScript = preload("res://Data/Items/WeaponData.gd")
const CylinderPatternsScript = preload("res://Globals/CylinderPatterns.gd")

# Hit quality ids 0-3 (Miss, Graze, Hit, Critical Hit); strings are special
# Chambers ("reload", "jammed") that bypass numeric quality entirely.
const CHAMBER_MISS = 0
const CHAMBER_GRAZE = 1
const CHAMBER_HIT = 2
const CHAMBER_CRITICAL = 3

# Damage multipliers per hit quality (placeholder values from Docs/Combat.md).
const CHAMBER_DAMAGE_MULT = [0.0, 0.5, 1.0, 1.5]

# Fallback when the equipped weapon has no usable Magazine: a plain all-Hit cylinder.
const DEFAULT_CYLINDER = [2, 2, 2, 2]

const MIN_CYLINDER_LENGTH = 2
const MAX_CYLINDER_LENGTH = 6

var shootout
var classesData = {}
var weaponMagazines = {}

# actorName -> { cylinder, chamberIndex, characterMagazine, classMagazine,
# weaponMagazine, patternSources, modifier }
var cylinders = {}


func init(shootoutRoot) -> void:
	shootout = shootoutRoot
	# Resolved through the tree instead of the autoload identifiers so the
	# manager stays loadable in headless test runs, where autoloads don't exist.
	var shootoutGlobals = shootoutRoot.get_node_or_null("/root/Shootout")
	if shootoutGlobals != null:
		var loadedClasses = shootoutGlobals.get("classesData")
		if loadedClasses is Dictionary:
			classesData = loadedClasses
	var weaponData = WeaponDataScript.new()
	var loadedMagazines = weaponData.get("magazines")
	weaponMagazines = loadedMagazines.duplicate(true) if loadedMagazines is Dictionary else {}


func registerActor(actor) -> void:
	if actor == null:
		return
	var characterMagazine = actor.get("characterMagazine")
	var characterClass = actor.get("characterClass")
	var classMagazine = null
	if characterClass != null and classesData.has(characterClass):
		classMagazine = classesData[characterClass].get("magazine", null)
	var weaponMagazine = null
	var weapon = actor.get("weapon")
	if weapon is Dictionary:
		var weaponId := str(weapon.get("definitionId", ""))
		var weaponFamily := str(weapon.get("weapon", ""))
		if weaponId != "" and weaponMagazines.has(weaponId):
			weaponMagazine = weaponMagazines[weaponId]
		elif weaponFamily != "":
			weaponMagazine = weaponMagazines.get(weaponFamily, null)
	# Canonical projection lane: CharacterStatCalculator (and authored direct
	# actors) supply pattern arrays on stats.cylinderPatterns. Legacy scalar
	# stats.cylinderIncrease values are inactive per D-01.
	var patternSources: Array = []
	var actorStats = actor.get("stats")
	if actorStats is Dictionary:
		patternSources = CylinderPatternsScript.normalizePatterns((actorStats as Dictionary).get("cylinderPatterns", null))
	var supplyModifiers: Array = []
	var rawSupplyModifiers = actor.get("supplyCylinderModifiers")
	if rawSupplyModifiers is Array:
		supplyModifiers = (rawSupplyModifiers as Array).duplicate(true)
	cylinders[actor.name] = {
		"characterMagazine": characterMagazine if characterMagazine is Array else [],
		"classMagazine": classMagazine if classMagazine is Array else [],
		"weaponMagazine": weaponMagazine if weaponMagazine is Array else [],
		"patternSources": patternSources,
		"supplyModifiers": supplyModifiers,
		"modifier": null,
		"chamberIndex": 0,
		"cylinder": [],
	}
	rebuild(actor.name)


func unregisterActor(actorName: String) -> void:
	cylinders.erase(actorName)


func hasCylinder(actorName: String) -> bool:
	return cylinders.has(actorName)


func getCylinder(actorName: String) -> Array:
	if cylinders.has(actorName):
		return cylinders[actorName].cylinder
	return []


func getChamberIndex(actorName: String) -> int:
	if cylinders.has(actorName):
		return cylinders[actorName].chamberIndex
	return 0


func currentChamber(actorName: String):
	var cylinder = getCylinder(actorName)
	if cylinder.is_empty():
		return null
	return cylinder[getChamberIndex(actorName)]


## Hit quality for the actor's next weapon attack: a special Chamber string
## passes through unchanged; numeric Chambers are raised by the Rodeo
## hit-quality floor (e.g. Natural Gunslinger: cannot Miss or Graze).
func hitQuality(actorName: String):
	var chamber = currentChamber(actorName)
	if chamber == null:
		return CHAMBER_HIT
	if chamber is String:
		return chamber
	return maxi(chamber, getHitQualityFloor(actorName))


## Highest quality floor from Rodeo effects and the separate Supply Cigarette
## layer (Church Goers Graze floor). Special Chambers never use this floor.
func getHitQualityFloor(actorName: String) -> int:
	var floor := CHAMBER_MISS
	if shootout != null:
		var rodeoManager = shootout.get("rodeoManager")
		if rodeoManager != null and rodeoManager.has_method("getHitQualityFloor"):
			var actor = shootout.getActor(actorName) if shootout.has_method("getActor") else null
			floor = maxi(floor, int(rodeoManager.getHitQualityFloor(actor)))
	if cylinders.has(actorName):
		for modifierValue in cylinders[actorName].get("supplyModifiers", []):
			if !(modifierValue is Dictionary):
				continue
			var cylinder = (modifierValue as Dictionary).get("cylinder", {})
			if cylinder is Dictionary and str((cylinder as Dictionary).get("kind", "")) == "quality_floor":
				floor = maxi(floor, clampi(int((cylinder as Dictionary).get("floor", 0)), 0, CHAMBER_CRITICAL))
	return floor


## Only weapon attacks and attack abilities advance the Cylinder; the move is
## spent either way (Reload/Jammed consume it without attacking).
func advance(actorName: String) -> void:
	if !cylinders.has(actorName):
		return
	var entry = cylinders[actorName]
	var length = entry.cylinder.size()
	if length == 0:
		return
	entry.chamberIndex = (entry.chamberIndex + 1) % length


## The Cylinder effect type (Docs/Combat.md): one active modifier at a time;
## applying a new one replaces the previous. The modifier never changes special
## Chambers, and is re-derived from the source Magazines so it never compounds.
func applyCylinderModifier(actorName: String, modifier: Dictionary) -> void:
	if !cylinders.has(actorName):
		return
	cylinders[actorName].modifier = modifier
	rebuild(actorName)


func clearCylinderModifier(actorName: String) -> void:
	if !cylinders.has(actorName):
		return
	cylinders[actorName].modifier = null
	rebuild(actorName)


func rebuild(actorName: String) -> void:
	if !cylinders.has(actorName):
		return
	var entry = cylinders[actorName]
	entry.cylinder = buildCylinder(
		entry.weaponMagazine,
		entry.classMagazine,
		entry.characterMagazine,
		entry.get("patternSources", []),
		entry.get("modifier", null),
		entry.get("supplyModifiers", [])
	)
	if entry.chamberIndex >= entry.cylinder.size():
		entry.chamberIndex = 0


## Builds the final Cylinder: the equipped weapon Magazine alone determines
## length (2-6); class/character entries participate only inside that length.
## cylinderIncrease patterns add numeric Chamber values at overlapping indices
## and never extend the Cylinder or introduce/replace special Chambers. Numerics
## clamp to 0-3 after the optional ordinary modifier is applied.
static func buildCylinder(
	weaponMagazine: Array,
	classMagazine: Array,
	characterMagazine: Array,
	patternSources: Array = [],
	modifier = null,
	supplyModifiers: Array = []
) -> Array:
	if weaponMagazine.is_empty():
		return DEFAULT_CYLINDER.duplicate()
	var sources = [weaponMagazine, classMagazine, characterMagazine]
	var patterns = CylinderPatternsScript.normalizePatterns(patternSources)
	var length = clampi(weaponMagazine.size(), MIN_CYLINDER_LENGTH, MAX_CYLINDER_LENGTH)
	var cylinder = []
	for i in length:
		var special = null
		var numeric = 0
		for source in sources:
			if i >= source.size():
				continue
			var value = source[i]
			if value is String:
				if special == null:
					special = value
			elif typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
				numeric += int(value)
		for pattern in patterns:
			if i >= pattern.size():
				continue
			var contribution = pattern[i]
			if typeof(contribution) == TYPE_INT or typeof(contribution) == TYPE_FLOAT:
				numeric += int(contribution)
		var finalValue
		if special != null:
			finalValue = special
		else:
			finalValue = clampi(numeric, CHAMBER_MISS, CHAMBER_CRITICAL)
			if modifier != null and modifierAppliesTo(modifier, i):
				finalValue = clampi(finalValue + int(modifier.get("amount", 0)), CHAMBER_MISS, CHAMBER_CRITICAL)
		cylinder.append(finalValue)
	return applySupplyCylinderLayer(cylinder, supplyModifiers)


## Separate Supply Cigarette layer applied after the ordinary modifier. It only
## touches numeric Chambers (never Reload/Jammed) and clamps numerics to 0-3.
## Quality-floor effects are read in getHitQualityFloor rather than rewriting
## the stored Chamber value.
static func applySupplyCylinderLayer(chambers: Array, supplyModifiers: Array) -> Array:
	if chambers.is_empty() or supplyModifiers.is_empty():
		return chambers
	var result: Array = chambers.duplicate()
	var deltas := {}
	var replacements := {}
	for modifierValue in supplyModifiers:
		if !(modifierValue is Dictionary):
			continue
		var modifier: Dictionary = modifierValue
		var cylinder = modifier.get("cylinder", null)
		if !(cylinder is Dictionary) or (cylinder as Dictionary).is_empty():
			continue
		var effect: Dictionary = cylinder
		match str(effect.get("kind", "")):
			"parity_shift":
				var parity := str(effect.get("parity", ""))
				var amount := int(effect.get("amount", 0))
				for index in result.size():
					if !_isNumericChamber(result[index]):
						continue
					var position := index + 1
					var matches := (parity == "even" and position % 2 == 0) or (parity == "odd" and position % 2 == 1)
					if matches:
						deltas[index] = int(deltas.get(index, 0)) + amount
			"indexed_shift":
				var shifts = effect.get("shifts", [])
				var numeric_index := 0
				for index in result.size():
					if !_isNumericChamber(result[index]):
						continue
					numeric_index += 1
					if shifts is Array:
						for shiftValue in shifts:
							if shiftValue is Dictionary and int(shiftValue.get("index", 0)) == numeric_index:
								deltas[index] = int(deltas.get(index, 0)) + int(shiftValue.get("amount", 0))
			"numeric_roll":
				var resultData = modifier.get("cylinderResult", {})
				var rolls = resultData.get("rolls", []) if resultData is Dictionary else []
				if rolls is Array:
					for index in result.size():
						if !_isNumericChamber(result[index]):
							continue
						if index < rolls.size() and _isNumericChamber(rolls[index]):
							replacements[index] = clampi(int(rolls[index]), CHAMBER_MISS, CHAMBER_CRITICAL)
			_:
				pass
	for index in result.size():
		if !_isNumericChamber(result[index]):
			continue
		var value := int(result[index])
		if replacements.has(index):
			value = int(replacements[index])
		if deltas.has(index):
			value += int(deltas[index])
		result[index] = clampi(value, CHAMBER_MISS, CHAMBER_CRITICAL)
	return result


static func _isNumericChamber(value) -> bool:
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return true
	return false


static func modifierAppliesTo(modifier: Dictionary, index: int) -> bool:
	var chambers = modifier.get("chambers", "all")
	if chambers is Array:
		return index in chambers
	# Compare same types only: mixed-type equality (e.g. Array == String) is a
	# runtime error, so handle the "all" string case behind a type check.
	if chambers is String:
		return chambers == "all"
	return false
