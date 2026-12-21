extends Node


var data = {
	"name": "Laudanum",
	"baseAmount": 0,
	"side": "player",
	"positions": {
		"type": "single",
		"targets": {
			"columns": [1, 2, 3, 4]
		}
	},
	"effects": [
		{ "op": "apply_effect", "effect": "heal_over_time", "amount": 2, "turns": 3 }
	]
}