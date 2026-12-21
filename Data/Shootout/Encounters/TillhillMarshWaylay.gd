extends Node


# Tillhill Marsh regular encounter: a waylay where the marsh guard anchors the
# back column behind two Pistoleros. Aiyana and Gwyneth use live Party data when
# recruited, otherwise their authored Data/Actors files.
var data = {
	"name": "Tillhill Marsh Waylay",
	"kind": "dustup",
	"flavor": "Hold-up",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"lootTable": "Tillhill Marsh Bandits",
	"winCondition": { "type": "rout" },
	"teams": {
		"player team": {
			"Named People": {
				"Walker Langley": {
					"positions": [1]
				},
				"Aiyana": {
					"positions": [2]
				},
				"Gwyneth Remington": {
					"positions": [3]
				}
			}
		},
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