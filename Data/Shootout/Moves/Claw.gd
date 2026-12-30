extends Node


# Animal melee attack (Docs/Combat.md); uses the "Melee" actor animation.
var data = {
	"name": "Claw",
	"category": "attack_ability",
	"damageScaling": 1.0,
	"side": "enemy",
	"positions": {
		"type": "single",
		"actorUser": [1, 2, 3, 4],
		"targets": {
			"columns": [1, 2, 3, 4]
		}
	},
	"animations": [
		{
			"target": "actingActor",
			"animation": "Melee"
		}
	]
}