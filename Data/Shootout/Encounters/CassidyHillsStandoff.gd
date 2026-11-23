extends Node


# Cassidy Hills showdown (commit 20): the hill crew's core — tank, rider and
# support — against three Pistoleros of Santa Rose. The support and tank
# archetypes play their per-family weights in a real fight.
var data = {
	"name": "Cassidy Hills Standoff",
	"kind": "showdown",
	"flavor": "Gunfight",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"lootTable": "Cassidy Hills Bandits",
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
				"Cassidy Bulldozer": {
					"positions": [1]
				},
				"Cassidy Rider": {
					"positions": [2]
				},
				"Cassidy Whisperer": {
					"positions": [3]
				}
			}
		}
	}
}
