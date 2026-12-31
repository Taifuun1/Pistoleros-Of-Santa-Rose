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
				"Kipley Wilds Pistolero (leadslinger)": {"positions": [2]},
				"Kipley Wilds Pistolero": {"positions": [1, 4]},
				"Kipley Wilds Bobtail Guard": {"positions": [3]}
			}
		}
	}
}
