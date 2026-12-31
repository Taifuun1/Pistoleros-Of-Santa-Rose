extends Node


# Cassidy Hills bandit: the anti-Style rifle guard that holds the
# high ground over the silver claims. Afflicts from the back columns;
# animations resolve through the registry.
var data = {
	"actorName": "Cassidy Hills Bobtail Guard",
	"hp": 13,
	"walkingSpeed": 75,
	"runningSpeed": 25,
	"stats": {
		"sixShootin": 1,
		"highTailin": 4,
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
		"archetype": "support",
		"pickFromTop": 2,
		"weights": { "offense": 0.6, "support": 1.0, "defense": 0.8, "reposition": 0.5 },
		"preferredColumns": [3, 4],
	},
	"characterClass": "Bobtail Guard",
	"moves": ["Venom Shot", "Mark Target", "Cylinder Drop"],
	"items": ["Paregoric", "Laudanum"],
	"magazine": [0, 1, 0, 1],
	"weapon": {
		"type": "lead",
		"weapon": "rifle",
		"definitionId": "winchester_69",
		"baseDamage": 8
	}
}
