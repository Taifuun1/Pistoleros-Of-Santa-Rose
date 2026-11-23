extends Node


# Cassidy Hills regular encounter (commit 20): a claim-jumping patrol on the
# switchbacks above Twin Creek. Same rout win condition and shared background
# as the other Zone encounters, so the newspaper projection matches real
# content.
var data = {
	"name": "Cassidy Hills Patrol",
	"kind": "dustup",
	"flavor": "Scuffle",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"lootTable": "Cassidy Hills Bandits",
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
				"Cassidy Pistolero": {
					"positions": [1, 2, 3]
				}
			}
		}
	}
}
