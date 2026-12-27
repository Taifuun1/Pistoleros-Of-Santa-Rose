extends Node


var data = {
	"actorName": "Cassidy Bulldozer (grizzled)",
	"hp": 24,
	"walkingSpeed": 75,
	"runningSpeed": 25,
	"stats": {
		"sixShootin": 1,
		"highTailin": 3,
		"taffyin": 2,
		"damage": {
			"lead": {
				"revolver": 1,
				"rifle": 1,
				"shotgun": 1
			},
			"explosive": {
				"gunpowder": 1,
				"liquid": 1,
				"shrapnel": 1
			}
		},
		"defense": { "style": 0, "sand": 8 },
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
		"definitionId": "winchester_wild_west",
		"baseDamage": 3
	}
}
