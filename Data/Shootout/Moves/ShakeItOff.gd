extends Node


# Gunslinger, "Self-cleanse bleed" (Docs/Combat.md classes): stops bleeding
# through the shared cleanse path. Two stacks cover a typical Grazing Shot or
# Open Vein wound.
var data = {
	"name": "Shake It Off",
	"description": "Tear the wound shut and stop the bleeding",
	"category": "ability",
	"side": "player",
	"positions": {
		"type": "single",
		"actorUser": [1, 2, 3, 4],
		"targets": {
			"columns": [1, 2, 3, 4]
		}
	},
	"effects": [
		{ "op": "cleanse_effect", "effect": "bleed", "amount": 2 }
	]
}
