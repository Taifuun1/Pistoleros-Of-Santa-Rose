extends Node2D

var locations = {
	"Texas Freedom Ranch": {
		"tiles": PackedVector2Array([
			Vector2i(3, 4)
		]),
		"pregenerated": true,
		"entryBeats": [
			{ "arc": "Bank Robbery", "name": "Texas Freedom Ranch" }
		]
	}
}

var spawnPoints = {
	"Fluffy Rabbit": {
		"type": "Animals",
		"tiles": PackedVector2Array([
			Vector2i(1, 1)
		]),
		"chance": 100,
		"maximum": 3
	}
}
