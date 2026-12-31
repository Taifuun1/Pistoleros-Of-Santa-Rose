extends Node


# Tillhill Marsh regular encounter: a waylay where the Tillhill Marsh guard anchors the
# back column behind two Pistoleros. Aiyana and Gwyneth use live Party data when
# recruited, otherwise their authored Data/Actors files.
var data = {
	"name": "Tillhill Marsh Waylay",
	"kind": "dustup",
	"flair": "Hold-up",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"playerTeamMode": "party",
	"lootTable": "Tillhill Marsh Bandits",
	"winCondition": { "type": "rout" },
	"teams": {
		"enemy team": {
			"Bandits": {
				"Tillhill Pistolero": {
					"positions": [1, 2]
				},
				"Tillhill Guard": {
					"positions": [3]
				}
			}
		}
	}
}
