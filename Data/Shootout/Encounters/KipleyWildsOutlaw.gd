extends Node

var data = {
	"name": "Kipley Wilds Outlaw",
	"kind": "showdown",
	"flair": "Gunfight",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"playerTeamMode": "party",
	"lootTable": "KipleyWildsOutlawCamp",
	"winCondition": {"type": "rout"},
	"teams":
	{
		"enemy team":
		{
			"Bandits":
			{
				"Whiskey Bulldozer": {"positions": [1]},
				"Line Rider": {"positions": [2, 4]},
				"Bobtail Guard": {"positions": [3]}
			}
		}
	}
}
