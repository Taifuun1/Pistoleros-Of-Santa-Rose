extends Node


# Tillhill Marsh bandit grunt: a causeway revolver Gunslinger working the
# foggy marsh roads. Animations resolve through the shared registry.
var data = {
	"actorName": "Tillhill Pistolero",
	"hp": 12,
	"walkingSpeed": 75,
	"runningSpeed": 25,
	"stats": {
		"sixShootin": 2,
		"highTailin": 5,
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
	"moves": ["Sharp Shot", "Duck Down"],
	"items": ["Paregoric", "NettlePouch"],
	"magazine": [1, 0, 1],
	"weapon": {
		"type": "lead",
		"weapon": "revolver",
		"definitionId": "pepper_box",
		"baseDamage": 3
	}
}