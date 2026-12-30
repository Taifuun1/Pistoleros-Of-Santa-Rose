extends Node


var data = {
	"name": "GunpowderStick",
	"description": "Blast every enemy with a thrown explosive that punches through 2 defense.",
	"baseAmount": 4,
	"damageType": "explosive.gunpowder",
	"damagePiercing": 2,
	"side": "enemy",
	"positions": {
		"type": "multi",
		"targets": {
			"columns": [1, 2, 3, 4]
		}
	},
	"effects": [],
	"animations": [
		{ "target": "actingActor", "animation": "Throw" }
	]
}
