extends Node


# Main party member: the gang's guard.
var data = {
	"actorName": "Morrison Branson",
	"hp": 11,
	"walkingSpeed": 75,
	"runningSpeed": 25,
	"stats": {
		"sixShootin": 2,
		"highTailin": 4,
		"taffyin": 2,
		"damage": {
			"explosive": {
				"gunpowder": 1,
				"liquid": 1,
				"shrapnel": 1
			}
		},
		"defense": { "style": 1, "sand": 2 },
		"resistances": { "bleed": 0.0, "poison": 0.0 }
	},
	"rodeo": "camp caretaker",
	"characterClass": "Bobtail Guard",
	"moves": ["Venom Shot", "Mark Target", "Hold Steady"],
	"items": ["Paregoric"],
	"magazine": [0, 1, 0, 1],
	"weapon": {
		"type": "lead",
		"weapon": "rifle",
		"definitionId": "repeating_carbine",
		"baseDamage": 8
	}
}
