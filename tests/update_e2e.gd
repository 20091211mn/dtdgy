extends SceneTree
## End-to-end: the real boot scene downloads the latest published update pack from GitHub.
## Run from an unstamped tree (APP_BUILD = 0) so that any published build counts as newer.
var t := 0.0
var scene: Node
var done := false


func _process(delta: float) -> bool:
	if done:
		return false
	if scene == null:
		scene = load("res://scenes/boot.tscn").instantiate()
		root.add_child(scene)
		return false
	t += delta
	var build := AppInfo.current_build()
	if build > 0 and FileAccess.file_exists(AppInfo.PCK_PATH):
		var info = JSON.parse_string(FileAccess.get_file_as_string(AppInfo.INFO_PATH))
		var v = JSON.parse_string(FileAccess.get_file_as_string("user://updates/installed.json"))
		print("E2E OK build=", build, " info=", info, " pck_bytes=", FileAccess.open(AppInfo.PCK_PATH, FileAccess.READ).get_length())
		done = true
		quit(0)
	elif t > 120.0:
		print("E2E FAIL build=", build)
		done = true
		quit(1)
	return false
