extends Node


# Urie Prairie regular encounter: a dust-road patrol working the open flats.
# Same rout win condition and shared background as the other Zone encounters,
# so the newspaper projection matches real content.
var data = {
	"name": "Urie Prairie Patrol",
	"kind": "dustup",
	"flavor": "Scuffle",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"lootTable": "Urie Prairie Bandits",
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
				"Urie Pistolero": {
					"positions": [1, 2, 3]
				}
			}
		}
	}
}