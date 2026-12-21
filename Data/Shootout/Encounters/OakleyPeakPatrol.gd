extends Node


# Oakley Peak regular encounter: a mountain patrol working the snowline
# road. Same rout win condition and shared background as the other Zone
# encounters, so the newspaper projection matches real content.
var data = {
	"name": "Oakley Peak Patrol",
	"kind": "dustup",
	"flavor": "Scuffle",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"lootTable": "Oakley Peak Bandits",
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
				"Oakley Pistolero": {
					"positions": [1, 2, 3]
				}
			}
		}
	}
}