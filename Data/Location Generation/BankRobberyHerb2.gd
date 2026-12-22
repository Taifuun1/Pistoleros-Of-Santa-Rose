extends Node

## Bank Robbery herb-trail generation definition 2
## (Docs/System Design/Iterative/Generated Location Polish.md §5.5).
##
## Shares Clearwater Grove's WFC input set and model; the small authored layout
## keeps the expedition slice compact while using the same 32x64 chunk size.

var generationVariables = {
	"tileset": 0,
	"trees": "Birch",
	"chunkSize": Vector2i(32, 64),
	"entryChunk": Vector2i.ZERO,
	"entryBorder": "top",
	"definitionId": "BankRobberyHerb2",
	"inputSetId": "Clearwater Grove",
	"events": {
		"chance": 50,
		"shootoutChance": 25,
	},
	"herbId": "st_johns_wort",
	"ensureInteractableCapacity": true,
	"layout": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)],
	"vegetationDefaults": {
		"treeKind": "tree", "bushKind": "bush", "largeBushKind": "large_bush", "flowerKind": "flower",
		"treeSprites": ["Birch1", "Birch2", "Birch3", "Birch4"],
		"bushSprites": ["Bush1", "Bush2", "Bush3", "Bush4"],
		"largeBushSprites": ["BushLarge1", "BushLarge2", "BushLarge3", "BushLarge4"],
		"flowerSprites": ["FlowerSmallBlue", "FlowerSmallPink", "FlowerSmallYellow", "FlowerSmallViolet"],
	},
	"vegetationByArchetype": {
		"forest": { "treeChance": 55, "bushChance": 20, "clearingChance": 25, "largeBushChance": 20, "flowerChance": 8 },
		"sparse forest": { "treeChance": 35, "bushChance": 20, "clearingChance": 45, "largeBushChance": 20, "flowerChance": 12 },
	},
	"vegetationPresentation": {
		"tree": { "spriteType": "Outdoor Objects", "spriteOffset": Vector2(0, -36), "collider": "tree", "reveal": true },
		"bush": { "spriteType": "Outdoor Objects", "spriteOffset": Vector2(0, -8), "collider": "none", "reveal": false },
		"large_bush": { "spriteType": "Outdoor Objects", "spriteOffset": Vector2(0, -16), "collider": "bush", "reveal": true },
		"flower": { "spriteType": "Outdoor Objects", "spriteOffset": Vector2.ZERO, "collider": "none", "reveal": false },
	},
}

var chunkGenerationTypes = {
	"chance": {
		"forest": 50,
		"sparse forest": 50
	},
	"types": {
		"forest": {
			"generateFromNoiseMap": {
				"noiseMap": load("res://Location/Location Generation/Noise Maps/ClearwaterGroveLakes.tres"),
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
				{
					"name": "St. Johns Wort",
					"herbId": "st_johns_wort",
					"type": "Herbs",
					"count": [4, 6],
					"tileType": "ground"
				}
			]
		},
		"sparse forest": {
			"generateFromNoiseMap": {
				"noiseMap": load("res://Location/Location Generation/Noise Maps/ClearwaterGroveLakes.tres"),
				"noiseCutoff": 0.35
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
				{
					"name": "St. Johns Wort",
					"herbId": "st_johns_wort",
					"type": "Herbs",
					"count": [4, 6],
					"tileType": "ground"
				}
			]
		}
	}
}
