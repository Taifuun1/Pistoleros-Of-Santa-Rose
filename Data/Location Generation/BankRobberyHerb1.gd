extends Node

## Bank Robbery herb-trail generation definition 1
## (Docs/System Design/Iterative/Generated Location Polish.md §5.5).
##
## Shares Clearwater Grove's WFC input set and model; the small authored layout
## keeps the expedition slice at 24x48 until the Phase E chunk conversion.

var generationVariables = {
	"tileset": 0,
	"trees": "Birch",
	"chunkSize": Vector2i(24, 48),
	"entryChunk": Vector2i.ZERO,
	"entryBorder": "top",
	"definitionId": "BankRobberyHerb1",
	"inputSetId": "Clearwater Grove",
	"herbId": "golden_alexander",
	"ensureInteractableCapacity": true,
	"layout": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)],
	"vegetation": {
		"trees": { "type": "Outdoor Objects", "sprites": ["Birch1", "Birch2", "Birch3", "Birch4"] },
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
					"name": "Golden Alexander",
					"herbId": "golden_alexander",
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
					"name": "Golden Alexander",
					"herbId": "golden_alexander",
					"type": "Herbs",
					"count": [4, 6],
					"tileType": "ground"
				}
			]
		}
	}
}
