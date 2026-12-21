extends Node


# Texas Freedom, the ranch owner and the mini-boss of the Bank Robbery horsenapping
# beat. The objective is to survive 12 full rounds, so his job is steady pressure
# rather than a rout: a rifle Gunslinger with solid defense and no unique script.
var data = {
	"actorName": "Texas Freedom",
	"hp": 22,
	"walkingSpeed": 75,
	"runningSpeed": 25,
	"stats": {
		"sixShootin": 3,
		"highTailin": 5,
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
		"weights": { "offense": 1.0, "support": 0.3, "defense": 0.7, "reposition": 0.4 },
	},
	"characterClass": "Gunslinger",
	"moves": ["Sharp Shot", "Hold Steady", "Duck Down"],
	"items": ["Paregoric"],
	"magazine": [0, 1, 2],
	"weapon": {
		"type": "lead",
		"weapon": "rifle",
		"definitionId": "winchester_37",
		"baseDamage": 3
	}
}
