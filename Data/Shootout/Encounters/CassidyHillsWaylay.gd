extends Node


# Cassidy Hills regular encounter (commit 20): a waylay where the hill guard
# anchors the back column behind two Pistoleros. Aiyana and Gwyneth fight from
# their authored Data/Actors files (the live Party still only carries Walker
# Langley).
var data = {
	"name": "Cassidy Hills Waylay",
	"kind": "dustup",
	"flavor": "Hold-up",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"lootTable": "Cassidy Hills Bandits",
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
				"Cassidy Pistolero": {
					"positions": [1, 2]
				},
				"Cassidy Guard": {
					"positions": [3]
				}
			}
		}
	}
}
