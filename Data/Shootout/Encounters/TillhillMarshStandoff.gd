extends Node


# Tillhill Marsh showdown: the Tillhill Marsh crew's core — tank, rider and support —
# against three Pistoleros of Santa Rose. The support and tank archetypes play
# their per-family weights in a real fight.
var data = {
	"name": "Tillhill Marsh Standoff",
	"kind": "showdown",
	"flair": "Gunfight",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"playerTeamMode": "party",
	"lootTable": "Tillhill Marsh Bandits",
	"winCondition": { "type": "rout" },
	"teams": {
		"enemy team": {
			"Bandits": {
				"Tillhill Bulldozer": {
					"positions": [1]
				},
				"Tillhill Rider": {
					"positions": [2]
				},
				"Tillhill Whisperer": {
					"positions": [3]
				}
			}
		}
	}
}
