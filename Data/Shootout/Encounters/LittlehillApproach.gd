extends Node


# Authored prologue quest fight. Payment belongs to quest progression, so the
# encounter itself produces no combat loot in either Trail state.
var data = {
	"name": "Littlehill Approach",
	"kind": "dustup",
	"flair": "Ambush",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"playerTeamMode": "authored",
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
				}
			}
		},
		"enemy team": {
			"Bandits": {
				"Kipley Wilds Pistolero": {
					"positions": [1, 2]
				}
			}
		}
	}
}
