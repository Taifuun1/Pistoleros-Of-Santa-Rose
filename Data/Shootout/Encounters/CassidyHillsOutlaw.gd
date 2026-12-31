extends Node

var data = {
	"name": "Cassidy Hills Outlaw",
	"kind": "showdown",
	"flair": "Gunfight",
	"background": "res://Assets/Shootout Backgrounds/GrassLandsShootoutBackground.png",
	"playerTeamMode": "party",
	"lootTable": "Cassidy Hills weapon or equipment",
	"winCondition": {"type": "rout"},
	"teams":
	{
		"enemy team":
		{
			"Bandits":
			{
				"Cassidy Hills Bulldozer (weathered)": {"positions": [1]},
				"Cassidy Hills Line Rider": {"positions": [2, 4]},
				"Cassidy Hills Bobtail Guard": {"positions": [3]}
			}
		}
	}
}
