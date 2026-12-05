extends SceneTree
## Starts the real boot scene (update check -> main menu) for a few seconds.
var t := 0.0
var scene: Node


func _process(delta: float) -> bool:
	if scene == null:
		scene = load("res://scenes/boot.tscn").instantiate()
		root.add_child(scene)
		return false
	t += delta
	if t > 7.0:
		print("BOOT OK ", current_scene)
		quit(0)
	return false
