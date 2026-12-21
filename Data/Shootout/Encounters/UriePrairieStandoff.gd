extends Node


# Urie Prairie showdown: the prairie crew's core — tank, rider and support —
# against three Pistoleros of Santa Rose. The support and tank archetypes play
# their per-family weights in a real fight.
var data = {
	"name": "Urie Prairie Standoff",
	"kind": "showdown",
	"flavor": "Gunfight",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"lootTable": "Urie Prairie Bandits",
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
				"Urie Bulldozer": {
					"positions": [1]
				},
				"Urie Rider": {
					"positions": [2]
				},
				"Urie Whisperer": {
					"positions": [3]
				}
			}
		}
	}
}