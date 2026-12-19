extends Node

## Authored main-quest progression (Docs/System Design/System Coherence.md §6).
## Completing a main quest selects one row; the highest selected row owns the
## shared party level, the rolled-item rarity and the loot band. Values are
## balance placeholders like the rest of the combat content.

const ItemGenerationScript = preload("res://Globals/ItemGeneration.gd")
const BANDS := ["early", "mid", "late"]

var data = {
	"rows": [
		{ "quest_id": "", "level": 1, "rarity": "common", "band": "early" },
		{ "quest_id": "pistoleros_regroup", "level": 2, "rarity": "uncommon", "band": "early" },
		{ "quest_id": "bank_robbery", "level": 3, "rarity": "rare", "band": "mid" },
	],
}


## Pure validation shared by the projection loader and the content lint.
## @param questIds Array quest ids authored in the canonical quest catalog
## @return Array of error strings; empty when every row is usable
func validate(questIds: Array) -> Array:
	var errors := []
	var rows = data.get("rows", null)
	if !(rows is Array) or (rows as Array).is_empty():
		return ["progression rows must be a non-empty Array"]
	var seenQuests := {}
	var seenLevels := {}
	var previousLevel := 0
	var hasBaseRow := false
	for rowValue in rows:
		if !(rowValue is Dictionary):
			errors.append("progression row must be a Dictionary")
			continue
		var row: Dictionary = rowValue
		var questId := str(row.get("quest_id", ""))
		if questId == "":
			hasBaseRow = true
		elif !questIds.has(questId):
			errors.append("progression row '%s' is not an authored quest" % questId)
		if seenQuests.has(questId):
			errors.append("progression row '%s' is duplicated" % questId)
		seenQuests[questId] = true
		var levelValue = row.get("level", null)
		if typeof(levelValue) != TYPE_INT or int(levelValue) < 1:
			errors.append("progression row '%s' needs a positive integer level" % questId)
			continue
		var level := int(levelValue)
		if level <= previousLevel:
			errors.append("progression levels must strictly ascend (row '%s')" % questId)
		previousLevel = level
		if seenLevels.has(level):
			errors.append("progression level %d is duplicated" % level)
		seenLevels[level] = true
		var rarity := str(row.get("rarity", ""))
		if !ItemGenerationScript.RARITIES.has(rarity):
			errors.append("progression row '%s' has unauthored rarity '%s'" % [questId, rarity])
		var band := str(row.get("band", ""))
		if !BANDS.has(band):
			errors.append("progression row '%s' has unauthored band '%s'" % [questId, band])
	if !hasBaseRow:
		errors.append("progression needs a base row without a quest id")
	return errors
