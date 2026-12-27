extends Node

var data = {
	"name": "Kipley Wilds Outlaw",
	"kind": "showdown",
	"flair": "Gunfight",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"playerTeamMode": "party",
	"lootTable": "Kipley Wilds weapon or equipment",
	"winCondition": {"type": "rout"},
	"teams":
	{
		"enemy team":
		{
			"Bandits":
			{
				"Kipley Whiskey Bulldozer": {"positions": [1]},
				"Kipley Line Rider": {"positions": [2, 4]},
				"Kipley Bobtail Guard": {"positions": [3]}
			}
		}
	}
}
