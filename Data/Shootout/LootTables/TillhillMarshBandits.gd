extends Node


# Loot table (Docs/System Design/Shootout/Rewards.md), keyed by enemy party:
# the Tillhill Marsh causeway parties. Values are balance placeholders like the
# other early-band tables; emerald is the Tillhill Marsh treasure resource.
var data = {
	"name": "Tillhill Marsh Bandits",
	"band": "early",
	"money": { "min": 5, "max": 12, "chance": 0.85 },
	"rolls": 1,
	"entries": [
		{ "kind": "consumable", "definitionId": "paregoric", "weight": 3 },
		{ "kind": "weapon", "rarity": ["common"], "weight": 1 },
		{ "kind": "equipment", "rarity": ["common"], "weight": 1 },
		{ "kind": "resources", "definitionId": "emerald", "amount": 1, "weight": 1 },
	]
}
