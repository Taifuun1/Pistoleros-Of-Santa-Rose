extends Node

var events = {
	"caved_shaft":
	{
		"id": "caved_shaft",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "dig_shaft",
						"label": "Dig for loot",
						"outcome": {
							"kind": "sequence",
							"outcomes": [
								{ "kind": "resource_loss", "resources": [ { "definition_id": "shovel", "quantity": 1 } ] },
								{
									"kind": "loot",
									"table": "res://Data/Shootout/LootTables/CassidyHillsMineShaft.gd"
								}
							]
						},
						"result_text": "The Pistoleros dig for loot. They find cash and gold!"
					},
					{
						"id": "search_around_shaft",
						"label": "Look around",
						"outcome": {
							"kind": "loot",
									"table": "res://Data/Shootout/LootTables/GenericVariedSupplies.gd"
						},
						"result_text": "The Pistoleros look around the shaft for any valuables. They find supplies scattered about."
					},
					{
						"id": "search_bags",
						"label": "Search the bags",
						"outcome": {
							"kind": "loot",
							"table": "res://Data/Shootout/LootTables/CassidyHillsMineShaftBags.gd"
						},
						"result_text": "The Pistoleros search the bags in the shack. There's a lot of usable equipment in the bags."
					}
				],
				"text": "A timber frame has given way over an old shaft, and the hillside is still sliding into the hole. There's bags laying in a nearby shack."
			}
		},
		"title": "Caved mineshaft",
		"weight": 1
	},
	"prospectors_creek":
	{
		"id": "prospectors_creek",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "prospect_creek",
						"label": "Prospect the creek",
						"outcome": {
							"kind": "random",
							"outcomes":
							[
								{
									"id": "creek_loot",
									"weight": 1,
									"result_text": "It's gold!",
									"outcome":
									{
										"kind": "loot",
										"table": "res://Data/Shootout/LootTables/CassidyHillsProspectCreek.gd"
									}
								},
								{
									"id": "creek_nothing",
									"weight": 1,
									"result_text": "It was a shiny fish! They find nothing in the creek.",
									"outcome": { "kind": "none" }
								}
							]
						},
						"result_text": "The Pistoleros prospect the glimmering in the water."
					},
					{
						"id": "prospect_creek_beach",
						"label": "Prospect the creek beach",
						"outcome": {
							"kind": "random",
							"outcomes":
							[
								{
									"id": "creek_loot",
									"weight": 1,
									"result_text": "They find an old piece of equipment.",
									"outcome":
									{
										"kind": "loot",
										"table": "res://Data/Shootout/LootTables/GenericRareWeapon.gd"
									}
								},
								{
									"id": "creek_nothing",
									"weight": 1,
									"result_text": "They find nothing in the creek beach.",
									"outcome": { "kind": "none" }
								}
							]
						},
						"result_text": "The Pistoleros prospect the creek beach instead."
					}
				],
				"text": "The Pistoleros follow a creek downstream. Suddenly, Morrison spots something glimmering in the rapids."
			}
		},
		"title": "Prospectors creek",
		"weight": 1
	},
	"claim_jumpers":
	{
		"id": "claim_jumpers",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "fight_claim_jumpers",
						"label": "Draw on the claim jumpers",
						"outcome": {
							"kind": "encounter",
							"encounter": "res://Data/Shootout/Encounters/CassidyHillsClaimJumpers.gd",
							"zoneId": "cassidy_hills"
						},
						"result_text": "The Pistoleros draw on the claim jumpers. Shoot 'em!"
					},
					{
						"id": "leave_claim_jumpers",
						"label": "Ride around the claim",
						"outcome": { "kind": "none" },
						"result_text": "The Pistoleros ride around the claim."
					}
				],
				"text": "Three armed men are pulling a sluice apart at the creek ford, tossing another crew's tools down the bank. One of them spots you and rests a rifle on his shoulder, waiting to see what you do."
			}
		},
		"title": "Claim Jumpers",
		"weight": 1
	},
	"rockslide":
	{
		"id": "rockslide",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "hug_hillside",
						"label": "Hug the hillside",
						"outcome": {
							"kind": "random",
							"outcomes":
							[
								{
									"id": "hug_hillside_hurt",
									"weight": 3,
									"result_text": "The rolling rocks pelt the party members, injuring them.",
									"outcome":
									{
										"kind": "injury",
										"amount": 4
									}
								},
								{
									"id": "hug_hillside_unhurt",
									"weight": 2,
									"result_text": "The rolling rocks harmelessly fall around the party members.",
									"outcome": { "kind": "none" }
								}
							]
						},
						"result_text": "The Pistoleros hug the hillside as the earth and rock fall around them."
					},
					{
						"id": "run",
						"label": "Run!",
						"outcome": {
							"kind": "random",
							"outcomes":
							[
								{
									"id": "run_hillside_hurt",
									"weight": 3,
									"result_text": "The Pistoleros book it out of the rockslide, but the rocks fall too fast. The party is injured.",
									"outcome":
									{
										"kind": "injury",
										"amount": 7
									}
								},
								{
									"id": "run_hillside_unhurt",
									"weight": 2,
									"result_text": "The Pistoleros book it out of the rockslide right before the rocks fall on them. The adrenaline shook of the trails weariness!",
									"outcome":
									{
										"kind": "modifier",
										"modifier_id": "reinvigorated",
										"scope": "party",
										"shootouts": 2
									}
								}
							]
						},
						"result_text": "The Pistoleros run as fast as they can, away from the falling earth and rock."
					}
				],
				"text":
				"The party walks on a precarious ledge. From the top of the rocky hill, a rumbling noise is heard. The moving rocks soon turn into and avalanche."
			}
		},
		"title": "Rockslide!",
		"weight": 1
	},
	"cassidy_hills_outlaw_camp":
	{
		"id": "cassidy_hills_outlaw_camp",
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
							"encounter": "res://Data/Shootout/Encounters/CassidyHillsOutlaw.gd",
							"zoneId": "cassidy_hills"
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
										"table": "res://Data/Shootout/LootTables/CassidyHillsWeaponOrEquipment.gd"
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
										"encounter": "res://Data/Shootout/Encounters/CassidyHillsOutlaw.gd",
										"zoneId": "cassidy_hills"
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
				"The Pistoleros come across a camp of outlaws in the hills. As the party approaches from the bushes, Aiyana points out a strongbox resting in the middle of the camp."
			}
		},
		"title": "Cassidy Hills outlaw camp",
		"weight": 1
	}
}
