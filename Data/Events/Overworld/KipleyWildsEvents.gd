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
						"outcome": {"kind": "loot", "money": [{"min": 20, "max": 35}]},
						"result_text": "The Pistoleros search inside the cabin. They find some cash inside the kitchen cabinets."
					},
					{
						"id": "search_cabin_outside",
						"label": "Search outside the cabin",
						"outcome":
						{
							"items": [{"definition_id": "st_johns_wort", "kind": "resource", "quantity": 6}],
							"kind": "loot",
						},
						"result_text": "The Pistoleros search outside the cabin. There are some herbs growing in the backyard."
					},
					{
						"id": "search_cabin_storage",
						"label": "Search the storage",
						"outcome":
						{
							"kind": "loot",
							"table": "res://Data/Shootout/LootTables/KipleyWildsWeaponOrEquipmentDouble.gd"
						},
						"result_text": "The Pistoleros search the storage building outside the cabin. They find some old equipment."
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
	"kipley_wilds_outlaw_camp":
	{
		"id": "kipley_wilds_outlaw_camp",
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
						"result_text": "The Pistoleros pull their six-shooters out, and run in guns a' blazin."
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
									"Aiyana sneaks in to drag the strongbox away unnoticed. Inside are multiple pieces of equipment.",
									"outcome":
									{
										"kind": "loot",
										"table": "res://Data/Shootout/LootTables/KipleyWildsWeaponOrEquipmentDouble.gd"
									}
								},
								{
									"id": "discovered",
									"weight": 1,
									"result_text":
									"Just as Aiyana is about to reach the strongbox, one of the outlaws notices her presence. Time to start blastin'!",
									"outcome":
									{
										"kind": "encounter",
										"encounter": "res://Data/Shootout/Encounters/KipleyWildsOutlaw.gd",
										"zoneId": "kipley_wilds"
									}
								}
							]
						},
						"result_text": "Aiyana sneaks toward the strongbox."
					},
					{
						"id": "back_off",
						"label": "Back off",
						"outcome": {"kind": "none"},
						"result_text": "The Pistoleros decide to back off from the camp."
					}
				],
				"text":
				"The Pistoleros come across a camp of outlaws in the woods. As the party approaches from the bushes, Aiyana points out a strongbox resting in the middle of the camp."
			}
		},
		"title": "Kipley Wilds outlaw camp",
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
						"outcome": {
							"kind": "injury",
							"amount": 2
						},
						"result_text": "The Pistoleros manage to chop through the tree, but the branches snap back and injure them."
					},
					{
						"id": "bushes_tree",
						"label": "Push through the bushes",
						"outcome": {
							"kind": "random",
							"outcomes":
							[
								{
									"id": "bushes_tree_hurt",
									"weight": 3,
									"result_text": "The Pistoleros push through the thick undergrowth. They emerge back on the Trail, but not without some scratches and bruises.",
									"outcome": {
										"kind": "injury",
										"amount": 3
									}
								},
								{
									"id": "bushes_tree_hurt_loot",
									"weight": 1,
									"result_text": "The Pistoleros push through the thick undergrowth. They emerge back on the Trail, but not without some scratches and bruises. Manuel found an abandoned weapon in the bushes.",
									"outcome": {
										"outcomes": [
											{
												"kind": "loot",
												"table": "res://Data/Shootout/LootTables/GenericUncommonWeapon.gd"
											},
											{
												"kind": "injury",
												"amount": 3
											}
										],
										"kind": "sequence",
									}
								}
							]
						},
						"result_text": "The Pistoleros push through the bushes and find a path around the tree."
					},
					{
						"id": "backtrack_tree",
						"label": "Backtrack to another route",
						"outcome": {
							"kind": "injury",
							"amount": 2
						},
						"result_text": "The Pistoleros backtrack to another route. The additional miles take a toll on the party."
					}
				],
				"text": "A massive old pine has fallen across the trail, completely blocking the path. It's impassable with the horses. Taking another path would take time."
			}
		},
		"title": "Fallen tree",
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
						"outcome": {
							"kind": "random",
							"outcomes":
							[
								{
									"id": "outlaw_group",
									"weight": 1,
									"result_text": "As the Pistoleros investigate, they discover a group of outlaws. Blast 'em!",
									"outcome": {
										"kind": "encounter",
										"encounter": "res://Data/Shootout/Encounters/KipleyWildsOutlaw.gd",
										"zoneId": "kipley_wilds"
									}
								},
								{
									"id": "squirrel",
									"weight": 1,
									"result_text": "As the Pistoleros investigate, they discover a squirrel rustling in the bushes. False alarm. They do, however, find some herbs growing nearby.",
									"outcome": {
										"items": [
											{
												"definition_id": "st_johns_wort",
												"kind": "resource",
												"quantity": {"min": 5, "max": 10}
											},
											{
												"definition_id": "yarrow",
												"kind": "resource",
												"quantity": {"min": 2, "max": 3}
											}
										],
										"kind": "loot",
									}
								}
							]
						},
						"result_text": "The Pistoleros investigate the source."
					},
					{
						"id": "leave_strange_sounds",
						"label": "Run!",
						"outcome": {"kind": "none"},
						"result_text": "The Pistoleros book it."
					}
				],
				"text": "As the Pistoleros walk through a forest, a sense of danger washes over them. The horses' ears flatten, as a rustling is heard from a distance."
			}
		},
		"title": "Strange sounds",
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
						"label": "Eat the berries",
						"outcome":
						{
							"kind": "random",
							"outcomes":
							[
								{
									"id": "good_berries",
									"weight": 1,
									"result_text": "The Pistoleros pick and eat the berries. They taste great!",
									"outcome":
									{
										"kind": "modifier",
										"modifier_id": "reinvigorated",
										"scope": "party",
										"shootouts": 4
									}
								},
								{
									"id": "bad_berries",
									"weight": 1,
									"result_text":
									"The Pistoleros pick and eat the berries. They taste awful...",
									"outcome": {
										"kind": "modifier",
										"modifier_id": "drained",
										"scope": "party",
										"shootouts": 4
									},
								}
							]
						},
						"result_text": "The Pistoleros decide to eat the berries."
					},
					# TODO: Add a loot outcome for picking up the berries. For now, this is commented out.
					# {
					# 	"id": "pick_up_berries",
					# 	"label": "Pick up the berries",
					# 	"outcome":
					# 	{
					# 		"kind": "loot",
					# 		"items": [{"kind": "item", "definition_id": "paregoric", "quantity": 1}]
					# 	},
					# 	"result_text": "The Pistoleros pick up the berries. These could be sold for a good price in town."
					# },
					{
						"id": "ignore_berries",
						"label": "Leave them alone",
						"outcome": {"kind": "none"},
						"result_text": "The Pistoleros decide to leave them alone."
					}
				],
				"image_type": "nature",
				"text":
				"A thicket of wild berry bushes lines the trail, heavy with ripe fruit. They look good, but you're not entirely sure what kind they are."
			}
		},
		"title": "Wild berries",
		"weight": 1
	}
}
