extends Node


# Loot table (Docs/System Design/Shootout/Rewards.md), keyed by enemy party:
# the Cassidy Hills claim-jumper parties (commit 20). Values are balance
# placeholders like the other early-band tables; the gold nugget is the hills'
# mining-flavored resource drop.
var data = {
	"name": "Cassidy Hills Bandits",
	"band": "early",
	"money": { "min": 5, "max": 12, "chance": 0.85 },
	"rolls": 1,
	"entries": [
		{ "kind": "consumable", "definitionId": "paregoric", "weight": 3 },
		{ "kind": "weapon", "rarity": ["common"], "weight": 1 },
		{ "kind": "equipment", "rarity": ["common"], "weight": 1 },
		{ "kind": "resources", "definitionId": "gold_nugget", "amount": 1, "weight": 1 },
	]
}
