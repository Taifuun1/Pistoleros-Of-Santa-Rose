extends Node2D

var locations = {
	"Lazysprings": {
		"tiles": PackedVector2Array([
			Vector2i(22, 38)
		]),
		"pregenerated": true,
		"isTown": true,
		"arrivalCutscene": "Arrival to Lazysprings",
		"arrivalArc": "Bank Robbery",
		"arrivalRequiresQuestCompleted": "pistoleros_regroup",
		"entryBeats": [
			{ "arc": "Bank Robbery", "name": "Brewery After Money" }
		]
	}
}

var triggers = {
	"Bank Robbery Arrival": {
		"tiles": PackedVector2Array([
			Vector2i(22, 39)
		]),
		"cutscene": "Arrival to Lazysprings",
		"arc": "Bank Robbery",
		"requiresQuestCompleted": "pistoleros_regroup"
	}
}
