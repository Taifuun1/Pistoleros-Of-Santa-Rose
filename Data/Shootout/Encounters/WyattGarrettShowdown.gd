extends Node


# First authored boss Showdown: the sheriff and his deputy against
# three Pistoleros of Santa Rose. The fight is not a rout — Wyatt breaks off at
# half HP and is still standing when the party takes the field, so the deputy
# can be left alive on the winning side.
var data = {
	"name": "The Sheriff's Reckoning",
	"kind": "showdown",
	"flair": "High Noon",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"playerTeamMode": "party",
	"lootTable": "Wyatt Garrett",
	"winCondition": { "type": "hp_below", "actorName": "Wyatt Garrett", "fraction": 0.5 },
	"teams": {
		"enemy team": {
			"Named People": {
				"Wyatt Garrett": {
					"positions": [1]
				},
				"Deputy": {
					"positions": [3]
				}
			}
		}
	}
}
