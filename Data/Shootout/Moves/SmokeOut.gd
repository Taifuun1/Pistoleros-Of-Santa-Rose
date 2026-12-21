extends Node


var data = {
	"name": "Smoke Out",
	"description": "Fan a cloud of biting smoke: silence an enemy's Abilities for two Turns",
	"category": "ability",
	"side": "enemy",
	"positions": {
		"type": "single",
		"actorUser": [1, 2, 3, 4],
		"targets": {
			"columns": [1, 2, 3, 4]
		}
	},
	"effects": [
		{ "op": "apply_effect", "effect": "silence", "turns": 2 }
	]
}