extends Node


# First authored boss Showdown (commit 21): the sheriff and his deputy against
# three Pistoleros of Santa Rose. The fight is not a rout — Wyatt breaks off at
# half HP and is still standing when the party takes the field, so the deputy
# can be left alive on the winning side.
var data = {
	"name": "The Sheriff's Reckoning",
	"kind": "showdown",
	"flavor": "High Noon",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"lootTable": "Wyatt Garrett",
	"winCondition": { "type": "hp_below", "actorName": "Wyatt Garrett", "fraction": 0.5 },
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
			"Named People": {
				"Wyatt Garrett": {
					"positions": [1]
				},
				"Deputy": {
					"positions": [3]
				}
			}
		}
	}
}
