extends Node


# Bottle Courage Bulldozer, "Disrupt second and third position positioning"
# (Docs/Combat.md classes): lowers a shoulder and drives the middle of the line
# back. Works from the front column only, like the class table.
var data = {
	"name": "Shoulder Charge",
	"description": "Lower a shoulder and drive the middle of the line back",
	"category": "ability",
	"side": "enemy",
	"positions": {
		"type": "single",
		"actorUser": [1],
		"targets": {
			"columns": [2, 3]
		}
	},
	"effects": [
		{ "op": "disrupt_position", "direction": "backward", "amount": 1 }
	]
}
