extends Node


# Urie Prairie regular encounter: a waylay where the Urie Prairie guard anchors the
# back column behind two Pistoleros. Aiyana and Gwyneth use live Party data when
# recruited, otherwise their authored Data/Actors files.
var data = {
	"name": "Urie Prairie Waylay",
	"kind": "dustup",
	"flair": "Hold-up",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"playerTeamMode": "party",
	"lootTable": "Urie Prairie Bandits",
	"winCondition": { "type": "rout" },
	"teams": {
		"enemy team": {
			"Bandits": {
				"Urie Pistolero": {
					"positions": [1, 2]
				},
				"Urie Guard": {
					"positions": [3]
				}
			}
		}
	}
}
