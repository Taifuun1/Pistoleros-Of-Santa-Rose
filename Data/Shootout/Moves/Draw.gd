extends Node


# Pistolero enemy Move (Docs/Combat.md); scales with the shooter's Six Shootin'.
var data = {
	"name": "Draw",
	"description": "Draw and shoot",
	"category": "attack_ability",
	"baseAmount": 5,
	"statScaling": 0.25,
	"scalingStat": "sixShootin",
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
			"animation": "Shoot"
		}
	]
}