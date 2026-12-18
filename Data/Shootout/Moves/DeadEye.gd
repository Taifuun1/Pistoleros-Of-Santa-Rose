extends Node


# Gunslinger, "Self-increase damage type" (Docs/Combat.md classes): steadies the
# shot so every lead weapon hits harder for a couple of Turns. The flat
# `damage.lead.*` paths are supported combat stat modifiers resolved through
# CombatStatRegistry and ShootoutEffectManager.
var data = {
	"name": "Dead Eye",
	"description": "Steady your aim so every lead shot hits harder",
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
		{ "op": "apply_effect", "effect": "stat_modifier", "stat": "damage.lead.revolver", "amount": 1, "turns": 2 },
		{ "op": "apply_effect", "effect": "stat_modifier", "stat": "damage.lead.rifle", "amount": 1, "turns": 2 },
		{ "op": "apply_effect", "effect": "stat_modifier", "stat": "damage.lead.shotgun", "amount": 1, "turns": 2 }
	]
}
