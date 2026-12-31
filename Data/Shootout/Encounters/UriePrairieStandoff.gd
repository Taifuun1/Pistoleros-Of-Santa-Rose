extends Node


# Urie Prairie showdown: the Urie Prairie crew's core — tank, rider and support —
# against three Pistoleros of Santa Rose. The support and tank archetypes play
# their per-family weights in a real fight.
var data = {
	"name": "Urie Prairie Standoff",
	"kind": "showdown",
	"flair": "Gunfight",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"playerTeamMode": "party",
	"lootTable": "Urie Prairie Bandits",
	"winCondition": { "type": "rout" },
	"teams": {
		"enemy team": {
			"Bandits": {
				"Urie Bulldozer": {
					"positions": [1]
				},
				"Urie Rider": {
					"positions": [2]
				},
				"Urie Whisperer": {
					"positions": [3]
				}
			}
		}
	}
}
