extends Node


var data = {
	"name": "SmellingSalts",
	"baseAmount": 0,
	"side": "player",
	"positions": {
		"type": "single",
		"targets": {
			"columns": [1, 2, 3, 4]
		}
	},
	"effects": [
		{ "op": "cleanse_effect", "effect": "bleed", "amount": 4 },
		{ "op": "cleanse_effect", "effect": "poison", "amount": 2 }
	]
}