extends Node


# Cassidy Hills regular encounter: a waylay where the hill guard anchors the
# back column behind two Pistoleros. Aiyana and Gwyneth use live Party data when
# recruited, otherwise their authored Data/Actors files.
var data = {
	"name": "Cassidy Hills Waylay",
	"kind": "dustup",
	"flair": "Hold-up",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"playerTeamMode": "party",
	"lootTable": "Cassidy Hills Bandits",
	"winCondition": { "type": "rout" },
	"teams": {
		"enemy team": {
			"Bandits": {
				"Cassidy Hills Pistolero": {
					"positions": [1, 2]
				},
				"Cassidy Hills Bobtail Guard": {
					"positions": [3]
				}
			}
		}
	}
}
