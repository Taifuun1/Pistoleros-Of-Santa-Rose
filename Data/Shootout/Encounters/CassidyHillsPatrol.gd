extends Node


# Cassidy Hills regular encounter: a claim-jumping patrol on the
# switchbacks above Twin Creek. Same rout win condition and shared background
# as the other Zone encounters, so the newspaper projection matches real
# content.
var data = {
	"name": "Cassidy Hills Patrol",
	"kind": "dustup",
	"flair": "Scuffle",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"playerTeamMode": "party",
	"lootTable": "Cassidy Hills Bandits",
	"winCondition": { "type": "rout" },
	"teams": {
		"enemy team": {
			"Bandits": {
				"Cassidy Hills Pistolero": {
					"positions": [1, 2, 3]
				}
			}
		}
	}
}
