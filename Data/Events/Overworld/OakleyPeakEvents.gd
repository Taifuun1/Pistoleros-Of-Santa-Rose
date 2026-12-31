extends Node

var events = {
	"ridge_shelter":
	{
		"id": "ridge_shelter",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "rest_ridge_shelter",
						"label": "Make camp and rest",
						"outcome": {"amount": 2, "kind": "recover"},
						"result_text": "Make camp and rest"
					},
					{
						"id": "leave_ridge_shelter",
						"label": "Push on before the weather turns",
						"outcome": {"kind": "none"},
						"result_text": "Push on before the weather turns"
					}
				],
				"image_type": "weather",
				"text":
				"A windbreak of black rock offers the first real shelter you have seen all day. The wind drops behind it, and there is enough dry wood for a small fire."
			}
		},
		"title": "Ridge Shelter",
		"weight": 1
	},
	"snowline_lookout":
	{
		"id": "snowline_lookout",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "fight_oakley_ridge",
						"label": "Draw on the ridge crew",
						"outcome": {"kind": "encounter", "poolZone": "oakley_peak"},
						"result_text": "Draw on the ridge crew"
					},
					{
						"id": "leave_oakley_ridge",
						"label": "Keep to the low road",
						"outcome": {"kind": "none"},
						"result_text": "Keep to the low road"
					}
				],
				"image_type": "encounter",
				"text":
				"A rifleman is picking his way down the snowline ridge above the road, with two more guns waiting in the rocks behind him. He stops when he sees you watching and levels the rifle across the pass."
			}
		},
		"title": "Snowline Lookout",
		"weight": 1
	}
}
