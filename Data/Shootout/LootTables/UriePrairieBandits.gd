extends Node


# Loot table (Docs/System Design/Shootout/Rewards.md), keyed by enemy party:
# the Urie Prairie dust-road parties. Values are balance placeholders like the
# other early-band tables; the tiny gold nugget is the Urie Prairie trail resource.
var data = {
	"name": "Urie Prairie Bandits",
	"band": "early",
	"money": { "min": 5, "max": 12, "chance": 0.85 },
	"rolls": 1,
	"entries": [
		{ "kind": "consumable", "definitionId": "paregoric", "weight": 3 },
		{ "kind": "weapon", "rarity": ["common"], "weight": 1 },
		{ "kind": "equipment", "rarity": ["common"], "weight": 1 },
		{ "kind": "resources", "definitionId": "tiny_gold_nugget", "amount": 1, "weight": 1 },
	]
}
