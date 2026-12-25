extends Node

var events = {
	"abandoned_wagon":
	{
		"id": "abandoned_wagon",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "search_wagon",
						"label": "Search the wreckage",
						"outcome":
						{
							"items":
							[{"definition_id": "paregoric", "kind": "item", "quantity": 1}],
							"kind": "loot",
							"money": 8
						},
						"result_text": "Search the wreckage"
					},
					{
						"id": "track_wagon",
						"label": "Look for tracks",
						"outcome": {"kind": "none"},
						"result_text": "Look for tracks"
					},
					{
						"id": "ignore_wagon",
						"label": "Leave it be",
						"outcome": {"kind": "none"},
						"result_text": "Leave it be"
					}
				],
				"image_type": "item",
				"text":
				"An overturned wagon sits at the side of the trail. The horses are gone and the cargo is scattered. No sign of the owners anywhere."
			}
		},
		"title": "Abandoned Wagon",
		"weight": 1
	},
	"campfire_remains":
	{
		"id": "campfire_remains",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "take_campfire_food",
						"label": "Help yourself to the food",
						"outcome": {"amount": 2, "kind": "recover"},
						"result_text": "Help yourself to the food"
					},
					{
						"id": "search_campfire",
						"label": "Search the camp",
						"outcome": {"kind": "none"},
						"result_text": "Search the camp"
					},
					{
						"id": "ignore_campfire",
						"label": "Move on quickly",
						"outcome": {"kind": "none"},
						"result_text": "Move on quickly"
					}
				],
				"image_type": "item",
				"text":
				"The ashes of a recent campfire still smolder at the side of the trail. Whoever was here left in a hurry — there's food still on the pan."
			}
		},
		"title": "Campfire Remains",
		"weight": 1
	},
	"dust_storm":
	{
		"id": "dust_storm",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "push_dust_storm",
						"label": "Push through it",
						"outcome": {"amount": 4, "kind": "injury"},
						"result_text": "Push through it"
					},
					{
						"id": "shelter_dust_storm",
						"label": "Find shelter and wait it out",
						"outcome": {"kind": "none"},
						"result_text": "Find shelter and wait it out"
					},
					{
						"id": "avoid_dust_storm",
						"label": "Turn back and go around",
						"outcome": {"kind": "none"},
						"result_text": "Turn back and go around"
					}
				],
				"image_type": "weather",
				"text":
				"A wall of red dust rolls across the plains toward you. The wind picks up and visibility drops fast. You need to make a decision quickly."
			}
		},
		"title": "Dust Storm",
		"weight": 1
	},
	"injured_traveler":
	{
		"id": "injured_traveler",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "help_traveler",
						"label": "Help patch him up",
						"outcome": {"kind": "none"},
						"result_text": "Help patch him up"
					},
					{
						"id": "question_traveler",
						"label": "Ask what happened first",
						"outcome": {"kind": "none"},
						"result_text": "Ask what happened first"
					},
					{
						"id": "ignore_traveler",
						"label": "Ride on — could be a trap",
						"outcome": {"kind": "none"},
						"result_text": "Ride on — could be a trap"
					}
				],
				"image_type": "encounter",
				"text":
				"A man is slumped against a boulder by the roadside, clutching his side. He looks up at you with desperate eyes. 'Please... bandits got me good.'"
			}
		},
		"title": "Injured Traveler",
		"weight": 1
	},
	"rattlesnake":
	{
		"id": "rattlesnake",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "shoot_snake",
						"label": "Shoot the snake",
						"outcome": {"kind": "none"},
						"result_text": "Shoot the snake"
					},
					{
						"id": "avoid_snake",
						"label": "Carefully steer around it",
						"outcome": {"kind": "none"},
						"result_text": "Carefully steer around it"
					},
					{
						"id": "scare_snake",
						"label": "Try to scare it off",
						"outcome": {"kind": "none"},
						"result_text": "Try to scare it off"
					}
				],
				"image_type": "animal",
				"text":
				"Your horse rears up suddenly! A rattlesnake coils in the middle of the trail, shaking its tail in warning. The horses are spooked."
			}
		},
		"title": "Rattlesnake",
		"weight": 1
	},
	"wandering_stranger":
	{
		"id": "wandering_stranger",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "greet_stranger",
						"label": "Greet them warmly",
						"outcome": {"kind": "none"},
						"result_text": "Greet them warmly"
					},
					{
						"id": "cautious_stranger",
						"label": "Keep your hand near your iron",
						"outcome": {"kind": "none"},
						"result_text": "Keep your hand near your iron"
					},
					{
						"id": "ignore_stranger",
						"label": "Ride past without a word",
						"outcome": {"kind": "none"},
						"result_text": "Ride past without a word"
					}
				],
				"image_type": "encounter",
				"text":
				"A lone rider appears on the horizon, slowly making their way toward you. They tip their hat as they approach, eyes scanning your group carefully."
			}
		},
		"title": "Wandering Stranger",
		"weight": 1
	},
	"wanted_poster":
	{
		"id": "wanted_poster",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "note_bounty",
						"label": "Take note of the bounty",
						"outcome": {"kind": "none"},
						"result_text": "Take note of the bounty"
					},
					{
						"id": "tear_poster",
						"label": "Tear it down",
						"outcome": {"kind": "none"},
						"result_text": "Tear it down"
					},
					{
						"id": "ignore_poster",
						"label": "Ride on",
						"outcome": {"kind": "none"},
						"result_text": "Ride on"
					}
				],
				"image_type": "document",
				"text":
				"Nailed to a fence post is a fresh wanted poster. The face on it looks vaguely familiar. The reward is substantial — dead or alive."
			}
		},
		"title": "Wanted Poster",
		"weight": 1
	},
	"injured_medicine_wagon":
	{
		"id": "injured_medicine_wagon",
		"title": "Injured Medicine Wagon",
		"weight": 1,
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"text":
				"A canvas-topped medicine wagon sits crooked beside the trail with one wheel cracked clean through. Its driver is trying to brace the axle alone while a case of bottles rattles at every gust.",
				"image_type": "item",
				"choices":
				[
					{
						"id": "repair_wheel",
						"label": "Help brace the broken wheel",
						"next_step": "repair_wheel"
					},
					{
						"id": "ask_remedies",
						"label": "Ask about the remedies in his case",
						"next_step": "inspect_remedies"
					},
					{
						"id": "pass_wagon",
						"label": "Ride past the stranded wagon",
						"result_text": "You leave the stranded wagon behind and keep to the trail.",
						"outcome": {"kind": "none"}
					}
				]
			},
			"repair_wheel":
			{
				"text":
				"Together you wedge a spare plank under the axle and bind it with wet rawhide. The driver wipes his hands and reaches into the case for a bottle.",
				"image_type": "item",
				"choices":
				[
					{
						"id": "accept_draught",
						"label": "Accept a draught in thanks",
						"next_step": "choose_draught"
					},
					{
						"id": "refuse_payment",
						"label": "Refuse payment and move on",
						"result_text":
						"He tips his hat and promises your kindness will not be forgotten.",
						"outcome": {"kind": "none"}
					}
				]
			},
			"choose_draught":
			{
				"text":
				"He holds up two bottles: one amber and smelling of cinnamon, the other dark and bitter enough to make your eyes water.",
				"image_type": "item",
				"choices":
				[
					{
						"id": "take_steadying_draught",
						"label": "Take the amber tonic",
						"result_text":
						"Warmth spreads through the party. One member's hands feel steadier already.",
						"outcome":
						{
							"kind": "modifier",
							"modifier_id": "steady_hands",
							"scope": "member",
							"shootouts": 2
						}
					},
					{
						"id": "take_bitter_purge",
						"label": "Take the bitter bottle",
						"result_text":
						"The bitter dose clears the trail dust from your lungs and eases your aches.",
						"outcome": {"kind": "recover", "amount": 2}
					},
					{
						"id": "share_amber_tonic",
						"label": "Share the amber tonic with the whole party",
						"result_text":
						"You pass the bottle around. Every hand in the company settles a little steadier.",
						"outcome":
						{
							"kind": "modifier",
							"modifier_id": "steady_hands",
							"scope": "party",
							"shootouts": 1
						}
					}
				]
			},
			"inspect_remedies":
			{
				"text":
				"The case holds rows of tinctures wrapped in straw. The driver names his prices without apology: gold for the amber bottle, a pelt for the dark tonic.",
				"image_type": "item",
				"choices":
				[
					{
						"id": "buy_steadying_draught",
						"label": "Trade a gold nugget for the amber tonic",
						"result_text":
						"The gold changes hands and the steadying tonic finds a safe pocket.",
						"outcome":
						{
							"kind": "trade",
							"resources": [{"definition_id": "gold_nugget", "quantity": 1}],
							"modifier_id": "steady_hands",
							"scope": "member",
							"shootouts": 2
						}
					},
					{
						"id": "buy_mitigation",
						"label": "Trade a pelt for the dark steadying tonic",
						"result_text":
						"The pelt buys a bitter draught that steadies nerves already badly rattled.",
						"outcome":
						{
							"kind": "trade",
							"resources": [{"definition_id": "pelt", "quantity": 1}],
							"modifier_id": "shaken_less",
							"scope": "party",
							"shootouts": 2
						}
					},
					{
						"id": "leave_remedies",
						"label": "Leave the case closed",
						"result_text": "You wish him a dry road and ride on.",
						"outcome": {"kind": "none"}
					}
				]
			}
		}
	},
	"bitter_spring":
	{
		"id": "bitter_spring",
		"title": "Bitter Spring",
		"weight": 1,
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"text":
				"The spring behind the rocks looks clean, but a sour mineral smell hangs over the water. The horses sniff it and turn away.",
				"image_type": "nature",
				"choices":
				[
					{
						"id": "drink_bitter_water",
						"label": "Drink and refill the canteens",
						"result_text":
						"The water turns every stomach in the party. Everyone rides on edge.",
						"outcome":
						{
							"kind": "modifier",
							"modifier_id": "shaken",
							"scope": "party",
							"shootouts": 2
						}
					},
					{
						"id": "one_drinks_first",
						"label": "Let one of the party test the spring first",
						"result_text":
						"One of the party drinks alone and spends the next mile fighting a sour stomach.",
						"outcome":
						{
							"kind": "modifier",
							"modifier_id": "shaken",
							"scope": "member",
							"shootouts": 2
						}
					},
					{
						"id": "leave_bitter_spring",
						"label": "Leave the spring untouched",
						"result_text": "You water nothing here and keep the canteens sealed.",
						"outcome": {"kind": "none"}
					}
				]
			}
		}
	},
	"muddy_crossing":
	{
		"id": "muddy_crossing",
		"title": "Muddy Crossing",
		"weight": 1,
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"text":
				"Rain has turned the ford into a waist-deep churn of red mud. The wagon can cross, but not without losing something to the current.",
				"image_type": "weather",
				"choices":
				[
					{
						"id": "lighten_the_packs",
						"label": "Lighten the packs before wading across",
						"result_text":
						"You cut a bundle of pelts loose. It vanishes into the muddy water.",
						"outcome":
						{
							"kind": "resource_loss",
							"resources": [{"definition_id": "pelt", "quantity": 1}]
						}
					},
					{
						"id": "force_the_crossing",
						"label": "Force the crossing as you are",
						"result_text":
						"The current slams a wheel into a submerged rock. Someone is thrown hard against the boards.",
						"outcome": {"kind": "injury", "amount": 2}
					},
					{
						"id": "find_dry_ground",
						"label": "Follow the bank to firmer ground",
						"result_text":
						"The detour costs time, but the party reaches the far side dry and whole.",
						"outcome": {"kind": "none"}
					}
				]
			}
		}
	}
}
