extends Node

var events = {
	"alligator":
	{
		"id": "alligator",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "find_crossing_gator",
						"label": "Find another crossing",
						"outcome": {"kind": "none"},
						"result_text": "Find another crossing"
					},
					{
						"id": "scare_gators",
						"label": "Make noise to drive them off",
						"outcome": {"kind": "none"},
						"result_text": "Make noise to drive them off"
					},
					{
						"id": "rush_crossing_gator",
						"label": "Cross fast and hope for the best",
						"outcome": {"amount": 3, "kind": "injury"},
						"result_text": "Cross fast and hope for the best"
					}
				],
				"image_type": "animal",
				"text":
				"A pair of yellow eyes breaks the surface of the murky water ahead. Then another pair. The crossing you planned suddenly looks a lot more dangerous."
			}
		},
		"title": "Alligator",
		"weight": 1
	},
	"fog_bank":
	{
		"id": "fog_bank",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "push_fog",
						"label": "Press on slowly and carefully",
						"outcome": {"kind": "none"},
						"result_text": "Press on slowly and carefully"
					},
					{
						"id": "wait_fog",
						"label": "Make camp and wait for it to lift",
						"outcome": {"amount": 2, "kind": "recover"},
						"result_text": "Make camp and wait for it to lift"
					},
					{
						"id": "navigate_fog",
						"label": "Try to navigate by sound",
						"outcome": {"kind": "none"},
						"result_text": "Try to navigate by sound"
					}
				],
				"image_type": "weather",
				"text":
				"A thick wall of fog rolls in off the water, swallowing the trail ahead. Within minutes you can barely see your hand in front of your face."
			}
		},
		"title": "Fog Bank",
		"weight": 1
	},
	"marsh_roadblock":
	{
		"id": "marsh_roadblock",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "fight_tillhill_roadblock",
						"label": "Draw on the marsh roadblock",
						"outcome": {"kind": "encounter", "poolZone": "tillhill_marsh"},
						"result_text": "Draw on the marsh roadblock"
					},
					{
						"id": "leave_tillhill_roadblock",
						"label": "Back away from the causeway",
						"outcome": {"kind": "none"},
						"result_text": "Back away from the causeway"
					}
				],
				"image_type": "encounter",
				"text":
				"A fallen cypress lies across the causeway ahead, and armed men are waiting in the reeds beside it. One of them taps a rifle against the trunk and tells you the road is closed unless you pay to pass."
			}
		},
		"title": "Marsh Roadblock",
		"weight": 1
	},
	"mosquito_swarm":
	{
		"id": "mosquito_swarm",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "flee_mosquitoes",
						"label": "Ride hard to get clear",
						"outcome": {"kind": "none"},
						"result_text": "Ride hard to get clear"
					},
					{
						"id": "smoke_mosquitoes",
						"label": "Light a smoky fire to drive them off",
						"outcome": {"kind": "none"},
						"result_text": "Light a smoky fire to drive them off"
					},
					{
						"id": "endure_mosquitoes",
						"label": "Cover up and push through slowly",
						"outcome": {"amount": 2, "kind": "injury"},
						"result_text": "Cover up and push through slowly"
					}
				],
				"image_type": "animal",
				"text":
				"A massive cloud of mosquitoes descends on your group. The horses are going wild and everyone is swatting frantically. You need to get out of here."
			}
		},
		"title": "Mosquito Swarm",
		"weight": 1
	},
	"quicksand":
	{
		"id": "quicksand",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "free_horse_quicksand",
						"label": "Work carefully to pull the horse free",
						"outcome": {"kind": "none"},
						"result_text": "Work carefully to pull the horse free"
					},
					{
						"id": "abandon_horse_quicksand",
						"label": "Cut the horse loose and move on",
						"outcome": {"kind": "none"},
						"result_text": "Cut the horse loose and move on"
					},
					{
						"id": "rope_horse_quicksand",
						"label": "Throw a rope and haul it out",
						"outcome": {"kind": "none"},
						"result_text": "Throw a rope and haul it out"
					}
				],
				"image_type": "nature",
				"text":
				"One of your horses lurches sideways, leg sinking into the ground. What looked like solid earth is a patch of quicksand. The animal is panicking."
			}
		},
		"title": "Quicksand",
		"weight": 1
	},
	"sunken_chest":
	{
		"id": "sunken_chest",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "open_chest",
						"label": "Haul it out and break the lock",
						"outcome":
						{
							"items":
							[{"definition_id": "emerald", "kind": "resource", "quantity": 1}],
							"kind": "loot",
							"money": 10
						},
						"result_text": "Haul it out and break the lock"
					},
					{
						"id": "search_key_chest",
						"label": "Look for a key nearby",
						"outcome": {"kind": "none"},
						"result_text": "Look for a key nearby"
					},
					{
						"id": "ignore_chest",
						"label": "Leave it — could be cursed",
						"outcome": {"kind": "none"},
						"result_text": "Leave it — could be cursed"
					}
				],
				"image_type": "item",
				"text":
				"Something glints in the shallow water beside the trail — the corner of a wooden chest, half-submerged in the mud. It's padlocked."
			}
		},
		"title": "Sunken Chest",
		"weight": 1
	},
	"tillhill_marsh_witch":
	{
		"id": "tillhill_marsh_witch",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "listen_witch",
						"label": "Hear what she has to say",
						"outcome": {"kind": "none"},
						"result_text": "Hear what she has to say"
					},
					{
						"id": "question_witch",
						"label": "Ask her about the area",
						"outcome": {"kind": "none"},
						"result_text": "Ask her about the area"
					},
					{
						"id": "ignore_witch",
						"label": "Ride on — she gives you the creeps",
						"outcome": {"kind": "none"},
						"result_text": "Ride on — she gives you the creeps"
					}
				],
				"image_type": "encounter",
				"text":
				"An old woman in ragged clothes stands knee-deep in the water, stirring something in a pot. She looks up at you with sharp, knowing eyes. 'I been expecting you.'"
			}
		},
		"title": "Tillhill Marsh Witch",
		"weight": 1
	}
}
