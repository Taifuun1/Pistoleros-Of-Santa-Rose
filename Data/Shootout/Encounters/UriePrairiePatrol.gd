extends Node


# Urie Prairie regular encounter: a dust-road patrol working the open flats.
# Same rout win condition and shared background as the other Zone encounters,
# so the newspaper projection matches real content.
var data = {
	"name": "Urie Prairie Patrol",
	"kind": "dustup",
	"flair": "Scuffle",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"playerTeamMode": "party",
	"lootTable": "Urie Prairie Bandits",
	"winCondition": { "type": "rout" },
	"teams": {
		"enemy team": {
			"Bandits": {
				"Urie Pistolero": {
					"positions": [1, 2, 3]
				}
			}
		}
	}
}