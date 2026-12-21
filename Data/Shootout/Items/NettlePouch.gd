extends Node


var data = {
	"name": "NettlePouch",
	"baseAmount": 0,
	"side": "enemy",
	"positions": {
		"type": "single",
		"targets": {
			"columns": [1, 2, 3, 4]
		}
	},
	"effects": [
		{ "op": "apply_effect", "effect": "poison", "amount": 1, "rounds": 3 },
		{ "op": "apply_effect", "effect": "bleed", "amount": 1 }
	]
}