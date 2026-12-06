extends Node


# Texas Freedom ranch mini-boss (Bank Robbery, B3.7). The win condition is to
# survive 12 full rounds, so the fight ends by endurance rather than a rout and
# Texas Freedom can still be standing. Quest progression owns the payout, so the
# encounter itself produces no combat loot.
var data = {
	"name": "Texas Freedom Standoff",
	"kind": "dustup",
	"flavor": "Land Dispute",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"loot": false,
	"winCondition": { "type": "survive_rounds", "rounds": 12, "winner": "player team" },
	"teams": {
		"player team": {
			"Named People": {
				"Walker Langley": {
					"positions": [1]
				},
				"Gwyneth Remington": {
					"positions": [2]
				},
				"Aiyana": {
					"positions": [3]
				}
			}
		},
		"enemy team": {
			"Named People": {
				"Texas Freedom": {
					"positions": [2]
				}
			}
		}
	}
}
