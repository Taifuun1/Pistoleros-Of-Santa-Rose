extends Node


# Regular canyon encounter: a small raider gang working the trail caches.
# Uses the existing Pistolero bandit actor and the default rout win condition.
var data = {
	"name": "Canyon Raiders",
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
