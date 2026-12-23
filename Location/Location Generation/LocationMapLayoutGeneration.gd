extends Node2D

const CLEARWATER_GROVE_DEFINITIONS := [
	"ClearwaterGrove", "Clearwater Grove", "BankRobberyHerb",
	"BankRobberyHerb1", "BankRobberyHerb2", "BankRobberyHerb3",
]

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
	tiles = [Vector2i(0, 0)]
	borderTiles = [Vector2i(0, 0)]
	tileCount = 0
	var generatedLayout: Array = generateLayoutForDefinition(definitionId, generator)
	if !generatedLayout.is_empty():
		tiles = generatedLayout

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


## Pure layout generation for a definition; empty when the definition authors
## its own layout or has no layout generator.
## @param definitionId authored generation definition id.
## @param rng session-local generator.
static func generateLayoutForDefinition(definitionId: String, rng: RandomNumberGenerator) -> Array:
	if CLEARWATER_GROVE_DEFINITIONS.has(definitionId):
		return buildClearwaterGroveLayout(rng)
	return []


## Pure deterministic Clearwater Grove layout for one session RNG.
## @param rng session-local generator seeded for the layout purpose.
static func buildClearwaterGroveLayout(rng: RandomNumberGenerator) -> Array:
	var generatedTiles := [Vector2i(0, 0)]
	var frontier := [Vector2i(0, 0)]
	var remaining := 75
	while remaining > 0 and !frontier.is_empty():
		var expandedTile: Vector2i = frontier[rng.randi() % frontier.size()]
		var expandedHorizontal: int = expandedTile.x
		if expandedTile.x == 0:
			expandedHorizontal = 1
		if rng.randi() % absi(expandedHorizontal) == 0:
			var newTiles := [
				expandedTile + Vector2i(1, 0),
				expandedTile + Vector2i(-1, 0),
				expandedTile + Vector2i(0, 1)
			]
			for newTile in newTiles:
				if !generatedTiles.has(newTile):
					generatedTiles.append(newTile)
					frontier.append(newTile)
					remaining -= 1
				frontier.erase(expandedTile)
		else:
			var newTile: Vector2i = expandedTile + Vector2i(0, 1)
			if !generatedTiles.has(newTile):
				generatedTiles.append(newTile)
				frontier.append(newTile)
				remaining -= 1
			frontier.erase(expandedTile)
	return generatedTiles


func createClearwaterGroveMapLayout(rng: RandomNumberGenerator):
	tiles = buildClearwaterGroveLayout(rng)
	borderTiles = []
	tileCount = 0
