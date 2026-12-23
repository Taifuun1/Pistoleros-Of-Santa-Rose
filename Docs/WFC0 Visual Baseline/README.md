# WFC 0 Visual References

Captured 2026-12-23 in a real 640×360 Godot window at Clearwater Grove seed `20261210`, before any WFC repair:

- `camera_top_left.png`, `camera_top_right.png`, `camera_bottom_left.png`, `camera_bottom_right.png` — the current Camera2D limits at each corner.
- `crossing_origin.png` — the entry chunk's right opening before crossing.
- `crossing_destination.png` — chunk `(2, 1)` after the third on-demand crossing.

These are baseline evidence, not approved final art. The corresponding measurements and the defects they characterize are recorded in [Testing](../System%20Design/Testing.md#wfc-0-characterization-baseline).

Re-capture with:

```sh
godot --path . --resolution 640x360 res://Tests/TestWFCCharacterization.tscn -- --wfc0-capture
```
