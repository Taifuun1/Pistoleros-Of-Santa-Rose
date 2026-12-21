extends Node


# Tillhill Marsh showdown: the marsh crew's core — tank, rider and support —
# against three Pistoleros of Santa Rose. The support and tank archetypes play
# their per-family weights in a real fight.
var data = {
	"name": "Tillhill Marsh Standoff",
	"kind": "showdown",
	"flavor": "Gunfight",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"lootTable": "Tillhill Marsh Bandits",
	"winCondition": { "type": "rout" },
	"teams": {
		"player team": {
			"Named People": {
				"Walker Langley": {
					"positions": [1]
				},
				"Morrison Branson": {
					"positions": [2]
				},
				"Manuel Cárdenas": {
					"positions": [3]
				}
			}
		},
		"enemy team": {
			"Bandits": {
				"Tillhill Bulldozer": {
					"positions": [1]
				},
				"Tillhill Rider": {
					"positions": [2]
				},
				"Tillhill Whisperer": {
					"positions": [3]
				}
			}
		}
	}
}