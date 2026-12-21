extends Node


# Wyatt Garrett, the sheriff and the first authored boss: a
# high-HP revolver Gunslinger with a unique Rodeo and a priority script. His
# animations resolve through the registry; the encounter authors the non-rout
# win condition (he breaks off the fight at half HP).
var data = {
	"actorName": "Wyatt Garrett",
	"hp": 48,
	"walkingSpeed": 75,
	"runningSpeed": 25,
	"stats": {
		"sixShootin": 4,
		"highTailin": 6,
		"taffyin": 4,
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
		"defense": { "style": 3, "sand": 3 },
		"resistances": { "bleed": 0.0, "poison": 0.0 }
	},
	"rodeo": "iron nerve",
	"ai": {
		"archetype": "damage",
		"pickFromTop": 1,
		"weights": { "offense": 1.2, "support": 0.4, "defense": 0.6, "reposition": 0.4 },
		"script": "WyattGarrett",
	},
	"characterClass": "Gunslinger",
	"moves": ["Sharp Shot", "Hold Steady", "Duck Down"],
	"items": ["Paregoric"],
	"magazine": [1, 0, 2],
	"weapon": {
		"type": "lead",
		"weapon": "revolver",
		"definitionId": "colt_single_action_army",
		"baseDamage": 4
	}
}
