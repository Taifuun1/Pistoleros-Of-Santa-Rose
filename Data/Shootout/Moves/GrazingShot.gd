extends Node


# Gunslinger, "Attack and bleed affliction" (Docs/Combat.md classes): a raking
# attack that leaves a bleeding wound on the target. On-hit effects resolve
# through the shared effects pipeline (Docs/System Design/Shootout/Effects.md).
var data = {
	"name": "Grazing Shot",
	"description": "Rake a wound open that keeps bleeding",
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
	"effects": [
		{ "op": "apply_effect", "effect": "bleed", "amount": 2 }
	],
	"animations": [
		{
			"target": "actingActor",
			"animation": "Shoot"
		}
	]
}
