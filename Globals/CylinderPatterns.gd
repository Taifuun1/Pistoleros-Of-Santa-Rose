extends RefCounted
class_name CylinderPatterns

## Canonical Cylinder pattern helpers shared by item generation, equipment
## projection, save/content validation, presentation and the Shootout manager.
## A Cylinder pattern is an Array of numeric Chamber contributions (-3..3,
## length 2-6). Special Chambers (reload/jammed) are Magazines-only and are
## never valid pattern values.

const MIN_PATTERN_LENGTH := 2
const MAX_PATTERN_LENGTH := 6
const MIN_PATTERN_VALUE := -3
const MAX_PATTERN_VALUE := 3


static func isValidPattern(value) -> bool:
	if !(value is Array):
		return false
	var pattern: Array = value
	if pattern.size() < MIN_PATTERN_LENGTH or pattern.size() > MAX_PATTERN_LENGTH:
		return false
	for entry in pattern:
		if typeof(entry) != TYPE_INT:
			return false
		if int(entry) < MIN_PATTERN_VALUE or int(entry) > MAX_PATTERN_VALUE:
			return false
	return true


static func isPatternList(value) -> bool:
	if !(value is Array) or (value as Array).is_empty():
		return false
	for entry in value:
		if !isValidPattern(entry):
			return false
	return true


## Canonical item/actor payload: either one pattern or a list of patterns.
## Legacy scalar values (D-01) are inactive and produce no patterns.
static func normalizePatterns(value) -> Array:
	var result := []
	if isValidPattern(value):
		result.append((value as Array).duplicate())
		return result
	if isPatternList(value):
		for pattern in value:
			result.append((pattern as Array).duplicate())
	return result


## D-01: legacy scalar integers stay valid/descriptive but never infer a pattern.
static func storedValueIsValid(value) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	return isValidPattern(value) or isPatternList(value)


static func affixValueIsValid(value) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	return isValidPattern(value)


## Returns true unless an item carries a malformed cylinderIncrease payload.
## Scalar legacy values are accepted by D-01.
static func isItemPayloadValid(item) -> bool:
	if !(item is Dictionary):
		return true
	var data: Dictionary = item
	var stats = data.get("stats", null)
	if stats is Dictionary and (stats as Dictionary).has("cylinderIncrease"):
		if !storedValueIsValid((stats as Dictionary)["cylinderIncrease"]):
			return false
	for key in ["prefix", "suffix"]:
		var affix = data.get(key, null)
		if affix is Dictionary and str((affix as Dictionary).get("stat", "")) == "cylinderIncrease":
			if !affixValueIsValid((affix as Dictionary).get("value", null)):
				return false
	return true


static func fromItemStats(stats) -> Array:
	if !(stats is Dictionary):
		return []
	return normalizePatterns((stats as Dictionary).get("cylinderIncrease", null))


## Stores a newly rolled pattern under the authored affix key. One pattern keeps
## the documented single-pattern shape; two affixes on the same item store a
## pattern list so their values stay in -3..3 individually.
static func appendPatternToItemStats(stats: Dictionary, statKey: String, pattern: Array) -> void:
	if !isValidPattern(pattern):
		return
	var existing = stats.get(statKey, null)
	if existing == null:
		stats[statKey] = pattern.duplicate()
	elif isValidPattern(existing):
		stats[statKey] = [(existing as Array).duplicate(), pattern.duplicate()]
	elif isPatternList(existing):
		var patterns: Array = (existing as Array).duplicate(true)
		patterns.append(pattern.duplicate())
		stats[statKey] = patterns
	else:
		stats[statKey] = pattern.duplicate()


static func formatPattern(pattern: Array) -> String:
	var parts := []
	for entry in pattern:
		parts.append(str(int(entry)))
	return "[%s]" % ", ".join(parts)


static func formatPatterns(value) -> String:
	var patterns := normalizePatterns(value)
	if patterns.is_empty():
		return "None"
	var parts := []
	for pattern in patterns:
		parts.append(formatPattern(pattern))
	return " + ".join(parts)
