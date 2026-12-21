extends Node


# Urie Prairie regular encounter: a waylay where the prairie guard anchors the
# back column behind two Pistoleros. Aiyana and Gwyneth use live Party data when
# recruited, otherwise their authored Data/Actors files.
var data = {
	"name": "Urie Prairie Waylay",
	"kind": "dustup",
	"flavor": "Hold-up",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"lootTable": "Urie Prairie Bandits",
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