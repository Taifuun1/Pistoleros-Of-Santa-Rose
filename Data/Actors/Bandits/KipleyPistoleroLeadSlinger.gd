extends Node


var data = {
	"actorName": "Pistolero",
	"hp": 17,
	"walkingSpeed": 75,
	"runningSpeed": 25,
	"stats": {
		"sixShootin": 2,
		"highTailin": 4,
		"taffyin": 1,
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
		"defense": { "style": 1, "sand": 0 },
		"resistances": { "bleed": 0.0, "poison": 0.0 }
	},
	"rodeo": null,
	"ai": {
		"archetype": "damage",
		"pickFromTop": 3,
		"weights": { "offense": 1.0, "support": 0.2, "defense": 0.5, "reposition": 0.5 },
	},
	"characterClass": "Gunslinger",
	"moves": ["Sharp Shot", "Duck Down", "Draw"],
	"items": [],
	"magazine": [1, 2, 1],
	"weapon": {
		"type": "lead",
		"weapon": "revolver",
		"definitionId": "colt_paterson",
		"baseDamage": 6
	}
}
