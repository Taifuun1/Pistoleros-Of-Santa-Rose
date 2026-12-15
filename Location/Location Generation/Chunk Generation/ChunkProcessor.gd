extends ChunkProcessorBase

## Session-local RNG and chunk identity for deterministic post-processing.
var rng: RandomNumberGenerator = null
var session = null
var chunkSize := Vector2i(24, 48)

## B3.5c-2 post-processing validation for this attempt.
var reachabilityValid := true
var reachabilityReason := ""
var reachableGround := {}
## Vector2i border name -> safe arrival tile; runtime chunk data, never saved.
var arrivalTiles := {}
var _reachabilityAnchor := Vector2i(-1, -1)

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
	reachabilityValid = true
	reachabilityReason = ""
	reachableGround = {}
	arrivalTiles = {}
	_reachabilityAnchor = Vector2i(-1, -1)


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

## Validates that every required opening and safe arrival belongs to one gameplay
## component. Called from addInteractables after the final ground transformations.
func validateReachability() -> bool:
	reachabilityValid = true
	reachabilityReason = ""
	reachableGround = {}
	arrivalTiles = {}
	var tiles: Dictionary = $"..".generatedChunk.tiles
	var anchors := []
	var openBorders: Dictionary = $"..".generatedChunk.get("openBorders", {})
	for border in openBorders:
		var openBorder = openBorders[border]
		if openBorder == null:
			continue
		for tileValue in openBorder.get("tiles", []):
			var tile := Vector2i(tileValue)
			if !anchors.has(tile):
				anchors.append(tile)
		var halfway := Vector2i(openBorder.get("halfwayTile", Vector2i(-1, -1)))
		if !anchors.has(halfway):
			anchors.append(halfway)
	if anchors.is_empty():
		return true
	anchors.sort_custom(_cellOrder)
	_reachabilityAnchor = anchors[0]
	reachableGround = Reachability.reachableGround(tiles, [anchors[0]])
	for anchor in anchors:
		if !reachableGround.has(anchor):
			return _failReachability("required border cell %s is not reachable from %s" % [str(anchor), str(anchors[0])])
	for border in openBorders:
		var openBorder = openBorders[border]
		if openBorder == null:
			continue
		var halfway := Vector2i(openBorder.get("halfwayTile", Vector2i(-1, -1)))
		var target := halfway + _borderInward(border) * Reachability.ARRIVAL_INSET
		var arrival := Reachability.nearestSafeArrival(reachableGround, target, tiles, chunkSize)
		if arrival.x < 0:
			return _failReachability("border %s has no safe reachable arrival near %s" % [border, str(target)])
		arrivalTiles[border] = arrival
	$"..".generatedChunk.arrivalTiles = arrivalTiles.duplicate()
	return true


func _failReachability(reason: String) -> bool:
	reachabilityValid = false
	if reachabilityReason.is_empty():
		reachabilityReason = reason
	return false


func _borderInward(border: String) -> Vector2i:
	match border:
		"left":
			return Vector2i(1, 0)
		"right":
			return Vector2i(-1, 0)
		"top":
			return Vector2i(0, 1)
		"bottom":
			return Vector2i(0, -1)
	return Vector2i.ZERO


func _interactableReachable(tile: Vector2i, allowedTile: int) -> bool:
	if reachableGround.has(tile):
		return true
	if allowedTile == 1:
		return false
	for neighbor in Reachability.gameplayNeighbors(tile):
		if reachableGround.has(neighbor):
			return true
	return false


func _ensureReachableInteractableCapacity(interactables: Array) -> void:
	var required := 0
	for interactable in interactables:
		required += int(interactable.count[1])
	if required <= 0:
		return
	var guard := 0
	while _eligibleCapacityCount() < required and guard < required * 4:
		guard += 1
		var frontier := _clearableCapacityFrontier()
		if frontier.is_empty():
			_failReachability("could not grow enough reachable ground for %d interactables" % required)
			return
		var cleared: Vector2i = frontier[0]
		$"..".generatedChunk.tiles[cleared] = 1
		reachableGround = Reachability.reachableGround(
			$"..".generatedChunk.tiles, [_reachabilityAnchor])
	if _eligibleCapacityCount() < required:
		_failReachability("reachable ground has %d candidates but interactables need %d" % [
			_eligibleCapacityCount(), required,
		])


func _eligibleCapacityCount() -> int:
	var count := 0
	for x in range(1, chunkSize.x - 1):
		for y in range(2, chunkSize.y - 2):
			var cell := Vector2i(x, y)
			if reachableGround.has(cell) and !isTileInOpenBorder(cell) and !arrivalTiles.values().has(cell):
				count += 1
	return count


func _clearableCapacityFrontier() -> Array:
	var trees := []
	var water := []
	for x in range(1, chunkSize.x - 1):
		for y in range(2, chunkSize.y - 2):
			var cell := Vector2i(x, y)
			var tile := int($"..".generatedChunk.tiles.get(cell, -1))
			if tile != 0 and tile != 2:
				continue
			if isTileInOpenBorder(cell):
				continue
			var touchesReachable := false
			for neighbor in Reachability.gameplayNeighbors(cell):
				if reachableGround.has(neighbor):
					touchesReachable = true
					break
			if !touchesReachable:
				continue
			if tile == 2:
				trees.append(cell)
			else:
				water.append(cell)
	trees.sort_custom(_cellOrder)
	water.sort_custom(_cellOrder)
	if trees.is_empty():
		return trees + water
	return trees


func _filterClearedVegetation() -> void:
	var kept := []
	for entryValue in $"..".generatedChunk.get("vegetation", []):
		var entry: Dictionary = entryValue
		var tile: Vector2i = entry.get("tile", Vector2i(-1, -1))
		if int($"..".generatedChunk.tiles.get(tile, -1)) == 2:
			kept.append(entry)
	$"..".generatedChunk.vegetation = kept


func addInteractables(interactables):
	var placed: Dictionary = $"..".generatedChunk.get("interactables", {})
	var used := {}
	for record in placed.values():
		used[record.tile] = true
	if reachableGround.is_empty() or arrivalTiles.is_empty():
		validateReachability()
	if $"..".generationVariables.get("ensureInteractableCapacity", false):
		_ensureReachableInteractableCapacity(interactables)
	for arrivalValue in arrivalTiles.values():
		used[Vector2i(arrivalValue)] = true
	var chunkKey := GeneratedLocationSession.cellKey($"..".generatedChunkPosition)
	for interactable in interactables:
		var amount := _randiRange(int(interactable.count[0]), int(interactable.count[1]))
		var candidates := _interactableCandidates(interactable.tileType, used)
		if candidates.size() < amount:
			_failReachability("interactable '%s' needs %d reachable candidates, found %d" % [
				str(interactable.name), amount, candidates.size(),
			])
		if candidates.is_empty():
			continue
		_shuffle(candidates)
		var chosen: Array = candidates.slice(0, mini(amount, candidates.size()))
		chosen.sort_custom(_cellOrder)
		for tileValue in chosen:
			var tile: Vector2i = tileValue
			used[tile] = true
			var sourceId := "%s|%s|%d,%d" % [_sessionKey(), chunkKey, tile.x, tile.y]
			var herbId := str(interactable.get("herbId", ""))
			if herbId.is_empty() and str(interactable.type) == "Herbs":
				herbId = str($"..".generationVariables.get("herbId", ""))
			placed[sourceId] = {
				"tile": tile,
				"name": interactable.name,
				"type": interactable.type,
				"definitionId": interactable.name,
				"herbId": herbId,
				"harvested": false,
			}
	_filterClearedVegetation()
	$"..".generatedChunk.interactables = placed


## Ground tiles a generated interactable may occupy, in a stable order. Border
## bands, arrival tiles and open-border tiles stay clear, and every selected cell
## must belong to the validated gameplay component.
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
			if !_interactableReachable(cell, allowedTile):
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
		var transformed = transformOpenBorderToTiles(openBorder, selectedOpenBorderTiles[openBorder])
		for tileValue in transformed.tiles:
			$"..".generatedChunk.tiles[Vector2i(tileValue)] = 1
		borderTiles[openBorder] = transformed
	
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
