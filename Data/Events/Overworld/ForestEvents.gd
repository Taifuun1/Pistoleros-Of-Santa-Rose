extends Node

var events = {
	"abandoned_cabin":
	{
		"id": "abandoned_cabin",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "search_cabin",
						"label": "Search inside the cabin",
						"outcome": {"kind": "loot", "money": 6},
						"result_text":
						"You search inside the cabin. You find some cash inside the kitchen cabins."
					},
					{
						"id": "search_cabin_outside",
						"label": "Search outside the cabin",
						"outcome":
						{
							"items": [{"definition_id": "laudanum", "kind": "item", "quantity": 3}],
							"kind": "loot",
						},
						"result_text":
						"You search outside the cabin. There's some herbs growing in the backyard."
					},
					{
						"id": "ignore_cabin",
						"label": "Ignore the cabin",
						"outcome": {"kind": "none"},
						"result_text": "You ignore the cabin."
					}
				],
				"image_type": "item",
				"text":
				"A small log cabin sits in a clearing, door hanging open. Moss covers the roof and the windows are dark. It looks like no one has been here in years."
			}
		},
		"title": "Abandoned cabin",
		"weight": 1
	},
	"forest_outlaw_camp":
	{
		"id": "forest_outlaw_camp",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "attack_outlaws",
						"label": "Attack the outlaws",
						"outcome":
						{
							"kind": "encounter",
							"encounter": "res://Data/Shootout/Encounters/KipleyWildsOutlaw.gd",
							"zoneId": "kipley_wilds"
						},
						"result_text": "You pull your six-shooters out, and run in guns a' blazin."
					},
					{
						"id": "sneak_attack_outlaws",
						"label": "Sneak attack the outlaws",
						"outcome":
						{
							"kind": "random",
							"outcomes":
							[
								{
									"id": "strongbox",
									"weight": 1,
									"result_text":
									"Aiyana sneaks in to drag the strongbox away unnoticed. Inside are some valuables and two weapons.",
									"outcome":
									{
										"kind": "loot",
										"table":
										"res://Data/Shootout/LootTables/KipleyWildsOutlawCamp.gd"
									}
								},
								{
									"id": "discovered",
									"weight": 1,
									"result_text":
									"The outlaws spot Aiyana as she reaches the strongbox. You have to fight!",
									"outcome":
									{
										"kind": "encounter",
										"encounter":
										"res://Data/Shootout/Encounters/KipleyWildsOutlaw.gd",
										"zoneId": "kipley_wilds"
									}
								}
							]
						},
						"result_text": "Aiyana moves toward the strongbox."
					},
					{
						"id": "back_off",
						"label": "Back off",
						"outcome": {"kind": "none"},
						"result_text": "You decide to back off from the camp."
					}
				],
				"text":
				"You come across a camp of outlaws in the woods. As the party approaches from the bushes, Aiyana points out a strongbox resting in the middle of the camp."
			}
		},
		"title": "Forest outlaw camp",
		"weight": 1
	},
	"fallen_tree":
	{
		"id": "fallen_tree",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "chop_tree",
						"label": "Chop through it",
						"outcome": {"kind": "none"},
						"result_text": "Chop through it"
					},
					{
						"id": "detour_tree",
						"label": "Find a way around through the brush",
						"outcome": {"kind": "none"},
						"result_text": "Find a way around through the brush"
					},
					{
						"id": "backtrack_tree",
						"label": "Backtrack to another route",
						"outcome": {"kind": "none"},
						"result_text": "Backtrack to another route"
					}
				],
				"image_type": "nature",
				"text":
				"A massive old pine has fallen across the trail, completely blocking the path. It's too big to jump and too long to easily go around in the dense undergrowth."
			}
		},
		"title": "Fallen tree",
		"weight": 1
	},
	"hidden_trapper":
	{
		"id": "hidden_trapper",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "greet_trapper",
						"label": "Introduce yourself peacefully",
						"outcome": {"kind": "none"},
						"result_text": "Introduce yourself peacefully"
					},
					{
						"id": "question_trapper",
						"label": "Ask if he knows the area well",
						"outcome": {"kind": "none"},
						"result_text": "Ask if he knows the area well"
					},
					{
						"id": "ignore_trapper",
						"label": "Keep moving and say nothing",
						"outcome": {"kind": "encounter", "poolZone": "kipley_wilds"},
						"result_text": "Keep moving and say nothing"
					}
				],
				"image_type": "encounter",
				"text":
				"A grizzled old trapper steps out from behind a tree, rifle in hand but pointed at the ground. 'Easy now. Just checking who's passing through my territory.'"
			}
		},
		"title": "Hidden Trapper",
		"weight": 1
	},
	"strange_sounds":
	{
		"id": "strange_sounds",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "investigate_sounds",
						"label": "Investigate the source",
						"outcome": {"kind": "none"},
						"result_text": "Investigate the source"
					},
					{
						"id": "sneak_past_sounds",
						"label": "Move quickly and quietly",
						"outcome": {"kind": "none"},
						"result_text": "Move quickly and quietly"
					},
					{
						"id": "camp_sounds",
						"label": "Make camp and wait for daylight",
						"outcome": {"amount": 2, "kind": "recover"},
						"result_text": "Make camp and wait for daylight"
					}
				],
				"image_type": "encounter",
				"text":
				"The forest goes quiet. Then — a low, rhythmic knocking sound echoes through the trees. Your horses' ears flatten. Something is out there, watching."
			}
		},
		"title": "Strange Sounds",
		"weight": 1
	},
	"wild_berries":
	{
		"id": "wild_berries",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "eat_berries",
						"label": "Pick and eat them — they look fine",
						"outcome": {"amount": 2, "kind": "injury"},
						"result_text": "Pick and eat them — they look fine"
					},
					{
						"id": "identify_berries",
						"label": "Identify them carefully first",
						"outcome": {"kind": "none"},
						"result_text": "Identify them carefully first"
					},
					{
						"id": "ignore_berries",
						"label": "Leave them alone",
						"outcome": {"kind": "none"},
						"result_text": "Leave them alone"
					}
				],
				"image_type": "nature",
				"text":
				"A thicket of wild berry bushes lines the trail, heavy with ripe fruit. They look good, but you're not entirely sure what kind they are."
			}
		},
		"title": "Wild Berries",
		"weight": 1
	}
}
