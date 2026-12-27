extends Node


# Oakley Peak showdown: the mountain crew's core — tank, rider and support —
# against three Pistoleros of Santa Rose. The support and tank archetypes play
# their per-family weights in a real fight.
var data = {
	"name": "Oakley Peak Standoff",
	"kind": "showdown",
	"flair": "Gunfight",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"playerTeamMode": "party",
	"lootTable": "Oakley Peak Bandits",
	"winCondition": { "type": "rout" },
	"teams": {
		"enemy team": {
			"Bandits": {
				"Oakley Bulldozer": {
					"positions": [1]
				},
				"Oakley Rider": {
					"positions": [2]
				},
				"Oakley Whisperer": {
					"positions": [3]
				}
			}
		}
	}
}
