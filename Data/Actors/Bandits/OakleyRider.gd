extends Node


# Oakley Peak bandit: the anti-Sand rider. Hits hard from the mid columns,
# keeps its own shots piercing and patrols the mountain switchbacks.
var data = {
	"actorName": "Oakley Rider",
	"hp": 11,
	"walkingSpeed": 75,
	"runningSpeed": 25,
	"stats": {
		"sixShootin": 2,
		"highTailin": 6,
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
		"defense": { "style": 1, "sand": 1 },
		"resistances": { "bleed": 0.0, "poison": 0.0 }
	},
	"rodeo": null,
	"ai": {
		"archetype": "damage",
		"pickFromTop": 2,
		"weights": { "offense": 1.0, "support": 0.4, "defense": 0.4, "reposition": 0.8 },
		"preferredColumns": [2, 3],
	},
	"characterClass": "Line Rider",
	"moves": ["Sharp Shot", "Sharpened Spurs", "Poison Cleanse"],
	"items": ["Paregoric", "SmellingSalts"],
	"magazine": [1, 1, -1, 0],
	"weapon": {
		"type": "lead",
		"weapon": "rifle",
		"definitionId": "winchester_hotchkiss",
		"baseDamage": 3
	}
}