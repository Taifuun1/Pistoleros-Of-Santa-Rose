extends RefCounted

## Stackable item definitions shared by generation, loot and inventory.
## Design source: Docs/System Design/Journal/Inventory and Equipment.md and
## Docs/Supply Feature.md (§§4, 8, 9.3).

const SupplyBalanceScript = preload("res://Data/Supplies/SupplyBalance.gd")

const SUPPORTED_ITEM_TYPES = ["consumable", "resources", "map", "supply"]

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
		"sprite": "res://Assets/Items/Tombmite.png",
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
		"sprite": "res://Assets/Items/GunpowderStick.png",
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
		"sprite": "res://Assets/Items/LiquidSkullBottle.png",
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
		"sprite": "res://Assets/Items/ShrapnelKaboom.png",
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
	"shovel": {
		"definitionId": "shovel",
		"itemType": "resources",
		"name": "Shovel",
		"category": "tools",
		"description": "A sturdy digging shovel used to clear collapsed mine shafts.",
		"stackLimit": 1,
		"droppable": true,
		"sprite": "res://Assets/Tools/Shovel.png",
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

	# --- Supply definitions (Docs/Supply Feature.md §§4, 8, 9.3) ---
	# Cheap/Medium supplies may be automatically consumed when their kind and
	# track match; Expensive supplies are activation-only and must keep
	# autoUseUnits empty. Every definition keeps its canonical vendor price.
	"apple": {
		"definitionId": "apple",
		"itemType": "supply",
		"supplyKind": "chuck",
		"supplyTrack": "prog",
		"priceTier": "cheap",
		"unitPrice": 3,
		"stackLimit": 8,
		"autoUseUnits": [1, 3],
		"activation": { "kind": "meal_ingredient", "stat": "mxHp", "amount": 1 },
		"name": "Apple",
		"category": "supplies",
		"description": "A crisp apple. Cook it into a meal for +1 MxHP.",
		"droppable": true,
		"sprite": "res://Assets/Comestibles/Apple.png",
	},
	"bread": {
		"definitionId": "bread",
		"itemType": "supply",
		"supplyKind": "chuck",
		"supplyTrack": "prog",
		"priceTier": "cheap",
		"unitPrice": 3,
		"stackLimit": 8,
		"autoUseUnits": [1, 3],
		"activation": { "kind": "meal_ingredient", "stat": "sixShootin", "amount": 1 },
		"name": "Bread",
		"category": "supplies",
		"description": "A loaf of bread. Cook it into a meal for +1 Six Shootin'.",
		"droppable": true,
		"sprite": "res://Assets/Comestibles/Bread.png",
	},
	"beans": {
		"definitionId": "beans",
		"itemType": "supply",
		"supplyKind": "chuck",
		"supplyTrack": "prog",
		"priceTier": "cheap",
		"unitPrice": 3,
		"stackLimit": 8,
		"autoUseUnits": [1, 3],
		"activation": { "kind": "meal_ingredient", "stat": "taffyin", "amount": 1 },
		"name": "Beans",
		"category": "supplies",
		"description": "A can of beans. Cook it into a meal for +1 Taffyin'.",
		"droppable": true,
		"sprite": "res://Assets/Comestibles/BeanCan.png",
	},
	"cabbage": {
		"definitionId": "cabbage",
		"itemType": "supply",
		"supplyKind": "chuck",
		"supplyTrack": "prog",
		"priceTier": "cheap",
		"unitPrice": 3,
		"stackLimit": 8,
		"autoUseUnits": [1, 3],
		"activation": { "kind": "meal_ingredient", "stat": "highTailin", "amount": 1 },
		"name": "Cabbage",
		"category": "supplies",
		"description": "A head of cabbage. Cook it into a meal for +1 High Tailin'.",
		"droppable": true,
		"sprite": "res://Assets/Comestibles/Cabbage.png",
	},
	"carrot": {
		"definitionId": "carrot",
		"itemType": "supply",
		"supplyKind": "chuck",
		"supplyTrack": "prog",
		"priceTier": "cheap",
		"unitPrice": 6,
		"stackLimit": 6,
		"autoUseUnits": [1, 2],
		"activation": { "kind": "meal_ingredient", "stat": "resistances.bleed", "amount": 10 },
		"name": "Carrot",
		"category": "supplies",
		"description": "A carrot. Cook it into a meal for +10 percentage points Bleed resistance.",
		"droppable": true,
		"sprite": "res://Assets/Comestibles/Carrot.png",
	},
	"corn": {
		"definitionId": "corn",
		"itemType": "supply",
		"supplyKind": "chuck",
		"supplyTrack": "prog",
		"priceTier": "cheap",
		"unitPrice": 6,
		"stackLimit": 6,
		"autoUseUnits": [1, 2],
		"activation": { "kind": "meal_ingredient", "stat": "resistances.poison", "amount": 10 },
		"name": "Corn",
		"category": "supplies",
		"description": "An ear of corn. Cook it into a meal for +10 percentage points Poison resistance.",
		"droppable": true,
		"sprite": "res://Assets/Comestibles/Corn.png",
	},
	"ham": {
		"definitionId": "ham",
		"itemType": "supply",
		"supplyKind": "chuck",
		"supplyTrack": "prog",
		"priceTier": "medium",
		"unitPrice": 8,
		"stackLimit": 4,
		"autoUseUnits": [1, 2],
		"activation": { "kind": "meal_ingredient", "stat": "mxHp", "amount": 2 },
		"name": "Ham",
		"category": "supplies",
		"description": "A cured ham. Cook it into a meal for +2 MxHP.",
		"droppable": true,
		"sprite": "res://Assets/Comestibles/Ham.png",
	},
	"peach": {
		"definitionId": "peach",
		"itemType": "supply",
		"supplyKind": "chuck",
		"supplyTrack": "prog",
		"priceTier": "medium",
		"unitPrice": 8,
		"stackLimit": 4,
		"autoUseUnits": [1, 2],
		"activation": { "kind": "meal_ingredient", "stat": "sixShootin", "amount": 2 },
		"name": "Peach",
		"category": "supplies",
		"description": "A ripe peach. Cook it into a meal for +2 Six Shootin'.",
		"droppable": true,
		"sprite": "res://Assets/Comestibles/Peach.png",
	},
	"spam": {
		"definitionId": "spam",
		"itemType": "supply",
		"supplyKind": "chuck",
		"supplyTrack": "prog",
		"priceTier": "medium",
		"unitPrice": 8,
		"stackLimit": 4,
		"autoUseUnits": [1, 2],
		"activation": { "kind": "meal_ingredient", "stat": "highTailin", "amount": 2 },
		"name": "SPAM",
		"category": "supplies",
		"description": "A can of SPAM. Cook it into a meal for +2 High Tailin'.",
		"droppable": true,
		"sprite": "res://Assets/Comestibles/SPAM.png",
	},
	"tomato": {
		"definitionId": "tomato",
		"itemType": "supply",
		"supplyKind": "chuck",
		"supplyTrack": "prog",
		"priceTier": "medium",
		"unitPrice": 8,
		"stackLimit": 4,
		"autoUseUnits": [1, 2],
		"activation": { "kind": "meal_ingredient", "stat": "taffyin", "amount": 2 },
		"name": "Tomato",
		"category": "supplies",
		"description": "A red tomato. Cook it into a meal for +2 Taffyin'.",
		"droppable": true,
		"sprite": "res://Assets/Comestibles/Tomato.png",
	},
	"barley": {
		"definitionId": "barley",
		"itemType": "supply",
		"supplyKind": "chuck",
		"supplyTrack": "prog",
		"priceTier": "medium",
		"unitPrice": 8,
		"stackLimit": 3,
		"autoUseUnits": [1, 1],
		"activation": { "kind": "meal_ingredient", "stat": "sand", "amount": 1 },
		"name": "Barley",
		"category": "supplies",
		"description": "A sack of barley. Cook it into a meal for +1 Sand.",
		"droppable": true,
		"sprite": "res://Assets/Comestibles/SackOfBarley.png",
	},
	"salt": {
		"definitionId": "salt",
		"itemType": "supply",
		"supplyKind": "chuck",
		"supplyTrack": "prog",
		"priceTier": "medium",
		"unitPrice": 8,
		"stackLimit": 3,
		"autoUseUnits": [1, 1],
		"activation": { "kind": "meal_ingredient", "stat": "style", "amount": 1 },
		"name": "Salt",
		"category": "supplies",
		"description": "A sack of salt. Cook it into a meal for +1 Style.",
		"droppable": true,
		"sprite": "res://Assets/Comestibles/SackOfSalt.png",
	},
	"camp": {
		"definitionId": "camp",
		"itemType": "supply",
		"supplyKind": "camp",
		"supplyTrack": "none",
		"priceTier": "expensive",
		"unitPrice": 20,
		"stackLimit": 1,
		"autoUseUnits": [],
		"activation": { "kind": "camp", "targetScope": "party" },
		"name": "Camp",
		"category": "supplies",
		"description": "Sets up camp to cook a freeform meal for the whole party.",
		"droppable": true,
		"sprite": "res://Assets/Comestibles/Meal1.png",
	},
	"apple_jack": {
		"definitionId": "apple_jack",
		"itemType": "supply",
		"supplyKind": "drink",
		"supplyTrack": "fettle",
		"priceTier": "expensive",
		"unitPrice": 15,
		"stackLimit": 1,
		"autoUseUnits": [],
		"activation": {
			"kind": "leisure",
			"targetScope": "member",
			"effects": [{ "stat": "sand", "amount": 4 }],
			"shootouts": 1,
		},
		"name": "Apple Jack",
		"category": "supplies",
		"description": "A strong apple spirit. One Shootout: +4 Sand to one member.",
		"droppable": true,
		"sprite": "res://Assets/Supplies/Applejack.png",
	},
	"cider": {
		"definitionId": "cider",
		"itemType": "supply",
		"supplyKind": "drink",
		"supplyTrack": "fettle",
		"priceTier": "cheap",
		"unitPrice": 5,
		"stackLimit": 4,
		"autoUseUnits": [1, 1],
		"activation": {
			"kind": "leisure",
			"targetScope": "member",
			"effects": [{ "stat": "style", "amount": 2 }],
			"shootouts": 1,
		},
		"name": "Cider",
		"category": "supplies",
		"description": "A mug of cider. One Shootout: +2 Style to one member.",
		"droppable": true,
		"sprite": "res://Assets/Supplies/Cider.png",
	},
	"gin": {
		"definitionId": "gin",
		"itemType": "supply",
		"supplyKind": "drink",
		"supplyTrack": "fettle",
		"priceTier": "expensive",
		"unitPrice": 15,
		"stackLimit": 1,
		"autoUseUnits": [],
		"activation": {
			"kind": "leisure",
			"targetScope": "member",
			"effects": [{ "stat": "style", "amount": 4 }],
			"shootouts": 1,
		},
		"name": "Gin",
		"category": "supplies",
		"description": "A bottle of gin. One Shootout: +4 Style to one member.",
		"droppable": true,
		"sprite": "res://Assets/Supplies/Gin.png",
	},
	"sarsaparilla": {
		"definitionId": "sarsaparilla",
		"itemType": "supply",
		"supplyKind": "drink",
		"supplyTrack": "fettle",
		"priceTier": "medium",
		"unitPrice": 12,
		"stackLimit": 2,
		"autoUseUnits": [1, 1],
		"activation": {
			"kind": "leisure",
			"targetScope": "member",
			"effects": [{ "stat": "style", "amount": 3 }, { "stat": "sand", "amount": 3 }],
			"shootouts": 1,
		},
		"name": "Sarsaparilla",
		"category": "supplies",
		"description": "A bottle of sarsaparilla. One Shootout: +3 Style and +3 Sand to one member.",
		"droppable": true,
		"sprite": "res://Assets/Supplies/Sarsaparilla.png",
	},
	"whiskey": {
		"definitionId": "whiskey",
		"itemType": "supply",
		"supplyKind": "drink",
		"supplyTrack": "fettle",
		"priceTier": "cheap",
		"unitPrice": 5,
		"stackLimit": 4,
		"autoUseUnits": [1, 1],
		"activation": {
			"kind": "leisure",
			"targetScope": "member",
			"effects": [{ "stat": "sand", "amount": 2 }],
			"shootouts": 1,
		},
		"name": "Whiskey",
		"category": "supplies",
		"description": "A shot of whiskey. One Shootout: +2 Sand to one member.",
		"droppable": true,
		"sprite": "res://Assets/Supplies/Whiskey.png",
	},
	"church_goers": {
		"definitionId": "church_goers",
		"itemType": "supply",
		"supplyKind": "cigarette",
		"supplyTrack": "fettle",
		"priceTier": "medium",
		"unitPrice": 8,
		"stackLimit": 5,
		"autoUseUnits": [1, 2],
		"activation": {
			"kind": "leisure",
			"targetScope": "member",
			"effects": [],
			"cylinder": { "kind": "quality_floor", "floor": 1, "numericOnly": true },
			"shootouts": 1,
		},
		"name": "Church Goers",
		"category": "supplies",
		"description": "One Shootout: all numeric Chambers have minimum Graze for one member.",
		"droppable": true,
		"sprite": "res://Assets/Supplies/ChurchGoersCigaretters.png",
	},
	"gold_rush": {
		"definitionId": "gold_rush",
		"itemType": "supply",
		"supplyKind": "cigarette",
		"supplyTrack": "fettle",
		"priceTier": "medium",
		"unitPrice": 8,
		"stackLimit": 5,
		"autoUseUnits": [1, 2],
		"activation": {
			"kind": "leisure",
			"targetScope": "member",
			"effects": [],
			"cylinder": { "kind": "parity_shift", "parity": "even", "amount": 2, "numericOnly": true },
			"shootouts": 1,
		},
		"name": "Gold Rush",
		"category": "supplies",
		"description": "One Shootout: +2 to even numeric Chambers for one member.",
		"droppable": true,
		"sprite": "res://Assets/Supplies/GoldRush.png",
	},
	"good_samaritan": {
		"definitionId": "good_samaritan",
		"itemType": "supply",
		"supplyKind": "cigarette",
		"supplyTrack": "fettle",
		"priceTier": "medium",
		"unitPrice": 8,
		"stackLimit": 5,
		"autoUseUnits": [1, 2],
		"activation": {
			"kind": "leisure",
			"targetScope": "member",
			"effects": [],
			"cylinder": { "kind": "parity_shift", "parity": "odd", "amount": 2, "numericOnly": true },
			"shootouts": 1,
		},
		"name": "Good Samaritan",
		"category": "supplies",
		"description": "One Shootout: +2 to odd numeric Chambers for one member.",
		"droppable": true,
		"sprite": "res://Assets/Supplies/GoodSamaritansCigarettes.png",
	},
	"virginio": {
		"definitionId": "virginio",
		"itemType": "supply",
		"supplyKind": "cigarette",
		"supplyTrack": "fettle",
		"priceTier": "medium",
		"unitPrice": 8,
		"stackLimit": 5,
		"autoUseUnits": [1, 2],
		"activation": {
			"kind": "leisure",
			"targetScope": "member",
			"effects": [],
			"cylinder": {
				"kind": "indexed_shift",
				"shifts": [{ "index": 1, "amount": 3 }, { "index": 2, "amount": -3 }],
				"numericOnly": true,
			},
			"shootouts": 1,
		},
		"name": "Virginio",
		"category": "supplies",
		"description": "One Shootout: first numeric Chamber +3, second -3, for one member.",
		"droppable": true,
		"sprite": "res://Assets/Supplies/VirginioCigarettes.png",
	},
	"wild_west": {
		"definitionId": "wild_west",
		"itemType": "supply",
		"supplyKind": "cigarette",
		"supplyTrack": "fettle",
		"priceTier": "medium",
		"unitPrice": 8,
		"stackLimit": 5,
		"autoUseUnits": [1, 2],
		"activation": {
			"kind": "leisure",
			"targetScope": "member",
			"effects": [],
			"cylinder": {
				"kind": "numeric_roll",
				"min": 0,
				"max": 3,
				"independent": true,
				"persist": true,
				"numericOnly": true,
			},
			"shootouts": 1,
		},
		"name": "Wild West",
		"category": "supplies",
		"description": "One Shootout: each numeric Chamber independently rolls 0-3 for one member.",
		"droppable": true,
		"sprite": "res://Assets/Supplies/WildWestCigarettes.png",
	},
	"bare_ankle": {
		"definitionId": "bare_ankle",
		"itemType": "supply",
		"supplyKind": "girlie",
		"supplyTrack": "fettle",
		"priceTier": "medium",
		"unitPrice": 12,
		"stackLimit": 1,
		"autoUseUnits": [1, 1],
		"activation": {
			"kind": "leisure",
			"targetScope": "party",
			"effects": [{ "stat": "damage.lead.rifle", "amount": 2 }],
			"shootouts": 1,
		},
		"name": "Bare Ankle",
		"category": "supplies",
		"description": "One Shootout: +2 Lead Rifle damage for the whole party.",
		"droppable": true,
		"sprite": "res://Assets/Supplies/BareAnkle.png",
	},
	"curvy_cowgirl": {
		"definitionId": "curvy_cowgirl",
		"itemType": "supply",
		"supplyKind": "girlie",
		"supplyTrack": "fettle",
		"priceTier": "medium",
		"unitPrice": 12,
		"stackLimit": 1,
		"autoUseUnits": [1, 1],
		"activation": {
			"kind": "leisure",
			"targetScope": "party",
			"effects": [{ "stat": "damage.lead.revolver", "amount": 2 }],
			"shootouts": 1,
		},
		"name": "Curvy Cowgirl",
		"category": "supplies",
		"description": "One Shootout: +2 Lead Revolver damage for the whole party.",
		"droppable": true,
		"sprite": "res://Assets/Supplies/CurvyCowgirl.png",
	},
	"rough_rider": {
		"definitionId": "rough_rider",
		"itemType": "supply",
		"supplyKind": "girlie",
		"supplyTrack": "fettle",
		"priceTier": "medium",
		"unitPrice": 12,
		"stackLimit": 1,
		"autoUseUnits": [1, 1],
		"activation": {
			"kind": "leisure",
			"targetScope": "party",
			"effects": [{ "stat": "damage.lead.shotgun", "amount": 2 }],
			"shootouts": 1,
		},
		"name": "Rough Rider",
		"category": "supplies",
		"description": "One Shootout: +2 Lead Shotgun damage for the whole party.",
		"droppable": true,
		"sprite": "res://Assets/Supplies/RoughRider.png",
	},
	"saloon_madam": {
		"definitionId": "saloon_madam",
		"itemType": "supply",
		"supplyKind": "girlie",
		"supplyTrack": "fettle",
		"priceTier": "expensive",
		"unitPrice": 25,
		"stackLimit": 1,
		"autoUseUnits": [],
		"activation": {
			"kind": "leisure",
			"targetScope": "party",
			"effects": [
				{ "stat": "damage.lead.revolver", "amount": 4 },
				{ "stat": "damage.lead.rifle", "amount": 4 },
				{ "stat": "damage.lead.shotgun", "amount": 4 },
			],
			"shootouts": 1,
		},
		"name": "Saloon Madam",
		"category": "supplies",
		"description": "One Shootout: +4 Lead Revolver, Rifle and Shotgun damage for the whole party.",
		"droppable": true,
		"sprite": "res://Assets/Supplies/SaloonMadam.png",
	},
	"wagon_parts": {
		"definitionId": "wagon_parts",
		"itemType": "supply",
		"supplyKind": "parts",
		"supplyTrack": "kilter",
		"priceTier": "medium",
		"unitPrice": 5,
		"stackLimit": 4,
		"autoUseUnits": [1, 2],
		"activation": { "kind": "automatic_only" },
		"name": "Parts",
		"category": "supplies",
		"description": "Wagon parts. Prevents Kilter damage when automatically consumed.",
		"droppable": true,
		"sprite": "res://Assets/Supplies/WagonParts.png",
	},
	"wagon_tools": {
		"definitionId": "wagon_tools",
		"itemType": "supply",
		"supplyKind": "tools",
		"supplyTrack": "none",
		"priceTier": "medium",
		"unitPrice": 10,
		"stackLimit": 2,
		"autoUseUnits": [],
		"activation": { "kind": "repair_wagon", "targetScope": "party", "repairLevels": 1 },
		"name": "Tools",
		"category": "supplies",
		"description": "Wagon tools. Repairs one Kilter damage level.",
		"droppable": true,
		"sprite": "res://Assets/Supplies/WagonParts.png",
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
		if definition.get("itemType", "") == "supply":
			errors.append_array(supplyDefinitionErrors(str(key), definition))
	return errors


static func supplyDefinitionErrors(definitionId: String, definition: Dictionary) -> Array:
	var errors := []
	var prefix := "supply '%s': " % definitionId
	if str(definition.get("definitionId", "")) != definitionId:
		errors.append(prefix + "definitionId must match its key")
	if str(definition.get("itemType", "")) != "supply":
		errors.append(prefix + "itemType must be 'supply'")
	var kind := str(definition.get("supplyKind", ""))
	if !SupplyBalanceScript.SUPPLY_KINDS.has(kind):
		errors.append(prefix + "unsupported supplyKind '%s'" % kind)
	var track := str(definition.get("supplyTrack", ""))
	if !SupplyBalanceScript.SUPPLY_TRACKS.has(track):
		errors.append(prefix + "unsupported supplyTrack '%s'" % track)
	var tier := str(definition.get("priceTier", ""))
	if !SupplyBalanceScript.PRICE_TIERS.has(tier):
		errors.append(prefix + "unsupported priceTier '%s'" % tier)
	var unitPriceValue = definition.get("unitPrice", null)
	if typeof(unitPriceValue) != TYPE_INT or int(unitPriceValue) <= 0:
		errors.append(prefix + "unitPrice must be a positive integer")
	var stackLimitValue = definition.get("stackLimit", null)
	if typeof(stackLimitValue) != TYPE_INT or int(stackLimitValue) <= 0:
		errors.append(prefix + "stackLimit must be a positive integer")
	if typeof(definition.get("droppable", null)) != TYPE_BOOL:
		errors.append(prefix + "droppable must be a Boolean")
	var sprite = definition.get("sprite", null)
	if typeof(sprite) != TYPE_STRING or str(sprite).strip_edges() == "":
		errors.append(prefix + "sprite must be a non-empty String")
	elif !ResourceLoader.exists(str(sprite)):
		errors.append(prefix + "sprite does not exist: '%s'" % str(sprite))

	var autoUse = definition.get("autoUseUnits", null)
	if !(autoUse is Array):
		errors.append(prefix + "autoUseUnits must be an Array")
	elif (autoUse as Array).is_empty():
		pass
	else:
		if tier == "expensive":
			errors.append(prefix + "Expensive supplies must keep autoUseUnits empty")
		if !SupplyBalanceScript.tierAllowsAutomaticUse(tier):
			errors.append(prefix + "autoUseUnits is only allowed for Cheap/Medium supplies")
		if (autoUse as Array).size() != 2:
			errors.append(prefix + "autoUseUnits must be [] or an inclusive [min, max] pair")
		else:
			var minValue = (autoUse as Array)[0]
			var maxValue = (autoUse as Array)[1]
			if typeof(minValue) != TYPE_INT or typeof(maxValue) != TYPE_INT:
				errors.append(prefix + "autoUseUnits bounds must be integers")
			elif int(minValue) < 1 or int(maxValue) < int(minValue):
				errors.append(prefix + "autoUseUnits bounds must satisfy 1 <= min <= max")

	match kind:
		"chuck":
			if track != "prog":
				errors.append(prefix + "chuck supplies must use the prog track")
		"drink", "cigarette", "girlie":
			if track != "fettle":
				errors.append(prefix + "%s supplies must use the fettle track" % kind)
		"parts":
			if track != "kilter":
				errors.append(prefix + "parts supplies must use the kilter track")
		"tools", "camp":
			if track != "none":
				errors.append(prefix + "%s supplies must use the none track" % kind)

	var activation = definition.get("activation", null)
	if !(activation is Dictionary):
		errors.append(prefix + "activation must be a Dictionary")
	else:
		errors.append_array(_supplyActivationErrors(prefix, kind, activation as Dictionary))
	return errors


static func _supplyActivationErrors(prefix: String, kind: String, activation: Dictionary) -> Array:
	var errors := []
	var actKind := str(activation.get("kind", ""))
	match kind:
		"chuck":
			if actKind != "meal_ingredient":
				errors.append(prefix + "chuck activation kind must be 'meal_ingredient'")
				return errors
			for keyValue in activation:
				if !["kind", "stat", "amount"].has(str(keyValue)):
					errors.append(prefix + "meal_ingredient has unknown key '%s'" % str(keyValue))
			var stat := str(activation.get("stat", ""))
			if !SupplyBalanceScript.MEAL_STAT_KEYS.has(stat):
				errors.append(prefix + "meal_ingredient stat '%s' is unsupported" % stat)
			var amount = activation.get("amount", null)
			if typeof(amount) != TYPE_INT or int(amount) <= 0:
				errors.append(prefix + "meal_ingredient amount must be a positive integer")
		"drink", "girlie":
			if actKind != "leisure":
				errors.append(prefix + "%s activation kind must be 'leisure'" % kind)
				return errors
			for keyValue in activation:
				if !["kind", "targetScope", "effects", "shootouts"].has(str(keyValue)):
					errors.append(prefix + "leisure has unknown key '%s'" % str(keyValue))
			var expectedScope := "member" if kind == "drink" else "party"
			if str(activation.get("targetScope", "")) != expectedScope:
				errors.append(prefix + "%s targetScope must be '%s'" % [kind, expectedScope])
			var shootouts = activation.get("shootouts", null)
			if typeof(shootouts) != TYPE_INT or int(shootouts) != SupplyBalanceScript.LEISURE_SHOOTOUT_DURATION:
				errors.append(prefix + "leisure shootouts must be %d" % SupplyBalanceScript.LEISURE_SHOOTOUT_DURATION)
			var allowedStats: Array = SupplyBalanceScript.DRINK_STATS if kind == "drink" else SupplyBalanceScript.GIRLIE_STATS
			errors.append_array(_supplyEffectErrors(prefix, activation.get("effects", null), allowedStats, true))
		"cigarette":
			if actKind != "leisure":
				errors.append(prefix + "cigarette activation kind must be 'leisure'")
				return errors
			for keyValue in activation:
				if !["kind", "targetScope", "effects", "cylinder", "shootouts"].has(str(keyValue)):
					errors.append(prefix + "cigarette leisure has unknown key '%s'" % str(keyValue))
			if str(activation.get("targetScope", "")) != "member":
				errors.append(prefix + "cigarette targetScope must be 'member'")
			var shootouts = activation.get("shootouts", null)
			if typeof(shootouts) != TYPE_INT or int(shootouts) != SupplyBalanceScript.LEISURE_SHOOTOUT_DURATION:
				errors.append(prefix + "cigarette shootouts must be %d" % SupplyBalanceScript.LEISURE_SHOOTOUT_DURATION)
			errors.append_array(_supplyEffectErrors(prefix, activation.get("effects", []), [], false))
			errors.append_array(_supplyCylinderErrors(prefix, activation.get("cylinder", null)))
		"camp":
			if actKind != "camp":
				errors.append(prefix + "camp activation kind must be 'camp'")
				return errors
			for keyValue in activation:
				if !["kind", "targetScope"].has(str(keyValue)):
					errors.append(prefix + "camp activation has unknown key '%s'" % str(keyValue))
			if str(activation.get("targetScope", "")) != "party":
				errors.append(prefix + "camp targetScope must be 'party'")
		"parts":
			if actKind != "automatic_only":
				errors.append(prefix + "parts activation kind must be 'automatic_only'")
				return errors
			for keyValue in activation:
				if str(keyValue) != "kind":
					errors.append(prefix + "automatic_only activation has unknown key '%s'" % str(keyValue))
		"tools":
			if actKind != "repair_wagon":
				errors.append(prefix + "tools activation kind must be 'repair_wagon'")
				return errors
			for keyValue in activation:
				if !["kind", "targetScope", "repairLevels"].has(str(keyValue)):
					errors.append(prefix + "repair_wagon activation has unknown key '%s'" % str(keyValue))
			if str(activation.get("targetScope", "")) != "party":
				errors.append(prefix + "tools targetScope must be 'party'")
			var repairLevels = activation.get("repairLevels", null)
			if typeof(repairLevels) != TYPE_INT or int(repairLevels) != SupplyBalanceScript.TOOL_REPAIR_AMOUNT:
				errors.append(prefix + "tools repairLevels must be %d" % SupplyBalanceScript.TOOL_REPAIR_AMOUNT)
		_:
			errors.append(prefix + "has no activation schema for kind '%s'" % kind)
	return errors


static func _supplyEffectErrors(prefix: String, effects, allowedStats: Array, require_nonempty: bool) -> Array:
	var errors := []
	if !(effects is Array):
		errors.append(prefix + "effects must be an Array")
		return errors
	if require_nonempty and (effects as Array).is_empty():
		errors.append(prefix + "effects must be non-empty")
		return errors
	var seen := {}
	for effectValue in effects:
		if !(effectValue is Dictionary):
			errors.append(prefix + "effect entries must be Dictionaries")
			continue
		var effect := effectValue as Dictionary
		for keyValue in effect:
			if !["stat", "amount"].has(str(keyValue)):
				errors.append(prefix + "effect has unknown key '%s'" % str(keyValue))
		var stat := str(effect.get("stat", ""))
		if !allowedStats.has(stat):
			errors.append(prefix + "effect stat '%s' is unsupported for this supply" % stat)
		elif seen.has(stat):
			errors.append(prefix + "duplicate effect stat '%s'" % stat)
		seen[stat] = true
		var amount = effect.get("amount", null)
		if typeof(amount) != TYPE_INT or int(amount) <= 0:
			errors.append(prefix + "effect amount for '%s' must be a positive integer" % stat)
	return errors


static func _supplyCylinderErrors(prefix: String, cylinder) -> Array:
	var errors := []
	if !(cylinder is Dictionary):
		errors.append(prefix + "cigarette requires a cylinder effect Dictionary")
		return errors
	var effect := cylinder as Dictionary
	if effect.get("numericOnly", null) != true:
		errors.append(prefix + "cigarette cylinder effect must set numericOnly true")
	var effectKind := str(effect.get("kind", ""))
	match effectKind:
		"quality_floor":
			for keyValue in effect:
				if !["kind", "floor", "numericOnly"].has(str(keyValue)):
					errors.append(prefix + "quality_floor has unknown key '%s'" % str(keyValue))
			var floorValue = effect.get("floor", null)
			if typeof(floorValue) != TYPE_INT or int(floorValue) < 1 or int(floorValue) > 3:
				errors.append(prefix + "quality_floor floor must be an integer 1-3")
		"parity_shift":
			for keyValue in effect:
				if !["kind", "parity", "amount", "numericOnly"].has(str(keyValue)):
					errors.append(prefix + "parity_shift has unknown key '%s'" % str(keyValue))
			if !["even", "odd"].has(str(effect.get("parity", ""))):
				errors.append(prefix + "parity_shift parity must be 'even' or 'odd'")
			var amount = effect.get("amount", null)
			if typeof(amount) != TYPE_INT or int(amount) == 0:
				errors.append(prefix + "parity_shift amount must be a non-zero integer")
		"indexed_shift":
			for keyValue in effect:
				if !["kind", "shifts", "numericOnly"].has(str(keyValue)):
					errors.append(prefix + "indexed_shift has unknown key '%s'" % str(keyValue))
			var shifts = effect.get("shifts", null)
			if !(shifts is Array) or (shifts as Array).is_empty():
				errors.append(prefix + "indexed_shift needs a non-empty shifts Array")
			else:
				var seenIndexes := {}
				for shiftValue in shifts:
					if !(shiftValue is Dictionary):
						errors.append(prefix + "indexed_shift entries must be Dictionaries")
						continue
					var shift := shiftValue as Dictionary
					for keyValue in shift:
						if !["index", "amount"].has(str(keyValue)):
							errors.append(prefix + "indexed_shift entry has unknown key '%s'" % str(keyValue))
					var indexValue = shift.get("index", null)
					if typeof(indexValue) != TYPE_INT or int(indexValue) < 1:
						errors.append(prefix + "indexed_shift index must be an integer >= 1")
					elif seenIndexes.has(int(indexValue)):
						errors.append(prefix + "indexed_shift duplicate index %d" % int(indexValue))
					else:
						seenIndexes[int(indexValue)] = true
					var amountValue = shift.get("amount", null)
					if typeof(amountValue) != TYPE_INT or int(amountValue) == 0:
						errors.append(prefix + "indexed_shift amount must be a non-zero integer")
		"numeric_roll":
			for keyValue in effect:
				if !["kind", "min", "max", "independent", "persist", "numericOnly"].has(str(keyValue)):
					errors.append(prefix + "numeric_roll has unknown key '%s'" % str(keyValue))
			var minRoll = effect.get("min", null)
			var maxRoll = effect.get("max", null)
			if typeof(minRoll) != TYPE_INT or typeof(maxRoll) != TYPE_INT or int(minRoll) != 0 or int(maxRoll) != 3:
				errors.append(prefix + "numeric_roll must roll the inclusive range 0-3")
			if effect.get("independent", null) != true:
				errors.append(prefix + "numeric_roll must set independent true")
			if effect.get("persist", null) != true:
				errors.append(prefix + "numeric_roll must set persist true")
		_:
			errors.append(prefix + "unsupported cigarette cylinder effect kind '%s'" % effectKind)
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
