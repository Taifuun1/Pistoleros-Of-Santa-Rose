extends Node

var events = {
	"fern_covered_cache":
	{
		"id": "fern_covered_cache",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "open_fern_cache",
						"label": "Open the bundle",
						"outcome": {"kind": "none"},
						"result_text": "Open the bundle"
					},
					{
						"id": "leave_fern_cache",
						"label": "Leave it for its owner",
						"outcome": {"kind": "none"},
						"result_text": "Leave it for its owner"
					}
				],
				"image_type": "item",
				"text":
				"A shallow scrape beneath a fallen fern reveals a waxed bundle, carefully hidden from the trail."
			}
		},
		"title": "Fern-Covered Cache",
		"weight": 1
	},
	"grove_poachers":
	{
		"id": "grove_poachers",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "confront_poachers",
						"label": "Order them to drop their weapons",
						"outcome": {"kind": "encounter", "poolZone": "kipley_wilds"},
						"result_text": "Order them to drop their weapons"
					},
					{
						"id": "avoid_poachers",
						"label": "Back away and let them leave",
						"outcome": {"kind": "none"},
						"result_text": "Back away and let them leave"
					},
					{
						"id": "report_poachers",
						"label": "Report them if you find a ranger",
						"outcome": {"kind": "none"},
						"result_text": "Report them if you find a ranger"
					}
				],
				"image_type": "encounter",
				"text":
				"Two armed men freeze beside a fresh deer carcass. One reaches slowly for his rifle while the other watches the treeline."
			}
		},
		"title": "Grove Poachers",
		"weight": 1
	}
}
