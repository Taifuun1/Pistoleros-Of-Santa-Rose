extends Node


# Main party member: the gang's tank.
var data = {
	"actorName": "Manuel Cárdenas",
	"hp": 13,
	"walkingSpeed": 75,
	"runningSpeed": 25,
	"stats": {
		"sixShootin": 1,
		"highTailin": 3,
		"taffyin": 3,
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
	"rodeo": "camarader\u00eda",
	"characterClass": "Bottle Courage Bulldozer",
	"moves": ["Sharp Shot", "Bottle Up", "Duck Down"],
	"items": ["Paregoric"],
	"magazine": [0, 2, 0, -1],
	"weapon": {
		"type": "lead",
		"weapon": "revolver",
		"definitionId": "colt_walker",
		"baseDamage": 8
	}
}
