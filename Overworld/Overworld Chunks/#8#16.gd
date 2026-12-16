extends Node2D

## The ranch anchor is a cutscene hand-off, not an enterable Location: the
## confrontation beat plays on the tile and its `nextEncounter` launches the
## standoff, whose victory returns the party here for the after-fight chain.
var locations = {
	"Texas Freedom Ranch": {
		"tiles": PackedVector2Array([
			Vector2i(3, 4)
		]),
		"encounter": {
			"questId": "bank_robbery",
			"objectiveId": "get_horses_from_texas_freedom",
			"encounterPath": "res://Data/Shootout/Encounters/TexasFreedomStandoff.gd",
			"zoneId": "wild_west"
		},
		"entryBeats": [
			{ "arc": "Bank Robbery", "name": "Texas Freedom Ranch" }
		]
	}
}

var triggers = {
	"Ranch After Fight": {
		"tiles": PackedVector2Array([
			Vector2i(3, 4)
		]),
		"cutscene": "Texas Freedom Fight End",
		"arc": "Bank Robbery",
		"requiresCutscene": "Texas Freedom Ranch",
		"requiresObjectiveCompleted": "bank_robbery:get_horses_from_texas_freedom"
	}
}

var spawnPoints = {
	"Fluffy Rabbit": {
		"type": "Animals",
		"tiles": PackedVector2Array([
			Vector2i(1, 1)
		]),
		"chance": 100,
		"maximum": 3
	}
}
