extends Node


# Regular canyon encounter: a small raider gang working the trail caches.
# Uses the existing Pistolero bandit actor and the default rout win condition.
var data = {
	"name": "Canyon Raiders",
	"kind": "dustup",
	"flavor": "Scuffle",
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
					"positions": [1, 2, 3]
				}
			}
		}
	}
}