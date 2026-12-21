extends Node


# Oakley Peak regular encounter: a waylay where the ridge guard anchors the
# back column behind two Pistoleros. Aiyana and Gwyneth use live Party data when
# recruited, otherwise their authored Data/Actors files.
var data = {
	"name": "Oakley Peak Waylay",
	"kind": "dustup",
	"flavor": "Hold-up",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"lootTable": "Oakley Peak Bandits",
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
				"Oakley Pistolero": {
					"positions": [1, 2]
				},
				"Oakley Guard": {
					"positions": [3]
				}
			}
		}
	}
}