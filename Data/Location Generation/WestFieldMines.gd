extends Node


var generationVariables = {
	"tileset": 1,
	"trees": "Mushroom",
	"chunkSize": Vector2i(32, 64),
	"entryChunk": Vector2i.ZERO,
	"entryBorder": "top",
	"definitionId": "WestFieldMines",
	"inputSetId": "West Field Mines",
	"events": {
		"chance": 35,
		"shootoutChance": 25,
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
		"open shaft": { "treeChance": 60, "bushChance": 15, "clearingChance": 25, "largeBushChance": 25 },
		"ore vein": { "treeChance": 70, "bushChance": 10, "clearingChance": 20, "largeBushChance": 20 },
		"stream": { "treeChance": 45, "bushChance": 15, "clearingChance": 40, "largeBushChance": 15 },
		"bandit camp": { "treeChance": 50, "bushChance": 25, "clearingChance": 25, "largeBushChance": 20 },
	},
	"vegetationPresentation": {
		"mushroom": { "spriteType": "Outdoor Objects", "spriteOffset": Vector2(0, -36), "collider": "tree", "reveal": true },
		"rock": { "spriteType": "Outdoor Objects", "spriteOffset": Vector2(0, -12), "collider": "bush", "reveal": true },
		"flower": { "spriteType": "Outdoor Objects", "spriteOffset": Vector2.ZERO, "collider": "none", "reveal": false },
	},
}

var chunkGenerationTypes = {
	"chance": {
		"open shaft": 40,
		"ore vein": 35,
		"stream": 15,
		"bandit camp": 10
	},
	"types": {
		"open shaft": {
			"getOpenBorderTiles": null,
			"connectBorderEntrances": null,
			"randomizeTileToTile": {
				"fromTileType": 2,
				"toTileType": 1,
				"tileChance": 20
			},
			"transformOpenBordersToTiles": null,
			"fillVisibleEmptyTiles": null,
			"recordVegetation": null,
			"addInteractables": [
				{
					"name": "Mining",
					"type": "Gold Rush",
					"count": [2, 5],
					"tileType": "ground"
				}
			]
		},
		"ore vein": {
			"generateFromNoiseMap": {
				"noiseMap": load("res://Location/Location Generation/Noise Maps/WestFieldMinesRocks.tres"),
				"noiseCutoff": 0.3
			},
			"cleanUpTile": {
				"fromTile": 2,
				"toTile": 1,
				"areaSize": 3
			},
			"getOpenBorderTiles": null,
			"connectBorderEntrances": null,
			"randomizeTileToTile": {
				"fromTileType": 2,
				"toTileType": 1,
				"tileChance": 10
			},
			"transformOpenBordersToTiles": null,
			"fillVisibleEmptyTiles": null,
			"recordVegetation": null,
			"addInteractables": [
				{
					"name": "Mining",
					"type": "Gold Rush",
					"count": [3, 7],
					"tileType": "ground"
				}
			]
		},
		"stream": {
			"generateFromNoiseMap": {
				"noiseMap": load("res://Location/Location Generation/Noise Maps/WestFieldMinesRocks.tres"),
				"noiseCutoff": 0.15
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
				{
					"name": "Panning",
					"type": "Gold Rush",
					"count": [1, 3],
					"tileType": "ground"
				}
			]
		},
		"bandit camp": {
			"getOpenBorderTiles": null,
			"connectBorderEntrances": null,
			"randomizeTileToTile": {
				"fromTileType": 2,
				"toTileType": 1,
				"tileChance": 25
			},
			"transformOpenBordersToTiles": null,
			"fillVisibleEmptyTiles": null,
			"recordVegetation": null,
			"addInteractables": [
				{
					"name": "Robbing",
					"type": "Gold Rush",
					"count": [1, 2],
					"tileType": "ground"
				}
			]
		}
	}
}
