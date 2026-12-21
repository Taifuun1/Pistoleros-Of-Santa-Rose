extends Node


# The Snakeflats Sheriff: the lawman who confronts the gang outside the bank and
# leads the escape Shootout. A revolver Gunslinger with a small supporting posse.
var data = {
	"actorName": "Snakeflats Sheriff",
	"hp": 18,
	"walkingSpeed": 75,
	"runningSpeed": 25,
	"stats": {
		"sixShootin": 3,
		"highTailin": 4,
		"taffyin": 3,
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
		"defense": { "style": 2, "sand": 2 },
		"resistances": { "bleed": 0.0, "poison": 0.0 }
	},
	"rodeo": null,
	"ai": {
		"archetype": "damage",
		"pickFromTop": 2,
		"weights": { "offense": 1.0, "support": 0.4, "defense": 0.6, "reposition": 0.5 },
	},
	"characterClass": "Gunslinger",
	"moves": ["Sharp Shot", "Hold Steady", "Duck Down"],
	"items": ["Paregoric"],
	"magazine": [1, 0, 2],
	"weapon": {
		"type": "lead",
		"weapon": "revolver",
		"definitionId": "remington_army",
		"baseDamage": 3
	}
}
