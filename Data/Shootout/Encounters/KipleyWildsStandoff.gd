extends Node


# Kipley Wilds showdown: the bandit crew's core — tank,
# support and rider — against three Pistoleros of Santa Rose. The support and
# tank archetypes play their authored per-family weights in a real fight.
var data = {
	"name": "Kipley Wilds Standoff",
	"kind": "showdown",
	"flair": "Gunfight",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"playerTeamMode": "party",
	"lootTable": "Bandits",
	"winCondition": { "type": "rout" },
	"teams": {
		"enemy team": {
			"Bandits": {
				"Kipley Wilds Whiskey Bulldozer": {
					"positions": [1]
				},
				"Kipley Wilds Line Rider": {
					"positions": [2]
				},
				"Kipley Wilds Dust Whisperer": {
					"positions": [3]
				}
			}
		}
	}
}
