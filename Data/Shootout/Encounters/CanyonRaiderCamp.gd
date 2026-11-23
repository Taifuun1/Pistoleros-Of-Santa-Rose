extends Node


# A full raider camp, four separate attackers. Same existing bandit actor and
# rout win condition as CanyonRaiders, so published compositions stay accurate.
var data = {
	"name": "Canyon Raider Camp",
	"kind": "dustup",
	"flavor": "Ruckus",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"lootTable": "Bandits",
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
				"Pistolero": {
					"positions": [1, 2, 3, 4]
				}
			}
		}
	}
}