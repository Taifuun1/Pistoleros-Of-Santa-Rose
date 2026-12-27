extends Node

var data = {
	"name": "Kipley Wilds Ambush Location",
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
				"Kipley Pistolero Lead Slinger": {"positions": [2]},
				"Kipley Pistolero": {"positions": [1, 4]},
				"Kipley Bobtail Guard": {"positions": [3]}
			}
		}
	}
}
