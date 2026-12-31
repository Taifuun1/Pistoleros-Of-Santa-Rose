extends Node

var events = {
	"flickering_lights":
	{
		"id": "flickering_lights",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "watch_marsh_lights",
						"label": "Watch them until they fade",
						"outcome": {"kind": "none"},
						"result_text": "Watch them until they fade"
					},
					{
						"id": "hurry_marsh_lights",
						"label": "Hurry along the firm ground",
						"outcome": {"kind": "none"},
						"result_text": "Hurry along the firm ground"
					}
				],
				"image_type": "weather",
				"text":
				"Pale lights drift above the reeds, blinking in and out. They keep pace with you for a long, uneasy minute."
			}
		},
		"title": "Flickering Lights",
		"weight": 1
	},
	"marsh_road_agents":
	{
		"id": "marsh_road_agents",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "refuse_marsh_toll",
						"label": "Refuse the toll",
						"outcome": {"kind": "encounter", "poolZone": "tillhill_marsh"},
						"result_text": "Refuse the toll"
					},
					{
						"id": "avoid_marsh_toll",
						"label": "Turn back from the causeway",
						"outcome": {"kind": "none"},
						"result_text": "Turn back from the causeway"
					}
				],
				"image_type": "encounter",
				"text":
				"A lantern swings on a pole ahead. Figures step out onto the narrow causeway, demanding a toll for the crossing."
			}
		},
		"title": "Marsh Road Agents",
		"weight": 1
	}
}
