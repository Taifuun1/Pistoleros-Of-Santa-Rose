extends Node


# Line Rider, "Disrupt first and second position positioning" (Docs/Combat.md
# classes): hooks a front-liner and drags them out of their firing column. The
# shove reuses the occupancy-aware movement and respects position immunity.
var data = {
	"name": "Lasso Yank",
	"description": "Hook a front-liner and drag them out of position",
	"category": "ability",
	"side": "enemy",
	"positions": {
		"type": "single",
		"actorUser": [2, 3],
		"targets": {
			"columns": [1, 2]
		}
	},
	"effects": [
		{ "op": "disrupt_position", "direction": "backward", "amount": 1 }
	]
}
