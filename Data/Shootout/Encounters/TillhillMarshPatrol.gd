extends Node


# Tillhill Marsh regular encounter: a causeway patrol working the foggy marsh
# roads. Same rout win condition and shared background as the other Zone
# encounters, so the newspaper projection matches real content.
var data = {
	"name": "Tillhill Marsh Patrol",
	"kind": "dustup",
	"flavor": "Scuffle",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"lootTable": "Tillhill Marsh Bandits",
	"winCondition": { "type": "rout" },
	"teams": {
		"player team": {
			"Named People": {
				"Walker Langley": {
					"positions": [1, 2, 3]
				}
			}
		},
		"enemy team": {
			"Bandits": {
				"Tillhill Pistolero": {
					"positions": [1, 2, 3]
				}
			}
		}
	}
}