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
						"label": "Dig for survivors",
						"outcome": {"amount": 2, "kind": "injury"},
						"result_text": "Dig for survivors"
					},
					{
						"id": "search_shaft",
						"label": "Look for another way down",
						"outcome": {"kind": "none"},
						"result_text": "Look for another way down"
					},
					{
						"id": "leave_shaft",
						"label": "Mark it and keep moving",
						"outcome": {"kind": "none"},
						"result_text": "Mark it and keep moving"
					}
				],
				"image_type": "nature",
				"text":
				"A timber frame has given way over an old shaft, and the hillside is still sliding into the hole. Fresh boot prints lead right up to the collapse and stop."
			}
		},
		"title": "Caved Shaft",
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
						"outcome": {"kind": "encounter", "poolZone": "cassidy_hills"},
						"result_text": "Draw on the claim jumpers"
					},
					{
						"id": "leave_claim_jumpers",
						"label": "Ride around the claim",
						"outcome": {"kind": "none"},
						"result_text": "Ride around the claim"
					}
				],
				"image_type": "encounter",
				"text":
				"Three armed men are pulling a sluice apart at the creek ford, tossing another crew's tools down the bank. One of them spots you and rests a rifle on his shoulder, waiting to see what you do."
			}
		},
		"title": "Claim Jumpers",
		"weight": 1
	}
}
