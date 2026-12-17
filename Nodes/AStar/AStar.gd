extends Node2D
class_name AStar

const Reachability = preload("res://Location/Location Generation/Chunk Generation/ChunkReachability.gd")
const Geometry = preload("res://Location/Location Generation/Chunk Generation/ChunkGeometry.gd")

@onready var pathfindingAstarNode = AStar2D.new()
@onready var weightedAstarNode = AStar2D.new()


#func calculatePath(astarNode, pathStartPosition, pathEndPosition, tile1, tile2):
	#if !hasPoint(pathStartPosition):
		#print("No point a", pathStartPosition)
		#print(tile1, " ", tile2)
	#if !hasPoint(pathEndPosition):
		#print("No point e", pathEndPosition)
		#print(tile1, " ", tile2)
func calculatePath(astarNode, pathStartPosition, pathEndPosition):
	#print()
	#print(astarNode.get_point_connections(id(pathStartPosition)))
	#print(astarNode.get_point_connections(id(pathEndPosition)))
	#for item in astarNode.get_point_connections(id(pathStartPosition)):
		#print(astarNode.get_point_position(item))
	#for item in astarNode.get_point_connections(id(pathEndPosition)):
		#print(astarNode.get_point_position(item))
	if !astarNode.has_point(id(pathStartPosition)) or !astarNode.has_point(id(pathEndPosition)):
		return []
	return astarNode.get_point_path(id(pathStartPosition), id(pathEndPosition))

func initPathfindingAstarNode(tiles: Dictionary, chunkSize: Vector2i):
	pathfindingAstarNode.clear()
	var walkableTiles = addWalkableTiles(pathfindingAstarNode, tiles, chunkSize, [0, 2, 3])
	connectWalkableCells(pathfindingAstarNode, walkableTiles, chunkSize)

func initWeightedAstarNode(tiles: Dictionary, chunkSize: Vector2i):
	weightedAstarNode.clear()
	var walkableTiles = addWalkableTiles(weightedAstarNode, tiles, chunkSize, [3])
	for tile in walkableTiles:
		match int(tiles[tile]):
			0:
				weightedAstarNode.set_point_weight_scale(id(tile), 8)
			2:
				weightedAstarNode.set_point_weight_scale(id(tile), 4)
			_:
				weightedAstarNode.set_point_weight_scale(id(tile), 1)
	connectWalkableCells(weightedAstarNode, walkableTiles, chunkSize)

func addWalkableTiles(astarNode, tiles, chunkSize: Vector2i, illegibleIds = null):
	var points = []
	for x in chunkSize.x:
		for y in chunkSize.y:
			var point = Vector2i(x, y)
			if isTileIllegible(tiles[point], illegibleIds):
				continue
			points.append(point)
			astarNode.add_point(id(point), point, 1.0)
	return points

func connectWalkableCells(astarNode, points, chunkSize: Vector2i):
	for point in points:
		var pointIndex = id(point)
		# Connect only toward the next row and make those edges bidirectional.
		# The previous four-direction loop visited every edge twice and created two
		# directed connections, doubling the expensive AStar graph setup performed
		# several times during chunk post-processing.
		var pointsRelative: Array[Vector2i] = []
		for neighbor in Reachability.gameplayNeighbors(point):
			if neighbor.y == point.y + 1:
				pointsRelative.append(neighbor)
		for pointRelative in pointsRelative:
			var pointRelativeIndex = id(pointRelative)
			if !Geometry.isInside(pointRelative, chunkSize):
				continue
			if not astarNode.has_point(pointRelativeIndex):
				continue
			astarNode.connect_points(pointIndex, pointRelativeIndex, true)

func addWalkablePoint(astarNode: AStar2D, point: Vector2i) -> void:
	var pointIndex = id(point)
	if astarNode.has_point(pointIndex):
		return
	astarNode.add_point(pointIndex, point, 1.0)
	for pointRelative in Reachability.gameplayNeighbors(point):
		var relativeIndex = id(pointRelative)
		if astarNode.has_point(relativeIndex):
			astarNode.connect_points(pointIndex, relativeIndex, true)

func isTileIllegible(tile, illegibleIds):
	for illegibleId in illegibleIds:
		if tile == illegibleId:
			return true
	return false

func hasPoint(point):
	return pathfindingAstarNode.has_point(id(point))

func id(point):
	var a = point.x
	var b = point.y
	return (a + b) * (a + b + 1) / 2 + b
