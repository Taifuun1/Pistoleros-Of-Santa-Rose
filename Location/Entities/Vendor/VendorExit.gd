extends "res://Nodes/Interaction/LocationInteractable.gd"

## Vendor room exit (Docs/System Design/Iterative/Location Vendors Implementation.md).
## SceneManager restores the captured parent Location and safe door spawn
## position.

func activate() -> void:
	if !canActivate():
		return
	if !HelperFunctions.exitVendorRoom():
		return
	activated.emit(self)
