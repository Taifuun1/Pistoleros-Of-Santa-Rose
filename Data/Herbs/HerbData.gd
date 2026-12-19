extends Node

## Authored herb definitions
## (Docs/System Design/Iterative/Generated Location Polish.md §13).
##
## Presentation and yield data only: the minigame owns timing and results, and
## the active owner (a Trail expedition today) commits loot and depletion.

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
		"worldTexture": "res://Assets/Interactables/BeeBalm.png",
		"closeUpTexture": "res://Assets/Quests/BeeBalm.png",
		"baseYield": 4,
		"maximumQualityBonus": 8,
	},
	"st_johns_wort": {
		"displayName": "St. Johns Wort",
		"worldTexture": "res://Assets/Interactables/StJohnsWort.png",
		"closeUpTexture": "res://Assets/Quests/StJohnsWort.png",
		"baseYield": 4,
		"maximumQualityBonus": 8,
	},
	"yarrow": {
		"displayName": "Yarrow",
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


## Deterministic Clean Cut track seed for one persistent source.
static func sourceSeed(sessionId: String, sourceId: String) -> int:
	return hash([sessionId, sourceId])
