extends Node

var events = {
	"ridge_riders":
	{
		"id": "ridge_riders",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "face_ridge_riders",
						"label": "Stand your ground",
						"outcome": {"kind": "encounter", "poolZone": "cassidy_hills"},
						"result_text": "Stand your ground"
					},
					{
						"id": "avoid_ridge_riders",
						"label": "Take the lower switchback",
						"outcome": {"kind": "none"},
						"result_text": "Take the lower switchback"
					}
				],
				"image_type": "encounter",
				"text":
				"Hoofbeats approach along the ridgeline. Three riders rein in above you, blocking the narrow path down."
			}
		},
		"title": "Ridge Riders",
		"weight": 1
	},
	"wind_carved_marker":
	{
		"id": "wind_carved_marker",
		"start_step": "start",
		"steps":
		{
			"start":
			{
				"choices":
				[
					{
						"id": "follow_marker",
						"label": "Follow the marker",
						"outcome": {"kind": "none"},
						"result_text": "Follow the marker"
					},
					{
						"id": "ignore_marker",
						"label": "Continue along the ridge",
						"outcome": {"kind": "none"},
						"result_text": "Continue along the ridge"
					}
				],
				"image_type": "nature",
				"text":
				"A flat stone bears a spiral carved deep enough to survive years of hill wind. It points toward a sheltered gully."
			}
		},
		"title": "Wind-Carved Marker",
		"weight": 1
	}
}
