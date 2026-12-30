extends Node


var data = {
	"name": "Lasso",
	"description": "Snare a target in the first three enemy columns with a weapon attack.",
	"category": "attack_ability",
	"damageScaling": 1.0,
	"side": "enemy",
	"positions": {
		"type": "single",
		"actorUser": [1, 2, 3, 4],
		"targets": {
			"columns": [1, 2, 3]
		}
	},
	"effects": [],
	"animations": [
		{ "target": "actingActor", "animation": "Shoot Revolver" }
	]
}
