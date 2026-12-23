extends Node

## Authored herb definitions
## (Docs/System Design/Iterative/Generated Location Polish.md §13).
##
## Presentation and yield data only: the minigame owns timing and results, and
## the active owner (a Trail expedition today) commits loot and depletion.

## Rarity drives how many plants of one herb can spawn in a generated chunk.
const RARITY_SPAWN_COUNTS := {
	"common": [4, 6],
	"uncommon": [2, 4],
	"rare": [1, 2],
}

const HERBS := {
	"golden_alexander": {
		"displayName": "Golden Alexander",
		"worldAnimation": "res://Animations/Locations/Flowers/GoldenAlexanderAnimations.tscn",
		"closeUpTexture": "res://Assets/Interactables/GoldenAlexander.png",
		"baseYield": 4,
		"maximumQualityBonus": 8,
	},
	"bee_balm": {
		"displayName": "Bee Balm",
		"rarity": "common",
		"worldTexture": "res://Assets/Interactables/BeeBalm.png",
		"closeUpTexture": "res://Assets/Quests/BeeBalm.png",
		"baseYield": 4,
		"maximumQualityBonus": 8,
	},
	"st_johns_wort": {
		"displayName": "St. Johns Wort",
		"rarity": "uncommon",
		"worldTexture": "res://Assets/Interactables/StJohnsWort.png",
		"closeUpTexture": "res://Assets/Quests/StJohnsWort.png",
		"baseYield": 4,
		"maximumQualityBonus": 8,
	},
	"yarrow": {
		"displayName": "Yarrow",
		"rarity": "rare",
		"worldTexture": "res://Assets/Interactables/Yarrow.png",
		"closeUpTexture": "res://Assets/Quests/Yarrow.png",
		"baseYield": 4,
		"maximumQualityBonus": 8,
	},
}


## Copy of one herb definition, or {} for an unknown id.
static func getHerb(herbId: String) -> Dictionary:
	var entry = HERBS.get(herbId.strip_edges(), null)
	return (entry as Dictionary).duplicate(true) if entry is Dictionary else {}


static func hasHerb(herbId: String) -> bool:
	return HERBS.has(herbId.strip_edges())


## Inclusive chunk spawn-count range for one herb's rarity, or [] when unknown.
static func getChunkSpawnCount(herbId: String) -> Array:
	var entry = HERBS.get(herbId.strip_edges(), null)
	if !(entry is Dictionary):
		return []
	var counts = RARITY_SPAWN_COUNTS.get(str((entry as Dictionary).get("rarity", "")), null)
	return (counts as Array).duplicate() if counts is Array else []


## Deterministic Clean Cut track seed for one persistent source.
static func sourceSeed(sessionId: String, sourceId: String) -> int:
	return hash([sessionId, sourceId])
