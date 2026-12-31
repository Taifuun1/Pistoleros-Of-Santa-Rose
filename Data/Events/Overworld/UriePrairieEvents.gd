extends Node

var events = {
	"bleached_bones":
	{
		"id": "bleached_bones",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "search_bones",
						"label": "Search the saddlebags",
						"outcome":
						{
							"items":
							[
								{
									"definition_id": "tiny_gold_nugget",
									"kind": "resource",
									"quantity": 1
								}
							],
							"kind": "loot",
							"money": 5
						},
						"result_text": "Search the saddlebags"
					},
					{
						"id": "investigate_bones",
						"label": "Look for signs of what happened",
						"outcome": {"kind": "none"},
						"result_text": "Look for signs of what happened"
					},
					{
						"id": "ignore_bones",
						"label": "Ride on — bad omen",
						"outcome": {"kind": "none"},
						"result_text": "Ride on — bad omen"
					}
				],
				"image_type": "item",
				"text":
				"The skeleton of a horse lies half-buried in the sand, saddle still attached. The saddlebags are intact. Whatever happened here, it wasn't pretty."
			}
		},
		"title": "Bleached Bones",
		"weight": 1
	},
	"dry_watering_hole":
	{
		"id": "dry_watering_hole",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "ration_water",
						"label": "Ration what water you have",
						"outcome": {"kind": "none"},
						"result_text": "Ration what water you have"
					},
					{
						"id": "search_water",
						"label": "Search for another source nearby",
						"outcome": {"kind": "none"},
						"result_text": "Search for another source nearby"
					},
					{
						"id": "push_to_town",
						"label": "Push hard to the next town",
						"outcome": {"kind": "none"},
						"result_text": "Push hard to the next town"
					}
				],
				"image_type": "nature",
				"text":
				"The watering hole marked on your map is bone dry. Cracked mud and animal tracks are all that remain. The horses are thirsty and so are you."
			}
		},
		"title": "Dry Watering Hole",
		"weight": 1
	},
	"dust_devil":
	{
		"id": "dust_devil",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "wait_dust_devil",
						"label": "Hold steady and let it pass",
						"outcome": {"kind": "none"},
						"result_text": "Hold steady and let it pass"
					},
					{
						"id": "avoid_dust_devil",
						"label": "Ride around it",
						"outcome": {"kind": "none"},
						"result_text": "Ride around it"
					},
					{
						"id": "charge_dust_devil",
						"label": "Charge straight through",
						"outcome": {"amount": 2, "kind": "injury"},
						"result_text": "Charge straight through"
					}
				],
				"image_type": "weather",
				"text":
				"A spinning column of dust and debris dances across the flats toward you. It's not dangerous on its own, but it's disorienting and your horses are skittish."
			}
		},
		"title": "Dust Devil",
		"weight": 1
	},
	"mirage":
	{
		"id": "mirage",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "chase_mirage",
						"label": "Ride toward it",
						"outcome": {"amount": 2, "kind": "injury"},
						"result_text": "Ride toward it"
					},
					{
						"id": "ignore_mirage",
						"label": "Trust your gut and stay the course",
						"outcome": {"kind": "none"},
						"result_text": "Trust your gut and stay the course"
					},
					{
						"id": "check_map_mirage",
						"label": "Check the map for water sources",
						"outcome": {"kind": "none"},
						"result_text": "Check the map for water sources"
					}
				],
				"image_type": "weather",
				"text":
				"Water. A shimmering lake just ahead, with trees and shade. Your horses pull toward it eagerly. But something feels off — the heat out here plays tricks on the mind."
			}
		},
		"title": "Mirage",
		"weight": 1
	},
	"prairie_toll_gang":
	{
		"id": "prairie_toll_gang",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "fight_urie_toll_gang",
						"label": "Draw on the toll gang",
						"outcome": {"kind": "encounter", "poolZone": "urie_prairie"},
						"result_text": "Draw on the toll gang"
					},
					{
						"id": "leave_urie_toll_gang",
						"label": "Turn back and take another road",
						"outcome": {"kind": "none"},
						"result_text": "Turn back and take another road"
					}
				],
				"image_type": "encounter",
				"text":
				"Riders have strung a rope across the prairie road ahead, and a rifleman watches from the shade of a broken wagon. They want a toll, and they look like they expect you to argue."
			}
		},
		"title": "Prairie Toll Gang",
		"weight": 1
	},
	"scorpion_nest":
	{
		"id": "scorpion_nest",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "check_stings",
						"label": "Check everyone for stings",
						"outcome": {"kind": "none"},
						"result_text": "Check everyone for stings"
					},
					{
						"id": "clear_scorpions",
						"label": "Clear the path carefully",
						"outcome": {"kind": "none"},
						"result_text": "Clear the path carefully"
					},
					{
						"id": "avoid_scorpions",
						"label": "Give the area a wide berth",
						"outcome": {"kind": "none"},
						"result_text": "Give the area a wide berth"
					}
				],
				"image_type": "animal",
				"text":
				"You nearly step on a cluster of scorpions sheltering under a flat rock. The ground around it is riddled with them. One of your party yelps — a close call."
			}
		},
		"title": "Scorpion Nest",
		"weight": 1
	},
	"shaded_well":
	{
		"id": "shaded_well",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "rest_shaded_well",
						"label": "Rest by the well",
						"outcome": {"amount": 2, "kind": "recover"},
						"result_text": "Rest by the well"
					},
					{
						"id": "leave_shaded_well",
						"label": "Draw water and keep moving",
						"outcome": {"kind": "none"},
						"result_text": "Draw water and keep moving"
					}
				],
				"image_type": "nature",
				"text":
				"A low stone well sits under a wind-bent tree, its water still cool despite the heat. There is room to rest in the shade and let the worst of the day's aches ease."
			}
		},
		"title": "Shaded Well",
		"weight": 1
	},
	"vultures_circling":
	{
		"id": "vultures_circling",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "investigate_vultures",
						"label": "Investigate what they've found",
						"outcome": {"kind": "none"},
						"result_text": "Investigate what they've found"
					},
					{
						"id": "scare_vultures",
						"label": "Scare them off and check",
						"outcome": {"kind": "none"},
						"result_text": "Scare them off and check"
					},
					{
						"id": "avoid_vultures",
						"label": "Steer well clear",
						"outcome": {"kind": "none"},
						"result_text": "Steer well clear"
					}
				],
				"image_type": "animal",
				"text":
				"A dozen vultures wheel lazily overhead, descending toward something just over the next dune. Could be an animal. Could be something else."
			}
		},
		"title": "Vultures Circling",
		"weight": 1
	}
}
