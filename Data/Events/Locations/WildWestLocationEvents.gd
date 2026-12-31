extends Node

var events = {
	"wild_west_waylayers":
	{
		"id": "wild_west_waylayers",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "fight_wild_west_waylayers",
						"label": "Draw and dare them down",
						"outcome": {"kind": "encounter", "poolZone": "wild_west"},
						"result_text": "Draw and dare them down"
					},
					{
						"id": "avoid_wild_west_waylayers",
						"label": "Dismount and step back",
						"outcome": {"kind": "none"},
						"result_text": "Dismount and step back"
					}
				],
				"image_type": "encounter",
				"text":
				"A rope stretches low across the canyon track. On the ledge above, armed riders wait for you to notice them."
			}
		},
		"title": "Wild West Waylayers",
		"weight": 1
	},
	"tracks_in_red_dust":
	{
		"id": "tracks_in_red_dust",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "follow_red_tracks",
						"label": "Follow the tracks a short way",
						"outcome": {"kind": "none"},
						"result_text": "Follow the tracks a short way"
					},
					{
						"id": "ignore_red_tracks",
						"label": "Stay on the known trail",
						"outcome": {"kind": "none"},
						"result_text": "Stay on the known trail"
					}
				],
				"image_type": "animal",
				"text":
				"Fresh hoofprints cross the trail and vanish behind a sandstone shelf. One set drags as though a wounded horse passed this way."
			}
		},
		"title": "Tracks in Red Dust",
		"weight": 1
	}
}
