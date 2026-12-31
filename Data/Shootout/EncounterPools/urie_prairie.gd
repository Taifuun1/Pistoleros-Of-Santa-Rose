extends Node


# Urie Prairie Zone regular-encounter pool, using the shared pool schema.
# The event outcome dispatcher and the NewspaperReportBuilder read this same
# file; weights are authored balance data.
var data = {
	"entries": [
		{ "encounter": "res://Data/Shootout/Encounters/UriePrairiePatrol.gd", "weight": 3 },
		{ "encounter": "res://Data/Shootout/Encounters/UriePrairieWaylay.gd", "weight": 2 },
		{ "encounter": "res://Data/Shootout/Encounters/UriePrairieStandoff.gd", "weight": 1 },
	]
}
