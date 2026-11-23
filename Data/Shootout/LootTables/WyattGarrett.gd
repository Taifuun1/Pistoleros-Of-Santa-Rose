extends Node


# Boss loot table (commit 21) for the sheriff's Showdown. Values are balance
# placeholders like the other tables: better money and two rolls, plus the
# mining resource the boss carries out of the hills.
var data = {
	"name": "Wyatt Garrett",
	"band": "early",
	"money": { "min": 40, "max": 80, "chance": 1.0 },
	"rolls": 2,
	"entries": [
		{ "kind": "consumable", "definitionId": "paregoric", "weight": 2 },
		{ "kind": "weapon", "rarity": ["common"], "weight": 2 },
		{ "kind": "equipment", "rarity": ["common"], "weight": 1 },
		{ "kind": "resources", "definitionId": "gold_nugget", "amount": 2, "weight": 1 },
	]
}
