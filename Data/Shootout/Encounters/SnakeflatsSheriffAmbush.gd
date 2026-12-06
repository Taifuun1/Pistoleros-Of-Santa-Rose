extends Node


# Snakeflats Sheriff ambush outside the bank (Bank Robbery, B3.7). A rout fight;
# the Sheriff plus a Deputy confront the gang. Quest progression owns the payout,
# so the encounter itself produces no combat loot.
var data = {
	"name": "Snakeflats Sheriff Ambush",
	"kind": "dustup",
	"flavor": "Bank Escape",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"loot": false,
	"winCondition": { "type": "rout" },
	"teams": {
		"player team": {
			"Named People": {
				"Walker Langley": {
					"positions": [1]
				},
				"Gwyneth Remington": {
					"positions": [2]
				},
				"Aiyana": {
					"positions": [3]
				}
			}
		},
		"enemy team": {
			"Named People": {
				"Snakeflats Sheriff": {
					"positions": [1]
				},
				"Deputy": {
					"positions": [3]
				}
			}
		}
	}
}
