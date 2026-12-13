extends ChunkProcessorBase

## Session-local RNG and chunk identity for deterministic post-processing.
var rng: RandomNumberGenerator = null
var session = null
var chunkSize := Vector2i(24, 48)

var selectedOpenBorderTiles = {
	"left": [],
	"right": [],
	"top": [],
	"bottom": []
}
var nonSelectedOpenBorderTiles = {
	"left": [],
	"right": [],
	"top": [],
	"bottom": []
}


## Clears per-chunk post-processing state. Every record belongs to one chunk, so
## nothing may leak into the next chunk of the same generator instance.
func resetChunkState() -> void:
	selectedOpenBorderTiles = { "left": [], "right": [], "top": [], "bottom": [] }
	nonSelectedOpenBorderTiles = { "left": [], "right": [], "top": [], "bottom": [] }


func _randi() -> int:
	return rng.randi() if rng != null else randi()


func _randiRange(from: int, to: int) -> int:
	if to <= from:
		return from
	return from + (_randi() % (to - from + 1))


func _sessionKey() -> String:
	return str(session.instanceId) if session != null else "unbound"


func _hasLogicalChunk(chunk: Vector2i) -> bool:
	if session != null and session.has_method("hasChunk"):
		return session.hasChunk(chunk)
	return $"../../LocationMapLayoutGeneration".tiles.has(chunk)


func _cellOrder(a: Vector2i, b: Vector2i) -> bool:
	if a.y != b.y:
		return a.y < b.y
	return a.x < b.x


## Candidate tiles in a stable order, so seeded draws never depend on dictionary
## insertion order.
func _sortedCells(tiles: Dictionary) -> Array:
	var cells := []
	for cell in tiles:
		var cellPosition: Vector2i = cell
		cells.append(cellPosition)
	cells.sort_custom(_cellOrder)
	return cells


func generateFromNoiseMap(parameters):
	# The authored noise resource is shared between chunks; a per-chunk copy keeps
	# the seeded draw local and worker-safe.
	var noise: FastNoiseLite = parameters.noiseMap.duplicate()
	noise.seed = _randi()
	var tilePosition = $"..".local_to_map(Vector2i(0, 0))
	for x in range(24):
		for y in range(48):
			var noiseValue = noise.get_noise_2d(tilePosition.x + x, tilePosition.y + y)

			var tile = 1
			if noiseValue > parameters.noiseCutoff:
				tile = 0

			if tile == 0:
				$"..".generatedChunk.tiles[Vector2i(x, y)] = tile

func getOpenBorderTiles():
	var openBorderTiles = {
		"left": [],
		"right": [],
		"top": [],
		"bottom": []
	}
	var tilesOpen = false
	var firstOpenTile = null
	
	for x in range(2, WaveFunctionCollapse.gridSize.x - 2):
		for y in range(2):
			if $"..".generatedChunk.tiles[Vector2i(x, y)] == 1:
				if !tilesOpen:
					firstOpenTile = 2 * x + y
					tilesOpen = true
			elif tilesOpen:
				openBorderTiles.top.append(
					{
						"firstOpenTile": firstOpenTile,
						"lastOpenTile": 2 * x + y - 1,
						"halfwayPoint": calculateHalfwayPoint("top", firstOpenTile + (((2 * x + y - 1) - firstOpenTile) / 2))
					}
				)
				firstOpenTile = null
				tilesOpen = false
	
	for x in range(2, WaveFunctionCollapse.gridSize.x - 2):
		for y in range(2):
			if $"..".generatedChunk.tiles[Vector2i(x, 46 + y)] == 1:
				if !tilesOpen:
					firstOpenTile = 2 * x + y
					tilesOpen = true
			elif tilesOpen:
				openBorderTiles.bottom.append(
					{
						"firstOpenTile": firstOpenTile,
						"lastOpenTile": 2 * x + y - 1,
						"halfwayPoint": calculateHalfwayPoint("bottom", firstOpenTile + (((2 * x + y - 1) - firstOpenTile) / 2))
					}
				)
				firstOpenTile = null
				tilesOpen = false
	
	for y in range(4, WaveFunctionCollapse.gridSize.y - 4):
		if $"..".generatedChunk.tiles[Vector2i(0, y)] == 1:
			if !tilesOpen:
				firstOpenTile = y
				tilesOpen = true
		elif tilesOpen:
			openBorderTiles.left.append(
				{
					"firstOpenTile": firstOpenTile,
					"lastOpenTile": y - 1,
					"halfwayPoint": calculateHalfwayPoint("left", firstOpenTile + ((y - 1 - firstOpenTile) / 2))
				}
			)
			firstOpenTile = null
			tilesOpen = false
	
	for y in range(4, WaveFunctionCollapse.gridSize.y - 4):
		if $"..".generatedChunk.tiles[Vector2i(23, y)] == 1:
			if !tilesOpen:
				firstOpenTile = y
				tilesOpen = true
		elif tilesOpen:
			openBorderTiles.right.append(
				{
					"firstOpenTile": firstOpenTile,
					"lastOpenTile": y - 1,
					"halfwayPoint": calculateHalfwayPoint("right", firstOpenTile + ((y - 1 - firstOpenTile) / 2))
				}
			)
			firstOpenTile = null
			tilesOpen = false
	
	nonSelectedOpenBorderTiles = openBorderTiles.duplicate(true)
	
	for border in openBorderTiles:
		var newBorder = []
		for openBorder in openBorderTiles[border]:
			if openBorder.lastOpenTile - openBorder.firstOpenTile >= 2:
				newBorder.append(openBorder)
		openBorderTiles[border] = newBorder
	
	for border in openBorderTiles:
		if !_hasLogicalChunk($"..".generatedChunkPosition + HelperVariables.cardinalDirections[border]):
			selectedOpenBorderTiles[border] = null
			continue
		if openBorderTiles[border].is_empty():
			openBorderTiles[border].append(generateOpenBorder(border))
		selectedOpenBorderTiles[border] = openBorderTiles[border][_randi() % openBorderTiles[border].size()]
	
	if $"..".generatedChunkPosition == Vector2i(0, 0):
		selectedOpenBorderTiles.top = {
			"firstOpenTile": 22,
			"lastOpenTile": 25,
			"halfwayPoint": Vector2i(11, 1)
		}
		$"..".generatedChunk.tiles[Vector2i(11, 0)] = 1
		$"..".generatedChunk.tiles[Vector2i(11, 1)] = 1
		$"..".generatedChunk.tiles[Vector2i(12, 0)] = 1
		$"..".generatedChunk.tiles[Vector2i(12, 1)] = 1

func connectBorderEntrances():
	$"..".initPathfindingAstarNode($"..".generatedChunk.tiles)
	$"..".initWeightedAstarNode($"..".generatedChunk.tiles)
	for openBorder in selectedOpenBorderTiles:
		for otherOpenBorder in selectedOpenBorderTiles:
			if (
				openBorder != otherOpenBorder and
				(
					(
						$"..".generatedChunkPosition == Vector2i(0, 0) and
						openBorder == "top"
					) or
					_hasLogicalChunk($"..".generatedChunkPosition + HelperVariables.cardinalDirections[openBorder])
				) and
				_hasLogicalChunk($"..".generatedChunkPosition + HelperVariables.cardinalDirections[otherOpenBorder]) and
				$"..".calculatePath($"..".pathfindingAstarNode, selectedOpenBorderTiles[openBorder].halfwayPoint, selectedOpenBorderTiles[otherOpenBorder].halfwayPoint).is_empty()
				#$"..".calculatePath($"..".pathfindingAstarNode, selectedOpenBorderTiles[openBorder].halfwayPoint, selectedOpenBorderTiles[otherOpenBorder].halfwayPoint, $"..".generatedChunk.tiles[selectedOpenBorderTiles[openBorder].halfwayPoint], $"..".generatedChunk.tiles[selectedOpenBorderTiles[otherOpenBorder].halfwayPoint]).is_empty()
			):
				connectBorderEntrance(selectedOpenBorderTiles[openBorder].halfwayPoint, selectedOpenBorderTiles[otherOpenBorder].halfwayPoint)

func connectBorderEntrance(openBorder, otherOpenBorder):
	var path = $"..".calculatePath($"..".weightedAstarNode, openBorder, otherOpenBorder)
	#var path = $"..".calculatePath($"..".weightedAstarNode, openBorder, otherOpenBorder, $"..".generatedChunk.tiles[openBorder], $"..".generatedChunk.tiles[otherOpenBorder])
	for tile in path:
		var tileI = Vector2i(tile.x, tile.y)
		$"..".generatedChunk.tiles[tileI] = 1
		# The weighted graph already contains every tile; update the carved path's
		# cost in place. Likewise, grow the walkable graph by only the new path
		# instead of rebuilding both 1,152-node graphs after every connection.
		$"..".weightedAstarNode.set_point_weight_scale($"..".id(tileI), 1.0)
		$"..".addWalkablePoint($"..".pathfindingAstarNode, tileI)

func fillVisibleEmptyTiles():
	for border in $"..".generatedChunk.openBorders:
		if $"..".generatedChunk.openBorders[border] != null:
			for tile in $"..".generatedChunk.openBorders[border].tiles:
				if border == "top" or border == "bottom":
					for index in range(1, 5):
						$"..".generatedChunk.tiles[tile + (HelperVariables.cardinalDirections[border] * index)] = 1
				else:
					for index in range(1, 3):
						$"..".generatedChunk.tiles[tile + (HelperVariables.cardinalDirections[border] * index)] = 1
	
	for x in range(-2, WaveFunctionCollapse.gridSize.x + 2):
		for y in range(-4, WaveFunctionCollapse.gridSize.y + 4):
			if (
				!$"..".generatedChunk.tiles.has(Vector2i(x, y)) and
				!isTileInOpenBorder(Vector2i(x, y))
			):
				$"..".generatedChunk.tiles[Vector2i(x, y)] = 2

func countTileTypes():
	for x in WaveFunctionCollapse.gridSize.x:
		for y in WaveFunctionCollapse.gridSize.y:
			if $"..".generatedChunk.tiles[Vector2i(x, y)] == 0:
				$"..".tileTypes.water.append(Vector2i(x, y))
			elif $"..".generatedChunk.tiles[Vector2i(x, y)] == 1:
				$"..".tileTypes.grass.append(Vector2i(x, y))
			elif $"..".generatedChunk.tiles[Vector2i(x, y)] == 2:
				$"..".tileTypes.forest.append(Vector2i(x, y))

func addInteractables(interactables):
	var placed: Dictionary = $"..".generatedChunk.get("interactables", {})
	var used := {}
	for record in placed.values():
		used[record.tile] = true
	var chunkKey := GeneratedLocationSession.cellKey($"..".generatedChunkPosition)
	for interactable in interactables:
		var amount := _randiRange(int(interactable.count[0]), int(interactable.count[1]))
		var candidates := _interactableCandidates(interactable.tileType, used)
		if candidates.is_empty():
			continue
		_shuffle(candidates)
		var chosen: Array = candidates.slice(0, mini(amount, candidates.size()))
		chosen.sort_custom(_cellOrder)
		for tileValue in chosen:
			var tile: Vector2i = tileValue
			used[tile] = true
			var sourceId := "%s|%s|%d,%d" % [_sessionKey(), chunkKey, tile.x, tile.y]
			placed[sourceId] = {
				"tile": tile,
				"name": interactable.name,
				"type": interactable.type,
				"definitionId": interactable.name,
				"harvested": false,
			}
	$"..".generatedChunk.interactables = placed


## Ground tiles a generated interactable may occupy, in a stable order. Border
## bands and open-border tiles stay clear so edges and arrivals remain passable.
func _interactableCandidates(tileType: String, used: Dictionary) -> Array:
	var tiles: Dictionary = $"..".generatedChunk.tiles
	var allowedTile := 1
	if tileType == "water":
		allowedTile = 0
	elif tileType == "trees":
		allowedTile = 2
	var candidates := []
	for x in range(1, chunkSize.x - 1):
		for y in range(2, chunkSize.y - 2):
			var cell := Vector2i(x, y)
			if used.has(cell) or isTileInOpenBorder(cell):
				continue
			if int(tiles.get(cell, -1)) != allowedTile:
				continue
			candidates.append(cell)
	return candidates


func _shuffle(values: Array) -> void:
	for index in range(values.size() - 1, 0, -1):
		var swapIndex := _randi() % (index + 1)
		var held = values[index]
		values[index] = values[swapIndex]
		values[swapIndex] = held


## Records the vegetation selection once, so rendering never draws random values.
## Every semantic tree tile becomes one blocking tree record; the sprite identity
## is part of the chunk state and therefore survives revisits.
func recordVegetation(parameters = null):
	var vegetationRules = parameters
	if !(vegetationRules is Dictionary):
		vegetationRules = $"..".generationVariables.get("vegetation", {})
	if !(vegetationRules is Dictionary):
		$"..".generatedChunk.vegetation = []
		return
	var treeDefinition: Dictionary = vegetationRules.get("trees", {})
	var sprites: Array = treeDefinition.get("sprites", [])
	var chunkKey := GeneratedLocationSession.cellKey($"..".generatedChunkPosition)
	var tiles: Dictionary = $"..".generatedChunk.tiles
	var vegetation := []
	for cellValue in _sortedCells(tiles):
		if int(tiles[cellValue]) != 2:
			continue
		var cell: Vector2i = cellValue
		var spriteName := ""
		if !sprites.is_empty():
			spriteName = str(sprites[_randi() % sprites.size()])
		vegetation.append({
			"id": "%s|%s|%d,%d" % [_sessionKey(), chunkKey, cell.x, cell.y],
			"tile": cell,
			"kind": "tree",
			"sprite": spriteName,
			"blocking": true,
		})
	$"..".generatedChunk.vegetation = vegetation

func transformOpenBordersToTiles():
	var borderTiles = {
		"left": [],
		"right": [],
		"top": [],
		"bottom": []
	}
	for openBorder in selectedOpenBorderTiles:
		if selectedOpenBorderTiles[openBorder] == null:
			borderTiles[openBorder] = null
			continue
		borderTiles[openBorder] = transformOpenBorderToTiles(openBorder, selectedOpenBorderTiles[openBorder])
	
	$"..".generatedChunk.openBorders = borderTiles

func generateOpenBorder(border):
	var openBorder = {}
	var tiles = []
	
	if border == "left" or border == "right":
		var firstOpenTile = Vector2i(0, (_randi() % (WaveFunctionCollapse.gridSize.y - 8)) + 4)
		if border == "right":
			firstOpenTile.x = 23
		openBorder = {
			"firstOpenTile": firstOpenTile.y,
			"lastOpenTile": firstOpenTile.y + 4,
			"halfwayPoint": firstOpenTile + Vector2i(0, 2)
		}
		for index in 4:
			tiles.append(Vector2i(firstOpenTile.x, firstOpenTile.y + index))
	else:
		var firstOpenTile = Vector2i((_randi() % (WaveFunctionCollapse.gridSize.x - 4)) + 2, 0)
		if border == "bottom":
			firstOpenTile.y = 46
		if firstOpenTile.x % 2 == 1:
			firstOpenTile.y += 1
			tiles.append(Vector2i(firstOpenTile.x / 2, firstOpenTile.y))
			tiles.append(Vector2i(firstOpenTile.x / 2 + 1, firstOpenTile.y - 1))
			tiles.append(Vector2i(firstOpenTile.x / 2 + 1, firstOpenTile.y))
			tiles.append(Vector2i(firstOpenTile.x / 2 + 2, firstOpenTile.y - 1))
		else:
			for x in 2:
				for y in 2:
					tiles.append(Vector2i(firstOpenTile.x / 2 + x, firstOpenTile.y + y))
		openBorder = {
			"firstOpenTile": firstOpenTile.x,
			"lastOpenTile": firstOpenTile.x + 4,
			"halfwayPoint": Vector2i(firstOpenTile.x / 2, firstOpenTile.y)
		}
	
	for tile in tiles:
		$"..".generatedChunk.tiles[tile] = 1
	
	return openBorder

func transformOpenBorderToTiles(border, tiles):
	var openBorder = {}
	
	var firstOpenTile = Vector2i(0, 0)
	var lastOpenTile = Vector2i(0, 0)
	
	var topLeft = Vector2i(0, 0)
	var bottomLeft = Vector2i(0, 0)
	var bottomRight = Vector2i(0, 0)
	var topRight = Vector2i(0, 0)
	
	var borderTiles = []
	
	if border == "left" or border == "right":
		firstOpenTile = Vector2i(0, tiles.firstOpenTile)
		lastOpenTile = Vector2i(0, tiles.lastOpenTile)
		
		if border == "right":
			firstOpenTile.x = 23
		
		for y in range(tiles.firstOpenTile, tiles.firstOpenTile + tiles.lastOpenTile - tiles.firstOpenTile + 1):
			borderTiles.append(Vector2i(firstOpenTile.x, y))
		
		if border == "left":
			if tiles.firstOpenTile % 2 == 1:
				topLeft.x += -0.5
				topRight.x += -0.5
			if tiles.lastOpenTile % 2 == 1:
				bottomLeft.x += -0.5
				bottomRight.x += -0.5
			
			topLeft.x += -3
			
			bottomLeft.x += -3
			bottomLeft.y = lastOpenTile.y - firstOpenTile.y
			
			bottomRight.x += -2
			bottomRight.y = lastOpenTile.y - firstOpenTile.y
			
			topRight.x += -2
		elif border == "right":
			if tiles.firstOpenTile % 2 == 1:
				topLeft.x = 0.5
				bottomLeft.x = 0.5
			if tiles.lastOpenTile % 2 == 1:
				topRight.x = 0.5
				bottomRight.x = 0.5
			
			topLeft.x += 2
			
			bottomLeft.x += 2
			bottomLeft.y = lastOpenTile.y - firstOpenTile.y
			
			bottomRight.x += 1
			bottomRight.y = lastOpenTile.y - firstOpenTile.y
			
			topRight.x += 1
	else:
		firstOpenTile.x = tiles.firstOpenTile / 2
		lastOpenTile.x = tiles.lastOpenTile / 2
		
		if border == "bottom":
			firstOpenTile.y = 46
		if firstOpenTile.x % 2 == 1:
			firstOpenTile.y += 1
		if lastOpenTile.x % 2 == 1:
			lastOpenTile.y += 1
		
		if border == "top":
			if firstOpenTile.x % 2 == 1:
				topLeft.x += -0.5
				topLeft.y += -1
				bottomLeft.x = -0.5
				bottomLeft.y += -1
			if lastOpenTile.x % 2 == 1:
				topRight.x = -0.5
				topRight.y += -1
				bottomRight.x = -0.5
				bottomRight.y += -1
			
			topLeft.y += 2 * -1
			
			bottomLeft.y += -1
			
			bottomRight.x += lastOpenTile.x - firstOpenTile.x
			bottomRight.y = -1
			
			topRight.x += lastOpenTile.x - firstOpenTile.x
			topRight.y += 2 * -1
			
			for x in range(firstOpenTile.x, firstOpenTile.x + lastOpenTile.x - firstOpenTile.x + 1):
				for y in 2:
					borderTiles.append(Vector2i(x, y))
		
		if border == "bottom":
			if firstOpenTile.x % 2 == 1:
				topLeft.x += -0.5
				topRight.x += -0.5
				bottomLeft.x += -0.5
			else:
				bottomLeft.x += 0.5
			if lastOpenTile.x % 2 == 1:
				bottomLeft.x += -0.5
				bottomRight.x += -0.5
			
			topLeft.y += 3 * 1
			
			bottomLeft.y += 4 * 1
			
			topRight.x += lastOpenTile.x - firstOpenTile.x
			topRight.y += 3 * 1
			
			bottomRight.x += lastOpenTile.x - firstOpenTile.x
			bottomRight.y += 4 * 1
			
			for x in range(firstOpenTile.x, firstOpenTile.x + lastOpenTile.x - firstOpenTile.x + 1):
				for y in 2:
					borderTiles.append(Vector2i(x, 46 + y))
	
	openBorder = {
		"firstOpenTile": firstOpenTile,
		"lastOpenTile": lastOpenTile,
		"tiles": borderTiles,
		"halfwayTile": tiles.halfwayPoint
	}
	
	return openBorder

func randomizeTileToTile(parameters):
	for cell in _sortedCells($"..".generatedChunk.tiles):
		if $"..".generatedChunk.tiles[cell] == parameters.fromTileType and _randi() % 100 < parameters.tileChance:
			$"..".generatedChunk.tiles[cell] = parameters.toTileType

func cleanUpBorders():
	for y in range(0, WaveFunctionCollapse.gridSize.y):
		if (
			$"..".generatedChunk.tiles[Vector2i(0, y)] != 2 and
			(
				(
					$"..".generatedChunk.openBorders.left == null
				) or
				(
					$"..".generatedChunk.openBorders.left != null and
					!$"..".generatedChunk.openBorders.left.tiles.has(Vector2i(0, y))
				)
			)
		):
			$"..".generatedChunk.tiles[Vector2i(0, y)] = 2
	
	for y in range(0, WaveFunctionCollapse.gridSize.y):
		if (
			$"..".generatedChunk.tiles[Vector2i(23, y)] != 2 and
			(
				(
					$"..".generatedChunk.openBorders.right == null
				) or
				(
					$"..".generatedChunk.openBorders.right != null and
					!$"..".generatedChunk.openBorders.right.tiles.has(Vector2i(23, y))
				)
			)
		):
			$"..".generatedChunk.tiles[Vector2i(23, y)] = 2
	
	for x in range(0, WaveFunctionCollapse.gridSize.x):
		for y in range(2):
			if (
				$"..".generatedChunk.tiles[Vector2i(x, y)] != 2 and
				(
					(
						$"..".generatedChunk.openBorders.top == null
					) or
					(
						$"..".generatedChunk.openBorders.top != null and
						!$"..".generatedChunk.openBorders.top.tiles.has(Vector2i(x, y))
					)
				)
			):
				$"..".generatedChunk.tiles[Vector2i(x, y)] = 2
	
	for x in range(0, WaveFunctionCollapse.gridSize.x):
		for y in range(46, 48):
			if (
				$"..".generatedChunk.tiles[Vector2i(x, y)] != 2 and
				(
					(
						$"..".generatedChunk.openBorders.bottom == null
					) or
					(
						$"..".generatedChunk.openBorders.bottom != null and
						!$"..".generatedChunk.openBorders.bottom.tiles.has(Vector2i(x, y))
					)
				)
			):
				$"..".generatedChunk.tiles[Vector2i(x, y)] = 2

func cleanUpTile(parameters):
	# Track membership as a hash set while flood-filling. The old implementation
	# rescanned every previously discovered area for every tile and used Array.has
	# inside the flood fill, making this command quadratic (100+ ms for one
	# 24x48 chunk) and causing a visible main-thread hitch after every WFC solve.
	var visited := {}
	for x in range(24):
		for y in range(48):
			var start := Vector2i(x, y)
			if visited.has(start) or $"..".generatedChunk.tiles[start] != parameters.fromTile:
				continue

			var area := []
			var pending := [start]
			visited[start] = true
			while not pending.is_empty():
				var tile: Vector2i = pending.pop_back()
				area.append(tile)
				for adjacentTile in checkAdjacentTilesForTile(tile, [parameters.fromTile]):
					if visited.has(adjacentTile):
						continue
					visited[adjacentTile] = true
					pending.append(adjacentTile)

			if area.size() < parameters.areaSize:
				for tilePosition in area:
					$"..".generatedChunk.tiles[tilePosition] = parameters.toTile
