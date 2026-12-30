extends Node


# Gunslinger, "Attack and self cylinder increase" (Docs/Combat.md classes): a
# fanning attack that fires the weapon and loads the shooter's own Cylinder one
# Chamber heavier. The `target: "self"` effect lands on the acting actor while
# the damage lands on the selected target.
var data = {
	"name": "Fan the Hammer",
	"description": "Fire wild and load your own Cylinder a Chamber heavier",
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
		{ "op": "modify_cylinder", "chambers": "all", "amount": 1, "target": "self" }
	],
	"animations": [
		{
			"target": "actingActor",
			"animation": "Shoot"
		}
	]
}
