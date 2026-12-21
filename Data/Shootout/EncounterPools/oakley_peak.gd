extends Node


# Oakley Peak Zone regular-encounter pool, using the shared pool schema.
# The event outcome dispatcher and the NewspaperReportBuilder read this same
# file; weights are authored balance data.
var data = {
	"entries": [
		{ "encounter": "res://Data/Shootout/Encounters/OakleyPeakPatrol.gd", "weight": 3 },
		{ "encounter": "res://Data/Shootout/Encounters/OakleyPeakWaylay.gd", "weight": 2 },
		{ "encounter": "res://Data/Shootout/Encounters/OakleyPeakStandoff.gd", "weight": 1 },
	]
}