extends Node


# Cassidy Hills bandit grunt: a claim-jumping revolver
# Gunslinger that works the hills above Twin Creek. Animations resolve through
# the registry (Docs/System Design/Actor Animations.md).
var data = {
	"actorName": "Cassidy Pistolero",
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
