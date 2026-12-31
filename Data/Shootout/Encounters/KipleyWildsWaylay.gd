extends Node


# Kipley Wilds regular encounter: a waylay with the anti-Style guard anchoring
# the back column behind two Pistoleros. Aiyana uses live Party data when
# recruited, otherwise her authored Data/Actors file.
var data = {
	"name": "Kipley Wilds Waylay",
	"kind": "dustup",
	"flair": "Hold-up",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"playerTeamMode": "party",
	"lootTable": "Bandits",
	"winCondition": { "type": "rout" },
	"teams": {
		"enemy team": {
			"Bandits": {
				"Kipley Wilds Pistolero": {
					"positions": [1, 2]
				},
				"Kipley Wilds Bobtail Guard": {
					"positions": [3]
				}
			}
		}
	}
}
