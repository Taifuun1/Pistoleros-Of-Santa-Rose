extends Node2D

var tileCount
var tiles = [Vector2i(0, 0)]
var borderTiles = [Vector2i(0, 0)]


## Builds the logical chunk layout for one generated Location.
## @param definitionId authored generation definition id.
## @param rng session-local generator; the layout is part of the session seed.
func generateMapLayout(definitionId: String = "ClearwaterGrove", rng: RandomNumberGenerator = null) -> Array:
	var generator := rng
	if generator == null:
		generator = RandomNumberGenerator.new()
		generator.randomize()
	match definitionId:
		"ClearwaterGrove", "Clearwater Grove":
			createClearwaterGroveMapLayout(generator)

	for tile in tiles:
		$TileMap.set_cell(0, tile, 0, Vector2i(0, 0))

	$TileMap.initAStarGrid()
	var newTiles = []
	for tile in tiles:
		if !$TileMap.astarGridNode.get_id_path(Vector2i(0, 0), tile).is_empty():
			newTiles.append(tile)
	tiles = newTiles

	$TileMap.clear()

	return tiles.duplicate()


func createClearwaterGroveMapLayout(rng: RandomNumberGenerator):
	tileCount = 75
	while tileCount > 0:
		var expandedTile = borderTiles[rng.randi() % borderTiles.size()]
		var expandedTileHorizontal = expandedTile.x
		if expandedTile.x == 0:
			expandedTileHorizontal = 1
		if rng.randi() % abs(expandedTileHorizontal) == 0:
			var newTiles = [
				expandedTile + Vector2i(1, 0),
				expandedTile + Vector2i(-1, 0),
				expandedTile + Vector2i(0, 1)
			]
			for newTile in newTiles:
				if !tiles.has(newTile):
					tiles.append(newTile)
					borderTiles.append(newTile)
					tileCount -= 1
				borderTiles.erase(expandedTile)
		else:
			var newTile = expandedTile + Vector2i(0, 1)
			if !tiles.has(newTile):
				tiles.append(newTile)
				borderTiles.append(newTile)
				tileCount -= 1
			borderTiles.erase(expandedTile)
