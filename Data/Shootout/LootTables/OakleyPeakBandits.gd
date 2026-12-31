extends Node


# Loot table (Docs/System Design/Shootout/Rewards.md), keyed by enemy party:
# the Oakley Peak mountain parties. Values are balance placeholders like the
# other early-band tables; morganite is the peak's Oakley Peak-flavored resource.
var data = {
	"name": "Oakley Peak Bandits",
	"band": "early",
	"money": { "min": 5, "max": 12, "chance": 0.85 },
	"rolls": 1,
	"entries": [
		{ "kind": "consumable", "definitionId": "paregoric", "weight": 3 },
		{ "kind": "weapon", "rarity": ["common"], "weight": 1 },
		{ "kind": "equipment", "rarity": ["common"], "weight": 1 },
		{ "kind": "resources", "definitionId": "morganite", "amount": 1, "weight": 1 },
	]
}
