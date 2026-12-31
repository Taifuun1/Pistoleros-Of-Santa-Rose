extends Node


# Cassidy Hills showdown: the hill crew's core — tank, rider and
# support — against three Pistoleros of Santa Rose. The support and tank
# archetypes play their per-family weights in a real fight.
var data = {
	"name": "Cassidy Hills Standoff",
	"kind": "showdown",
	"flair": "Gunfight",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"playerTeamMode": "party",
	"lootTable": "Cassidy Hills Bandits",
	"winCondition": { "type": "rout" },
	"teams": {
		"enemy team": {
			"Bandits": {
				"Cassidy Bulldozer": {
					"positions": [1]
				},
				"Cassidy Line Rider": {
					"positions": [2]
				},
				"Cassidy Whisperer": {
					"positions": [3]
				}
			}
		}
	}
}
