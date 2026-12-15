extends PanelContainer

## Persistent On-Trail indicator owned by SceneManager. The indicator is visible
## only while the Locations domain reports On Trail; scene identity never drives it.

var locationsProvider: Node = null
var _boundLocations: Node = null


func _ready() -> void:
	if locationsProvider == null:
		locationsProvider = get_node_or_null("/root/Locations")
	bindLocations(locationsProvider)


## param: provider Node exposing isOnTrail() and trailStateChanged, or null.
func bindLocations(provider: Node) -> void:
	if _boundLocations != null and is_instance_valid(_boundLocations) and _boundLocations.has_signal("trailStateChanged"):
		var oldCallback := Callable(self, "_onTrailStateChanged")
		if _boundLocations.is_connected("trailStateChanged", oldCallback):
			_boundLocations.disconnect("trailStateChanged", oldCallback)
	_boundLocations = provider
	if provider != null and provider.has_signal("trailStateChanged"):
		var callback := Callable(self, "_onTrailStateChanged")
		if !provider.is_connected("trailStateChanged", callback):
			provider.connect("trailStateChanged", callback)
	refresh()


func refresh() -> void:
	var onTrail: bool = _boundLocations != null and is_instance_valid(_boundLocations) and _boundLocations.has_method("isOnTrail") and bool(_boundLocations.isOnTrail())
	visible = onTrail
	var label = get_node_or_null("MarginContainer/Content/Label")
	if label is Label:
		label.text = "On Trail" if onTrail else ""


func _onTrailStateChanged(_onTrail: bool) -> void:
	refresh()


func _exit_tree() -> void:
	if _boundLocations != null and is_instance_valid(_boundLocations) and _boundLocations.has_signal("trailStateChanged"):
		var callback := Callable(self, "_onTrailStateChanged")
		if _boundLocations.is_connected("trailStateChanged", callback):
			_boundLocations.disconnect("trailStateChanged", callback)
	_boundLocations = null
