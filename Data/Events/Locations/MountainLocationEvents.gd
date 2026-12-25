extends Node

var events = {
	"pass_claim_jumpers":
	{
		"id": "pass_claim_jumpers",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "challenge_claim_jumpers",
						"label": "Answer the challenge",
						"outcome": {"kind": "encounter", "poolZone": "oakley_peak"},
						"result_text": "Answer the challenge"
					},
					{
						"id": "withdraw_claim_jumpers",
						"label": "Withdraw out of range",
						"outcome": {"kind": "none"},
						"result_text": "Withdraw out of range"
					}
				],
				"image_type": "encounter",
				"text":
				"A warning shot cracks off the rocks overhead. A voice calls down that this claim belongs to someone else now."
			}
		},
		"title": "Pass Claim Jumpers",
		"weight": 1
	},
	"thin_air":
	{
		"id": "thin_air",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "rest_peak",
						"label": "Rest on the shelf",
						"outcome": {"kind": "none"},
						"result_text": "Rest on the shelf"
					},
					{
						"id": "push_peak",
						"label": "Push on before the weather turns",
						"outcome": {"kind": "none"},
						"result_text": "Push on before the weather turns"
					}
				],
				"image_type": "weather",
				"text":
				"The climb has left the party short of breath. A rock shelf offers a place to sit above the cloud line."
			}
		},
		"title": "Thin Air",
		"weight": 1
	}
}
