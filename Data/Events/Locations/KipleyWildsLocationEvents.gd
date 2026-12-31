extends Node

var events = {
	"kipley_wilds_ambush":
	{
		"id": "kipley_wilds_ambush",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "kipley_wilds_ambush_shootout",
						"label": "Sling!",
						"outcome":
						{
							"kind": "encounter",
							"encounter": "res://Data/Shootout/Encounters/KipleyWildsAmbushLocation.gd",
							"zoneId": "kipley_wilds"
						},
						"result_text": "Sling!"
					}
				],
				"text": "A group of outlaws jumps out from amid the trees. An ambush!"
			}
		},
		"title": "Ambush!",
		"weight": 1
	},
	"lush_meadow":
	{
		"id": "lush_meadow",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "pick_bee_balm",
						"label": "Pick Bee Balms",
						"outcome":
						{
							"items":
							[
								{
									"definition_id": "bee_balm",
									"kind": "resource",
									"quantity": {"min": 3, "max": 9}
								}
							],
							"kind": "loot",
						},
						"result_text": "You search the meadow for Bee Balm."
					},
					{
						"id": "pick_st_johns_wort",
						"label": "Pick St. Johns Worts",
						"outcome":
						{
							"items":
							[
								{
									"definition_id": "st_johns_wort",
									"kind": "resource",
									"quantity": {"min": 3, "max": 9}
								}
							],
							"kind": "loot",
						},
						"result_text": "You search the meadow for St. Johns Wort."
					},
					{
						"id": "pick_yarrow",
						"label": "Pick Yarrows",
						"outcome":
						{
							"items":
							[
								{
									"definition_id": "yarrow",
									"kind": "resource",
									"quantity": {"min": 3, "max": 9}
								}
							],
							"kind": "loot",
						},
						"result_text": "You search the meadow for Yarrow."
					}
				],
				"text": "The party comes upon a lush meadow, with plants of all kinds and colors. The smell of flowers is intoxicating."
			}
		},
		"title": "Lush meadow",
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
						"id": "disable_traps",
						"label": "Disable the traps",
						"outcome": {
							"outcomes": [
								{
									"kind": "modifier",
									"modifier_id": "wounded",
									"scope": "member",
									"shootouts": 4
								},
								{
									"kind": "encounter",
									"encounter": "res://Data/Shootout/Encounters/KipleyWildsLocationPoachers.gd",
									"zoneId": "kipley_wilds"
								}
							],
							"kind": "sequence",
						},
						"result_text": "Morrison and Gwyneth begin disarming the traps. Suddenly, the poachers appear out of nowhere! One of the traps spring and injure a Pistolero, and the poachers draw their guns."
					},
					{
						"id": "look_for_poachers",
						"label": "Look for the poachers",
						"outcome": {
							"kind": "encounter",
							"encounter": "res://Data/Shootout/Encounters/KipleyWildsLocationPoachersEasier.gd",
							"zoneId": "kipley_wilds"
						},
						"result_text": "The Pistoleros look around for the poachers. They find them nearby, setting more traps. As the Pistoleros approach, the poachers draw their guns."
					},
					{
						"id": "leave_poachers",
						"label": "Leave",
						"outcome": {"kind": "none"},
						"result_text": "The Pistoleros leave the traps alone and move on."
					}
				],
				"text": "The Pistoleros come across animal trappings. These have been laid by poachers."
			}
		},
		"title": "Grove poachers",
		"weight": 1
	},
	"nettle_field":
	{
		"id": "nettle_field",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "wade_into_the_nettles",
						"label": "Wade into the nettles",
						"outcome": {
							"kind": "random",
							"outcomes":
							[
								{
									"id": "injured_nettle_field",
									"weight": 2,
									"result_text": "The party member gathers the herbs, but they are stung all over from the nettles.",
									"outcome": {
										"outcomes": [
											{
												"items": [
													{
														"definition_id": "st_johns_wort",
														"kind": "resource",
														"quantity": {"min": 7, "max": 11}
													},
													{
														"definition_id": "yarrow",
														"kind": "resource",
														"quantity": 1
													}
												],
												"kind": "loot",
											},
											{
												"kind": "modifier",
												"modifier_id": "stung",
												"scope": "member",
												"shootouts": 4
											}
										],
										"kind": "sequence",
									}
								},
								{
									"id": "unhurt_nettle_field",
									"weight": 1,
									"result_text": "The party member gathers the herbs, carefully managing to avoid any stings from the nettles.",
									"outcome": {
										"items": [
											{
												"definition_id": "st_johns_wort",
												"kind": "resource",
												"quantity": {"min": 7, "max": 11}
											},
											{
												"definition_id": "yarrow",
												"kind": "resource",
												"quantity": 1
											}
										],
										"kind": "loot",
									}
								}
							]
						},
						"result_text": "One of the Pistoleros wades into the nettle field."
					},
					{
						"id": "move_on",
						"label": "Move on",
						"outcome": {"kind": "none"},
						"result_text": "The Pistoleros decide to not wade into the stinging nettles."
					}
				],
				"text": "The Pistoleros come upon a field of nettles. In the midst of all the stinging leaves, Gwyneth notices a trove of herbs."
			}
		},
		"title": "Nettle field",
		"weight": 1
	},
	"herb_gatherer":
	{
		"id": "herb_gatherer",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "pick_herb_pack",
						"label": "Pick the regular herb bag",
						"outcome": {
							"items":
							[
								{
									"definition_id": "yarrow",
									"kind": "resource",
									"quantity": {"min": 12, "max": 14}
								}
							],
							"kind": "loot",
						},
						"result_text": "They pick the average-sized bag of herbs."
					},
					{
						"id": "pick_large_herb_pack",
						"label": "Pick the large herb bag",
						"outcome": {
							"items":
							[
								{
									"definition_id": "bee_balm",
									"kind": "resource",
									"quantity": {"min": 6, "max": 10}
								},
								{
									"definition_id": "st_johns_wort",
									"kind": "resource",
									"quantity": {"min": 5, "max": 7}
								},
								{
									"definition_id": "yarrow",
									"kind": "resource",
									"quantity": {"min": 1, "max": 2}
								}
							],
							"kind": "loot",
						},
						"result_text": "They pick the large bag of herbs. It's full of all kinds of herbs!"
					},
					{
						"id": "pick_unknown_bag",
						"label": "Pick the unknown bag",
						"outcome": {
							"kind": "loot",
							"table":
							"res://Data/Shootout/LootTables/KipleyWildsUnknownBag.gd"
						},
						"result_text": "They pick the bag of unknown contents. It holds an item!"
					}
				],
				"text": "The Pistoleros come upon a person who's carrying bags full of forageables. She offers to give the Pistoleros one of the bags."
			}
		},
		"title": "A nice missy",
		"weight": 1
	}
}
