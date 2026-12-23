extends Node


var generationVariables = {
	"tileset": 1,
	"trees": "Mushroom",
	"chunkSize": Vector2i(32, 64),
	"entryChunk": Vector2i.ZERO,
	"entryBorder": "top",
	"definitionId": "DonnafolkCave",
	"inputSetId": "Donnafolk Cave",
	"events": {
		"chance": 100,
		"shootoutChance": 100,
		"directShootoutChance": 10,
	},
	"vegetationDefaults": {
		"treeKind": "mushroom",
		"bushKind": "rock",
		"largeBushKind": "rock",
		"flowerKind": "flower",
		"treeSprites": ["Mushroom1", "Mushroom2", "Mushroom3", "Mushroom4"],
		"bushSprites": ["Rocks", "Rocks2", "Rocks3"],
		"largeBushSprites": ["Rocks", "Rocks2", "Rocks3"],
		"flowerSprites": [],
	},
	"vegetationByArchetype": {
		"stalagmites": { "treeChance": 65, "bushChance": 15, "clearingChance": 20, "largeBushChance": 30 },
		"dry stalagmites": { "treeChance": 45, "bushChance": 20, "clearingChance": 35, "largeBushChance": 25 },
		"mushrooms": { "treeChance": 70, "bushChance": 10, "clearingChance": 20, "largeBushChance": 20 },
		"lakes": { "treeChance": 40, "bushChance": 15, "clearingChance": 45, "largeBushChance": 15 },
	},
	"vegetationPresentation": {
		"mushroom": { "spriteType": "Outdoor Objects", "spriteOffset": Vector2(0, -36), "collider": "tree", "reveal": true },
		"rock": { "spriteType": "Outdoor Objects", "spriteOffset": Vector2(0, -12), "collider": "bush", "reveal": true },
		"flower": { "spriteType": "Outdoor Objects", "spriteOffset": Vector2.ZERO, "collider": "none", "reveal": false },
	},
}

var chunkGenerationTypes = {
	"chance": {
		"dry stalagmites": 30,
		"stalagmites": 20,
		"mushrooms": 40,
		"lakes": 10
	},
	"types": {
		"stalagmites": {
			"generateFromNoiseMap": {
				"noiseMap": load("res://Location/Location Generation/Noise Maps/DonnafolkCaveLakes.tres"),
				"noiseCutoff": 0.35
			},
			"getOpenBorderTiles": null,
			"connectBorderEntrances": null,
			"randomizeTileToTile": {
				"fromTileType": 2,
				"toTileType": 1,
				"tileChance": 15
			},
			"transformOpenBordersToTiles": null,
			"fillVisibleEmptyTiles": null,
			"recordVegetation": null,
			"addInteractables": [
				#{
					#"name": "Golden Alexander",
					#"type": "Flowers",
					#"count": [3, 13],
					#"tileType": "ground"
				#}
			]
		},
		"dry stalagmites": {
			"getOpenBorderTiles": null,
			"connectBorderEntrances": null,
			"randomizeTileToTile": {
				"fromTileType": 2,
				"toTileType": 1,
				"tileChance": 15
			},
			"transformOpenBordersToTiles": null,
			"fillVisibleEmptyTiles": null,
			"recordVegetation": null,
			"addInteractables": [
				#{
					#"name": "Golden Alexander",
					#"type": "Flowers",
					#"count": [3, 13],
					#"tileType": "ground"
				#}
			]
		},
		"mushrooms": {
			"generateFromNoiseMap": {
				"noiseMap": load("res://Location/Location Generation/Noise Maps/DonnafolkCaveLakes.tres"),
				"noiseCutoff": 0.25
			},
			"cleanUpTile": {
				"fromTile": 2,
				"toTile": 1,
				"areaSize": 4
			},
			"getOpenBorderTiles": null,
			"connectBorderEntrances": null,
			"randomizeTileToTile": {
				"fromTileType": 2,
				"toTileType": 1,
				"tileChance": 15
			},
			"transformOpenBordersToTiles": null,
			"fillVisibleEmptyTiles": null,
			"recordVegetation": null,
			"addInteractables": [
				#{
					#"name": "Golden Alexander",
					#"type": "Flowers",
					#"count": [3, 13],
					#"tileType": "ground"
				#}
			]
		},
		"lakes": {
			"generateFromNoiseMap": {
				"noiseMap": load("res://Location/Location Generation/Noise Maps/DonnafolkCaveLakes.tres"),
				"noiseCutoff": 0.1
			},
			"cleanUpTile": {
				"fromTile": 2,
				"toTile": 1,
				"areaSize": 2
			},
			"getOpenBorderTiles": null,
			"connectBorderEntrances": null,
			"randomizeTileToTile": {
				"fromTileType": 2,
				"toTileType": 1,
				"tileChance": 15
			},
			"transformOpenBordersToTiles": null,
			"fillVisibleEmptyTiles": null,
			"recordVegetation": null,
			"addInteractables": [
				#{
					#"name": "Golden Alexander",
					#"type": "Flowers",
					#"count": [3, 13],
					#"tileType": "ground"
				#}
			]
		}
	}
}
