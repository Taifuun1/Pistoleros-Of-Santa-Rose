extends Node


# A full raider camp, four separate attackers. Same existing bandit actor and
# rout win condition as CanyonRaiders, so published compositions stay accurate.
var data = {
	"name": "Canyon Raider Camp",
	"kind": "dustup",
	"flair": "Ruckus",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"playerTeamMode": "party",
	"lootTable": "Bandits",
	"winCondition": { "type": "rout" },
	"teams": {
		"enemy team": {
			"Bandits": {
				"Kipley Pistolero": {
					"positions": [1, 2, 3, 4]
				}
			}
		}
	}
}
