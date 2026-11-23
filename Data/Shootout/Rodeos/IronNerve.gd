extends Node


# Wyatt Garrett's unique Rodeo (commit 21): once per fight, when bloodied he
# plants his feet and holds +2 Sand for the rest of the Shootout. The stat is
# read through the shared Rodeo modifier pipeline, so it stacks with effects.
var data = {
	"name": "Iron Nerve",
	"description": "Once per fight, when wounded, plant your feet: +2 Sand for the rest of the fight",
	"trigger": "turn_end",
	"conditions": {
		"target": "self",
		"hpBelow": 0.75,
		"oncePerFight": true
	},
	"effects": [
		{ "op": "modify_stat", "stat": "sand", "amount": 2, "duration": "fight" }
	],
	"scaling": {}
}
