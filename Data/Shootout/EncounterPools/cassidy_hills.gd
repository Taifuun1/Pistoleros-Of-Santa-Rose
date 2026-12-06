extends Node


# Cassidy Hills Zone regular-encounter pool, using the shared pool schema.
# The event outcome dispatcher and the NewspaperReportBuilder read this same
# file; weights are authored balance data. Only encounters whose enemy
# composition exists are listed.
var data = {
	"entries": [
		{ "encounter": "res://Data/Shootout/Encounters/CassidyHillsPatrol.gd", "weight": 3 },
		{ "encounter": "res://Data/Shootout/Encounters/CassidyHillsWaylay.gd", "weight": 2 },
		{ "encounter": "res://Data/Shootout/Encounters/CassidyHillsStandoff.gd", "weight": 1 },
	]
}
