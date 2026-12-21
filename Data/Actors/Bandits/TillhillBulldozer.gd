extends Node


# Tillhill Marsh bandit: the Bottle Courage Bulldozer tank of the marsh
# crew. Holds the causeway at the front and buffs itself; the authored rifle
# loadout decides the carried weapon.
var data = {
	"actorName": "Tillhill Bulldozer",
	"hp": 16,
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
		"defense": { "style": 0, "sand": 5 },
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
	"items": ["Paregoric"],
	"magazine": [0, 2, 0, -1],
	"weapon": {
		"type": "lead",
		"weapon": "rifle",
		"definitionId": "winchester_wild_west",
		"baseDamage": 3
	}
}