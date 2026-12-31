extends Node


# Regular Wild West encounter: a small raider gang working the trail caches.
# Uses the existing Pistolero bandit actor and the default rout win condition.
var data = {
	"name": "Wild West Raiders",
	"kind": "dustup",
	"flair": "Scuffle",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"playerTeamMode": "party",
	"lootTable": "Bandits",
	"winCondition": { "type": "rout" },
	"teams": {
		"enemy team": {
			"Bandits": {
				"Kipley Wilds Pistolero": {
					"positions": [1, 2, 3]
				}
			}
		}
	}
}
