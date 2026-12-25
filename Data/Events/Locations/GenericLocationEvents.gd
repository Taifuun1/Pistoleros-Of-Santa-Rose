extends Node

var events = {
	"abandoned_claim":
	{
		"id": "abandoned_claim",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "search_claim",
						"label": "Look through the packs",
						"outcome": {"kind": "none"},
						"result_text": "Look through the packs"
					},
					{
						"id": "leave_claim",
						"label": "Leave the dead camp alone",
						"outcome": {"kind": "none"},
						"result_text": "Leave the dead camp alone"
					}
				],
				"image_type": "item",
				"text":
				"An old prospector's camp sits in a shallow hollow, its canvas torn and its tools rusted where they fell. A cold fire pit lies at the center."
			}
		},
		"title": "Abandoned Claim",
		"weight": 1
	},
	"bent_signpost":
	{
		"id": "bent_signpost",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "read_post",
						"label": "Study the scratched marks",
						"outcome": {"kind": "none"},
						"result_text": "Study the scratched marks"
					},
					{
						"id": "ignore_post",
						"label": "Trust your own bearings",
						"outcome": {"kind": "none"},
						"result_text": "Trust your own bearings"
					}
				],
				"image_type": "document",
				"text":
				"A weathered signpost leans at a fork in the trail. The painted letters have faded, but someone has scratched fresh directions into the wood."
			}
		},
		"title": "Bent Signpost",
		"weight": 1
	},
	"old_survey_stones":
	{
		"id": "old_survey_stones",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "trace_stones",
						"label": "Trace the line of stones",
						"outcome": {"kind": "text"},
						"result_text": "Trace the line of stones"
					},
					{
						"id": "pass_stones",
						"label": "Keep to the trail",
						"outcome": {"kind": "none"},
						"result_text": "Keep to the trail"
					}
				],
				"image_type": "nature",
				"text":
				"A line of carved stones runs across the ground, half swallowed by grass. They look far older than any map you have seen."
			}
		},
		"title": "Old Survey Stones",
		"weight": 1
	},
	"quiet_spring":
	{
		"id": "quiet_spring",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "rest_spring",
						"label": "Rest by the water",
						"outcome": {"amount": 1, "kind": "recover"},
						"result_text": "Rest by the water"
					},
					{
						"id": "fill_spring",
						"label": "Fill your canteens and move on",
						"outcome": {"kind": "none"},
						"result_text": "Fill your canteens and move on"
					}
				],
				"image_type": "nature",
				"text":
				"Between the rocks, a small spring bubbles up clear and cold. The horses settle at the sound of the water."
			}
		},
		"title": "Quiet Spring",
		"weight": 1
	},
	"prospectors_cache":
	{
		"id": "prospectors_cache",
		"title": "Prospector's Cache",
		"weight": 1,
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"text":
				"A stack of flat stones marks a hiding place beneath a ledge. Inside a waxed cloth sits a small pouch of ore and a neatly tied pack of supplies.",
				"image_type": "item",
				"choices":
				[
					{
						"id": "claim_prospector_cache",
						"label": "Take the cache",
						"result_text":
						"The ore is heavy and bright. You pocket it with a quiet word of thanks.",
						"outcome":
						{
							"kind": "loot",
							"money": 6,
							"items":
							[{"kind": "resource", "definition_id": "gold_nugget", "quantity": 1}]
						}
					},
					{
						"id": "leave_prospector_cache",
						"label": "Leave the cache for its owner",
						"result_text": "You replace the flat stones exactly as they were.",
						"outcome": {"kind": "none"}
					}
				]
			}
		}
	},
	"sinkhole_trail":
	{
		"id": "sinkhole_trail",
		"title": "Sinking Trail",
		"weight": 1,
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"text":
				"The ground dips without warning beneath the party's boots. A wide patch of trail has turned to soft clay, pulling at every step.",
				"image_type": "weather",
				"choices":
				[
					{
						"id": "abandon_heavy_soil",
						"label": "Drop the heaviest soil sacks to move quickly",
						"result_text":
						"A sack of soil sinks out of sight, but the party pulls free.",
						"outcome":
						{
							"kind": "resource_loss",
							"resources": [{"definition_id": "soil", "quantity": 1}]
						}
					},
					{
						"id": "haul_free_slowly",
						"label": "Haul everyone free slowly",
						"result_text": "It takes an hour of rope and mud, but nobody is hurt.",
						"outcome": {"kind": "none"}
					},
					{
						"id": "force_through_sinkhole",
						"label": "Run across before the ground gives way",
						"result_text":
						"A leg plunges deep and wrenches hard before you reach firm ground.",
						"outcome": {"kind": "injury", "amount": 2}
					}
				]
			}
		}
	},
	"herb_gatherer_cache":
	{
		"id": "herb_gatherer_cache",
		"title": "Gatherer's Cache",
		"weight": 1,
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"text":
				"A cedar box sits tucked beneath a flowering bush, its lid bound with waxed cord. A stoppered bottle and a neat packet of dried leaves rest inside.",
				"image_type": "item",
				"choices":
				[
					{
						"id": "take_herbal_cache",
						"label": "Take the dried herbs and tonic",
						"result_text":
						"You tuck the bottle and leaf packet into your packs. The herbs smell sharp and clean.",
						"outcome":
						{
							"kind": "loot",
							"money": 4,
							"items": [{"kind": "item", "definition_id": "paregoric", "quantity": 1}]
						}
					},
					{
						"id": "leave_herbal_cache",
						"label": "Leave the box for the next gatherer",
						"result_text": "You close the lid and leave the cache undisturbed.",
						"outcome": {"kind": "none"}
					}
				]
			}
		}
	},
	"fragrant_bloom":
	{
		"id": "fragrant_bloom",
		"title": "Fragrant Bloom",
		"weight": 1,
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"text":
				"A cluster of pale blossoms opens beside the path, giving off a sharp, clean scent that cuts through the dust.",
				"image_type": "nature",
				"choices":
				[
					{
						"id": "breathe_bloom",
						"label": "Crush a blossom and breathe deeply",
						"result_text":
						"The fragrance clears one member's head and steadies their hands.",
						"outcome":
						{
							"kind": "modifier",
							"modifier_id": "steady_hands",
							"scope": "member",
							"shootouts": 1
						}
					},
					{
						"id": "leave_bloom",
						"label": "Leave the bloom undisturbed",
						"result_text": "You pass the blossoms without touching them.",
						"outcome": {"kind": "none"}
					}
				]
			}
		}
	},
	"briar_tangle":
	{
		"id": "briar_tangle",
		"title": "Briar Tangle",
		"weight": 1,
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"text":
				"Thorny briars have grown across the narrow path. The horses toss their heads and refuse to push through the worst of it.",
				"image_type": "nature",
				"choices":
				[
					{
						"id": "cut_through_briars",
						"label": "Hack a path through the briars",
						"result_text":
						"The party forces a gap through the thorns, and everyone comes out scraped and bleeding.",
						"outcome": {"kind": "injury", "amount": 1}
					},
					{
						"id": "follow_deer_track",
						"label": "Follow the narrow deer track around",
						"result_text":
						"It takes longer, but the party skirts the briars without a scratch.",
						"outcome": {"kind": "none"}
					}
				]
			}
		}
	}
}
