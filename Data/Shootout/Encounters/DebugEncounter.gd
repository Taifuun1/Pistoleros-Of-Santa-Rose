extends Node


# Dedicated debug/default encounter used when a Shootout is run directly.
# Three authored raiders keep real combat, targeting and multi-target paths
# valid without depending on production Zone content.
var data = {
	"name": "Testing Encounter",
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
