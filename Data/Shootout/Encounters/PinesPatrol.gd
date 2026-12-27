extends Node


# Kipley Wilds regular encounter: a Pistolero patrol.
# Same rout win condition and shared background as the canyon encounters, so
# the newspaper projection matches real content.
var data = {
	"name": "Whispering Pines Patrol",
	"kind": "dustup",
	"flair": "Scuffle",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"playerTeamMode": "party",
	"lootTable": "Bandits",
	"winCondition": { "type": "rout" },
	"teams": {
		"enemy team": {
			"Bandits": {
				"Kipley Pistolero": {
					"positions": [1, 2, 3]
				}
			}
		}
	}
}
