extends Node


# Federal deputy backing the sheriff in the first boss Showdown:
# a rifle Bobtail Guard. Reuses the authored Kipley Wilds guard sheets through
# the registry, so the fight needs no new art.
var data = {
	"actorName": "Deputy",
	"hp": 10,
	"walkingSpeed": 75,
	"runningSpeed": 25,
	"stats": {
		"sixShootin": 1,
		"highTailin": 4,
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
		"defense": { "style": 0, "sand": 3 },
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
		"definitionId": "winchester_37",
		"baseDamage": 3
	}
}
