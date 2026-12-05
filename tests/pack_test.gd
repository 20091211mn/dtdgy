extends SceneTree
## Loads an update pack on top of the project and checks that its files override the base.
## UPDATE_PCK=<file> EXPECT_BUILD=<n> godot --headless --path . --script res://tests/pack_test.gd


func _init() -> void:
	var expect := int(OS.get_environment("EXPECT_BUILD"))
	var ok := ProjectSettings.load_resource_pack(OS.get_environment("UPDATE_PCK"), true)
	var s: GDScript = load("res://scripts/content_version.gd")
	var got: int = s.get_script_constant_map()["CONTENT_BUILD"]
	var boot_ok := load("res://scripts/boot.gd") != null and load("res://scripts/appinfo.gd") != null
	print("loaded=", ok, " content_build=", got, " expected=", expect, " boot_present=", boot_ok)
	var good := ok and got == expect and boot_ok
	print("PACKTEST ", "OK" if good else "FAIL")
	quit(0 if good else 1)
