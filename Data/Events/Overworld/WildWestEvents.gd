extends Node

var events = {
	"abandoned_stage_line":
	{
		"id": "abandoned_stage_line",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "ride_stage_to_lazysprings",
						"label": "Take the stage road to Lazysprings",
						"outcome":
						{
							"isTown": true,
							"kind": "scene",
							"location": "Lazysprings",
							"playerPosition": Vector2i(320, 320),
							"sceneKey": "pregenerated_location"
						},
						"result_text": "Take the stage road to Lazysprings"
					},
					{
						"id": "ignore_stage_line",
						"label": "Stay on the trail",
						"outcome": {"kind": "none"},
						"result_text": "Stay on the trail"
					}
				],
				"image_type": "document",
				"text":
				"A weathered stagecoach sign leans at the fork ahead. The paint still reads Lazysprings, and the wheel ruts below it are fresh."
			}
		},
		"title": "Abandoned Stage Line",
		"weight": 1
	},
	"wild_west_cache_raiders":
	{
		"id": "wild_west_cache_raiders",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "fight_cache_raiders",
						"label": "Draw on the raiders",
						"outcome": {"kind": "encounter", "poolZone": "wild_west"},
						"result_text": "Draw on the raiders"
					},
					{
						"id": "leave_cache_raiders",
						"label": "Let them scatter",
						"outcome": {"kind": "none"},
						"result_text": "Let them scatter"
					}
				],
				"image_type": "encounter",
				"text":
				"Three armed raiders are dragging supplies out of a trail cache. They freeze when they see you, hands dropping toward their irons."
			}
		},
		"title": "Wild West Cache Raiders",
		"weight": 1
	}
}
