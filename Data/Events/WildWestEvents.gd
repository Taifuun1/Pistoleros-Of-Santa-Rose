extends Node


# Wild West Zone events. Choice outcomes are explicit; the encounter choice
# resolves through the shared Wild West encounter pool and SceneManager launcher.
var events = {
	"Canyon Cache Raiders": {
		"text": "Three armed raiders are dragging supplies out of a trail cache. They freeze when they see you, hands dropping toward their irons.",
		"image_type": "encounter",
		"choices": [
			{
				"label": "Draw on the raiders",
				"result": "fight_cache_raiders",
				"outcome": { "kind": "encounter", "poolZone": "wild_west" }
			},
			{
				"label": "Let them scatter",
				"result": "leave_cache_raiders",
				"outcome": { "kind": "none" }
			}
		]
	},
	"Abandoned Stage Line": {
		"text": "A weathered stagecoach sign leans at the fork ahead. The paint still reads Lazysprings, and the wheel ruts below it are fresh.",
		"image_type": "document",
		"choices": [
			{
				"label": "Take the stage road to Lazysprings",
				"result": "ride_stage_to_lazysprings",
				"outcome": { "kind": "scene", "sceneKey": "pregenerated_location", "location": "Lazysprings", "isTown": true, "playerPosition": Vector2i(320, 320) }
			},
			{
				"label": "Stay on the trail",
				"result": "ignore_stage_line",
				"outcome": { "kind": "none" }
			}
		]
	}
}
