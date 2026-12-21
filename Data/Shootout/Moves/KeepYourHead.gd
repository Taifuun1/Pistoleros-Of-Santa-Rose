extends Node


var data = {
	"name": "Keep Your Head",
	"description": "Draw fire behind cover: while taunting, shrug off part of each hit and recover a little HP every Turn",
	"category": "duck",
	"side": "player",
	"positions": {
		"type": "single",
		"actorUser": [1, 2, 3, 4],
		"targets": {
			"columns": [1, 2, 3, 4]
		}
	},
	"effects": [
		{ "op": "apply_effect", "effect": "taunt", "rounds": 2, "damageTakenReduction": 25, "mxHpHealPerTurn": 1 }
	]
}