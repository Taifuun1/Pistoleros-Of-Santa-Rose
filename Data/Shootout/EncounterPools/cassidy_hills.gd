extends Node


# Cassidy Hills Zone regular-encounter pool (commit 20; same shared pool schema
# as the other Zones). The event outcome dispatcher and the
# NewspaperReportBuilder read this same file; weights are authored balance data.
# Only encounters whose enemy composition really exists are listed.
var data = {
	"entries": [
		{ "encounter": "res://Data/Shootout/Encounters/CassidyHillsPatrol.gd", "weight": 3 },
		{ "encounter": "res://Data/Shootout/Encounters/CassidyHillsWaylay.gd", "weight": 2 },
		{ "encounter": "res://Data/Shootout/Encounters/CassidyHillsStandoff.gd", "weight": 1 },
	]
}
