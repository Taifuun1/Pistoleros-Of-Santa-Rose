extends Node


var data = {
	"actorName": "Kipley Wilds Whiskey Bulldozer (weathered)",
	"hp": 22,
	"walkingSpeed": 75,
	"runningSpeed": 25,
	"stats": {
		"sixShootin": 1,
		"highTailin": 2,
		"taffyin": 2,
		"damage": {
			"explosive": {
				"gunpowder": 1,
				"liquid": 1,
				"shrapnel": 1
			}
		},
		 "defense": { "style": 0, "sand": 2 },
		"resistances": { "bleed": 0.0, "poison": 0.0 }
	},
	"rodeo": null,
	"ai": {
		"archetype": "tank",
		"pickFromTop": 2,
		"weights": { "offense": 0.5, "support": 0.6, "defense": 1.2, "reposition": 0.4 },
		"preferredColumns": [1],
	},
	"characterClass": "Bottle Courage Bulldozer",
	"moves": ["Sharp Shot", "Bottle Up", "Cylinder Boost", "Duck Down"],
	"items": [],
	"magazine": [1, 2, 0, -1],
	"weapon": {
		"type": "lead",
		"weapon": "rifle",
		"definitionId": "sharps_1874",
		"baseDamage": 9
	}
}
