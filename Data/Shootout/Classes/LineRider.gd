extends Node


# Line Rider (Docs/Combat.md classes): anti-Sand rider. Poison cleanse, the
# self piercing buff and the front-column disruption are all executable.
var data = {
	"name": "Line Rider",
	"magazine": [1, 1, -1, 0],
	"moves": [
		"Poison Cleanse",
		"Sharpened Spurs",
		"Lasso Yank"
	],
	"futureAbilities": [],
	"beltSpace": 2,
	"defense": { "sand": 1 },
	"explosiveBase": 0,
	"jammed": {
		"target": "self",
		"effects": [
			{ "op": "apply_effect", "effect": "decrease", "amount": 1, "turns": 1 }
		]
	}
}
