extends Node


# Tillhill Marsh Zone regular-encounter pool, using the shared pool schema.
# The event outcome dispatcher and the NewspaperReportBuilder read this same
# file; weights are authored balance data.
var data = {
	"entries": [
		{ "encounter": "res://Data/Shootout/Encounters/TillhillMarshPatrol.gd", "weight": 3 },
		{ "encounter": "res://Data/Shootout/Encounters/TillhillMarshWaylay.gd", "weight": 2 },
		{ "encounter": "res://Data/Shootout/Encounters/TillhillMarshStandoff.gd", "weight": 1 },
	]
}