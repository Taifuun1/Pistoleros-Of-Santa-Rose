extends Node

var events = {
	"dry_wash_gang":
	{
		"id": "dry_wash_gang",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "fight_dry_wash_gang",
						"label": "Refuse and draw your iron",
						"outcome": {"kind": "encounter", "poolZone": "urie_prairie"},
						"result_text": "Refuse and draw your iron"
					},
					{
						"id": "pay_dry_wash_gang",
						"label": "Hand over a canteen",
						"outcome": {"kind": "none"},
						"result_text": "Hand over a canteen"
					},
					{
						"id": "flee_dry_wash_gang",
						"label": "Spur away along the wash",
						"outcome": {"kind": "none"},
						"result_text": "Spur away along the wash"
					}
				],
				"image_type": "encounter",
				"text":
				"Four men rise from behind the lip of a dry wash, rifles already shouldered. Their leader smiles and asks for your water."
			}
		},
		"title": "Dry Wash Gang",
		"weight": 1
	},
	"mirage_pool":
	{
		"id": "mirage_pool",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "leave_mirage",
						"label": "Mark the dry pool and move on",
						"outcome": {"kind": "none"},
						"result_text": "Mark the dry pool and move on"
					},
					{
						"id": "search_mirage",
						"label": "Search the shade for signs of water",
						"outcome": {"kind": "none"},
						"result_text": "Search the shade for signs of water"
					}
				],
				"image_type": "weather",
				"text":
				"Blue water shimmers ahead, but the heat bends the horizon around it. Closer inspection reveals only cracked clay."
			}
		},
		"title": "Mirage Pool",
		"weight": 1
	}
}
