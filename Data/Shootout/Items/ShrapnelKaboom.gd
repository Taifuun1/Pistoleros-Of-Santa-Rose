extends Node


var data = {
	"name": "ShrapnelKaboom",
	"description": "Rake the back three enemy columns with shrapnel and inflict Bleed.",
	"baseAmount": 0,
	"damageType": "explosive.shrapnel",
	"side": "enemy",
	"positions": {
		"type": "multi",
		"targets": {
			"columns": [2, 3, 4]
		}
	},
	"effects": [
		{ "op": "apply_effect", "effect": "bleed", "amount": 2 }
	],
	"animations": [
		{ "target": "actingActor", "animation": "Throw" }
	]
}
