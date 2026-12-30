extends Node


var data = {
	"name": "LiquidSkullBottle",
	"description": "Shatter a poisoned bottle over the first three enemy columns.",
	"baseAmount": 0,
	"damageType": "explosive.liquid",
	"side": "enemy",
	"positions": {
		"type": "multi",
		"targets": {
			"columns": [1, 2, 3]
		}
	},
	"effects": [
		{ "op": "apply_effect", "effect": "poison", "amount": 1, "rounds": 3 }
	],
	"animations": [
		{ "target": "actingActor", "animation": "Throw" }
	]
}
