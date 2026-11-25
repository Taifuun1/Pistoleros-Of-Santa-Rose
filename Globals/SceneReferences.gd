extends RefCounted

## Scene ownership lookups for gameplay nodes. Production scenes live under
## SceneManager's CurrentScene container, so get_tree().current_scene is the
## manager's root, not the authored Location/Overworld. Direct scene runs (F6
## and focused scene tests) have no SceneManager and fall back to the tree's
## current scene.

static func gameplayScene(tree: SceneTree, fallback: Node = null, requester: Node = null) -> Node:
	if tree == null:
		return null
	var manager = tree.root.get_node_or_null("SceneManager")
	if manager != null and manager.has_method("get_current_scene"):
		var current = manager.call("get_current_scene")
		# A fixture attached outside the active gameplay scene (for example a
		# focused scene test running alongside SceneManager) must keep using its
		# own tree rather than inheriting an unrelated manager scene.
		if current != null and (requester == null or current == requester or current.is_ancestor_of(requester)):
			return current
	if fallback != null and is_instance_valid(fallback):
		return fallback
	return tree.current_scene


## The authored Location root beneath the generic Location wrapper. The wrapper
## contains the real scene (for example FinchPond) as a child.
static func locationRoot(node: Node, fallback: Node = null) -> Node:
	if node == null:
		return null
	var scene := gameplayScene(node.get_tree(), fallback, node)
	if scene != null:
		var root := _findLocationRoot(scene)
		if root != null:
			return root
	var cursor := node
	while cursor != null:
		if _ownsLocationPlayer(cursor):
			return cursor
		cursor = cursor.get_parent()
	return null


static func locationPlayer(node: Node, fallback: Node = null) -> Node:
	var root := locationRoot(node, fallback)
	if root == null:
		return null
	var tree := root.get_tree()
	if tree != null:
		for actor in tree.get_nodes_in_group("location_player"):
			if actor is Node2D and root.is_ancestor_of(actor):
				return actor
	return root.get_node_or_null("Entities/Actors/PlayerActor")


static func _findLocationRoot(scene: Node) -> Node:
	if scene == null:
		return null
	if _ownsLocationPlayer(scene):
		return scene
	for child in scene.get_children():
		if _ownsLocationPlayer(child):
			return child
	for child in scene.get_children():
		var nested := _findLocationRoot(child)
		if nested != null:
			return nested
	return null


static func _ownsLocationPlayer(scene: Node) -> bool:
	return scene != null and scene.get_node_or_null("Entities/Actors/PlayerActor") != null
