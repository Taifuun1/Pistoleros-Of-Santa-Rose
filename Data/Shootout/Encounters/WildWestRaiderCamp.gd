extends Node


# A full raider camp, four separate attackers. Same existing bandit actor and
# rout win condition as WildWestRaiders, so published compositions stay accurate.
var data = {
	"name": "Wild West Raider Camp",
	"kind": "dustup",
	"flair": "Ruckus",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"playerTeamMode": "party",
	"lootTable": "Bandits",
	"winCondition": { "type": "rout" },
	"teams": {
		"enemy team": {
			"Bandits": {
				"Kipley Wilds Pistolero": {
					"positions": [1, 2, 3, 4]
				}
			}
		}
	}
}
