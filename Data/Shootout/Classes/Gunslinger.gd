extends Node


# Gunslinger (Docs/Combat.md classes): damage class. Magazine/moves/beltSpace
# are balance placeholders. Every supported ability line is an executable
# `moves` grant: the fanning attack loads its own Cylinder, the raking attack
# leaves bleeding, Dead Eye raises lead damage and Shake It Off stops bleeding.
var data = {
	"name": "Gunslinger",
	"magazine": [1, 0, 1, -1],
	"moves": [
		"Sharp Shot",
		"Hold Steady",
		"Duck Down",
		"Fan the Hammer",
		"Grazing Shot",
		"Dead Eye",
		"Shake It Off"
	],
	"futureAbilities": [],
	"beltSpace": 1,
	"defense": { "sand": 1 },
	"explosiveBase": 0,
	# Authored Jammed payload (Docs/System Design/Shootout/Cylinders.md): a
	# jammed attack spends the Move and applies this to the acting actor.
	"jammed": {
		"target": "self",
		"effects": [
			{ "op": "apply_effect", "effect": "decrease", "amount": 1, "turns": 1 }
		]
	}
}
