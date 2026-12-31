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
				"Kipley Wilds Whiskey Bulldozer": {"positions": [1]},
				"Kipley Wilds Line Rider": {"positions": [2, 4]},
				"Kipley Wilds Bobtail Guard": {"positions": [3]}
			}
		}
	}
}
