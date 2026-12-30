extends RefCounted

## Stackable item definitions shared by generation, loot and inventory.
## Design source: Docs/System Design/Journal/Inventory and Equipment.md

const SUPPORTED_ITEM_TYPES = ["consumable", "resources", "map"]

var definitions = {
	"paregoric": {
		"definitionId": "paregoric",
		"itemType": "consumable",
		"combatId": "Paregoric",
		"name": "Paregoric",
		"category": "supplies",
		"description": "Restores HP in a Shootout.",
		"stackLimit": 5,
		"droppable": true,
		"sprite": "res://Assets/Items/Paregoric.png",
	},
	"multi_heal": {
		"definitionId": "multi_heal",
		"itemType": "consumable",
		"combatId": "multiHeal",
		"name": "Doctor's Kit",
		"category": "supplies",
		"description": "Heals every living party member during a Shootout.",
		"stackLimit": 3,
		"droppable": true,
		"sprite": "",
	},
	"laudanum": {
		"definitionId": "laudanum",
		"itemType": "consumable",
		"combatId": "Laudanum",
		"name": "Laudanum",
		"category": "supplies",
		"description": "A steadying draught: restores a little HP each Turn for three Turns.",
		"stackLimit": 3,
		"droppable": true,
		"sprite": "",
	},
	"smelling_salts": {
		"definitionId": "smelling_salts",
		"itemType": "consumable",
		"combatId": "SmellingSalts",
		"name": "Smelling Salts",
		"category": "supplies",
		"description": "Sharp salts that clear bleeding and poison from an ally.",
		"stackLimit": 3,
		"droppable": true,
		"sprite": "",
	},
	"nettle_pouch": {
		"definitionId": "nettle_pouch",
		"itemType": "consumable",
		"combatId": "NettlePouch",
		"name": "Nettle Pouch",
		"category": "supplies",
		"description": "A thrown pouch of nettles and biting dust that poisons and bleeds an enemy.",
		"stackLimit": 3,
		"droppable": true,
		"sprite": "",
	},
	"gunpowder_stick": {
		"definitionId": "gunpowder_stick",
		"itemType": "consumable",
		"combatId": "GunpowderStick",
		"name": "Gunpowder Stick",
		"category": "supplies",
		"description": "Thrown explosive that damages every enemy and pierces 2 defense.",
		"stackLimit": 8,
		"droppable": true,
		"sprite": "",
	},
	"liquid_skull_bottle": {
		"definitionId": "liquid_skull_bottle",
		"itemType": "consumable",
		"combatId": "LiquidSkullBottle",
		"name": "Liquid Skull Bottle",
		"category": "supplies",
		"description": "Shatters over the first three enemy columns, poisoning targets without direct damage.",
		"stackLimit": 8,
		"droppable": true,
		"sprite": "",
	},
	"shrapnel_kaboom": {
		"definitionId": "shrapnel_kaboom",
		"itemType": "consumable",
		"combatId": "ShrapnelKaboom",
		"name": "Shrapnel Kaboom",
		"category": "supplies",
		"description": "Rakes the back three enemy columns with Bleed and no direct damage.",
		"stackLimit": 8,
		"droppable": true,
		"sprite": "",
	},
	"gold_nugget": {
		"definitionId": "gold_nugget",
		"itemType": "resources",
		"name": "Gold nugget",
		"category": "treasure",
		"description": "A heavy nugget of cache gold. Proof the old stories were true.",
		"stackLimit": 4,
		"droppable": true,
		"sprite": "res://Assets/Gold Rush/Panning/GoldPiece.png",
	},
	"tiny_gold_nugget": {
		"definitionId": "tiny_gold_nugget",
		"itemType": "resources",
		"name": "Tiny gold nugget",
		"category": "treasure",
		"description": "A small fleck of gold picked from the pan.",
		"stackLimit": 4,
		"droppable": true,
		"sprite": "res://Assets/Gold Rush/Panning/GoldPieceTiny.png",
	},
	"golden_alexander": {
		"definitionId": "golden_alexander",
		"itemType": "resources",
		"name": "Golden Alexander",
		"category": "herbs",
		"description": "A bright flowering herb reserved for a later expedition.",
		"stackLimit": 4,
		"droppable": true,
		"sprite": "res://Assets/Interactables/GoldenAlexander.png",
	},
	"bee_balm": {
		"definitionId": "bee_balm",
		"itemType": "resources",
		"name": "Bee Balm",
		"category": "herbs",
		"description": "A fragrant herb gathered in Clearwater Grove.",
		"stackLimit": 4,
		"droppable": true,
		"sprite": "res://Assets/Quests/BeeBalm.png",
	},
	"st_johns_wort": {
		"definitionId": "st_johns_wort",
		"itemType": "resources",
		"name": "St. Johns Wort",
		"category": "herbs",
		"description": "A useful flowering herb gathered in Clearwater Grove.",
		"stackLimit": 4,
		"droppable": true,
		"sprite": "res://Assets/Quests/StJohnsWort.png",
	},
	"yarrow": {
		"definitionId": "yarrow",
		"itemType": "resources",
		"name": "Yarrow",
		"category": "herbs",
		"description": "A hardy herb gathered in Clearwater Grove.",
		"stackLimit": 4,
		"droppable": true,
		"sprite": "res://Assets/Quests/Yarrow.png",
	},
	"rock": {
		"definitionId": "rock",
		"itemType": "resources",
		"name": "Rock",
		"category": "minerals",
		"description": "A lump of rock used as minigame material.",
		"stackLimit": 4,
		"droppable": true,
		"sprite": "res://Assets/Gold Rush/Panning/Rock.png",
	},
	"soil": {
		"definitionId": "soil",
		"itemType": "resources",
		"name": "Soil",
		"category": "minerals",
		"description": "Loose soil used as minigame material.",
		"stackLimit": 4,
		"droppable": true,
		"sprite": "res://Assets/Gold Rush/Panning/Soil.png",
	},
	"emerald": {
		"definitionId": "emerald",
		"itemType": "resources",
		"name": "Emerald",
		"category": "gems",
		"description": "A cut green gemstone.",
		"stackLimit": 4,
		"droppable": true,
		"sprite": "res://Assets/Gold Rush/Panning/Emerald.png",
	},
	"sapphire": {
		"definitionId": "sapphire",
		"itemType": "resources",
		"name": "Sapphire",
		"category": "gems",
		"description": "A cut blue gemstone.",
		"stackLimit": 4,
		"droppable": true,
		"sprite": "res://Assets/Gold Rush/Panning/Sapphire.png",
	},
	"morganite": {
		"definitionId": "morganite",
		"itemType": "resources",
		"name": "Morganite",
		"category": "gems",
		"description": "A pale pink gemstone.",
		"stackLimit": 4,
		"droppable": true,
		"sprite": "res://Assets/Gold Rush/Panning/Morganite.png",
	},
	"rose_quartz": {
		"definitionId": "rose_quartz",
		"itemType": "resources",
		"name": "Rose Quartz",
		"category": "gems",
		"description": "A soft rose-coloured gemstone.",
		"stackLimit": 4,
		"droppable": true,
		"sprite": "res://Assets/Gold Rush/Panning/RoseQuartz.png",
	},
	"pelt": {
		"definitionId": "pelt",
		"itemType": "resources",
		"name": "Pelt",
		"category": "hides",
		"description": "A bearskin pelt shared by the hunting minigames.",
		"stackLimit": 4,
		"droppable": true,
		"sprite": "res://Assets/Bear Hunt/Hunting/Pelt.png",
	},
	"frontier_cache_map": {
		"definitionId": "frontier_cache_map",
		"itemType": "map",
		"name": "Frontier Cache Map",
		"category": "maps",
		"description": "Reveals the hidden Snowline and Causeway caches on the Overworld map.",
		"stackLimit": 1,
		"droppable": true,
		"sprite": "res://Assets/Journal/MapIcon.png",
		"effect": { "kind": "reveal_map", "mapId": "frontier_cache_map" },
	},
}


func validate() -> Array:
	var errors = []
	for key in definitions:
		var definition = definitions[key]
		var definitionId = str(definition.get("definitionId", ""))
		if definitionId == "" or definitionId != key:
			errors.append("item '%s': definitionId must match its key" % key)
		if !SUPPORTED_ITEM_TYPES.has(definition.get("itemType", "")):
			errors.append("item '%s': unsupported itemType" % key)
		if str(definition.get("name", "")) == "":
			errors.append("item '%s': missing name" % key)
		if str(definition.get("category", "")) == "":
			errors.append("item '%s': missing category" % key)
		if str(definition.get("description", "")) == "":
			errors.append("item '%s': missing description" % key)
		var stackLimit = definition.get("stackLimit", null)
		if typeof(stackLimit) != TYPE_INT or int(stackLimit) <= 0:
			errors.append("item '%s': stackLimit must be a positive integer" % key)
		if typeof(definition.get("droppable", null)) != TYPE_BOOL:
			errors.append("item '%s': droppable must be a Boolean" % key)
		var sprite = definition.get("sprite", "")
		if typeof(sprite) != TYPE_STRING:
			errors.append("item '%s': sprite must be a String" % key)
		elif sprite != "" and !ResourceLoader.exists(sprite):
			errors.append("item '%s': sprite does not exist" % key)
		if definition.get("itemType", "") == "consumable" and str(definition.get("combatId", "")) == "":
			errors.append("item '%s': consumable requires combatId" % key)
		if definition.get("itemType", "") == "map":
			var effect = definition.get("effect", null)
			if !(effect is Dictionary):
				errors.append("item '%s': map requires an effect Dictionary" % key)
			else:
				if str(effect.get("kind", "")) != "reveal_map":
					errors.append("item '%s': unsupported map effect kind" % key)
				if str(effect.get("mapId", "")) == "":
					errors.append("item '%s': reveal_map requires mapId" % key)
	return errors


func hasDefinition(definitionId: String) -> bool:
	return definitions.has(definitionId)


func getDefinition(definitionId: String) -> Dictionary:
	if !definitions.has(definitionId):
		return {}
	return definitions[definitionId].duplicate(true)


func makeStackable(definitionId: String, quantity: int) -> Dictionary:
	var definition = getDefinition(definitionId)
	if definition.is_empty():
		return {}
	definition["quantity"] = maxi(0, quantity)
	return definition
