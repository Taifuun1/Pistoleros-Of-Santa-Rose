extends Node


# Bottle Courage Bulldozer (Docs/Combat.md classes): tank. Defense/cylinder,
# taunting (the authored Duck Down) and the middle-column disruption are all
# executable. `positionImmune` is the class's "Position can't be disrupted"
# trait, read by the effect manager when a shove lands.
var data = {
	"name": "Bottle Courage Bulldozer",
	"magazine": [0, 2, 0, -1],
	"moves": [
		"Bottle Up",
		"Cylinder Boost",
		"Duck Down",
		"Shoulder Charge"
	],
	"futureAbilities": [],
	"beltSpace": 1,
	"defense": { "sand": 4 },
	"explosiveBase": 0,
	"positionImmune": true,
	"jammed": {
		"target": "self",
		"effects": [
			{ "op": "apply_effect", "effect": "decrease", "amount": 1, "turns": 1 }
		]
	}
}
