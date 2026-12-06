extends SceneTree
## Loads an update pack on top of the project and checks that its files override the base.
## UPDATE_PCK=<file> EXPECT_BUILD=<n> godot --headless --path . --script res://tests/pack_test.gd


func _init() -> void:
	var expect := int(OS.get_environment("EXPECT_BUILD"))
	var ok := ProjectSettings.load_resource_pack(OS.get_environment("UPDATE_PCK"), true)
	var s: GDScript = load("res://scripts/content_version.gd")
	var got: int = s.get_script_constant_map()["CONTENT_BUILD"]
	# boot.gd / appinfo.gd carry a marker only in the base tree; if the pack contained
	# them they would replace the base files and the marker would be gone.
	var boot_s: GDScript = load("res://scripts/boot.gd")
	var app_s: GDScript = load("res://scripts/appinfo.gd")
	var boot_ok: bool = boot_s.get_script_constant_map().has("PACK_MARKER") \
			and app_s.get_script_constant_map().has("PACK_MARKER")
	print("loaded=", ok, " content_build=", got, " expected=", expect, " base_files_kept=", boot_ok)
	var good := ok and got == expect and boot_ok
	print("PACKTEST ", "OK" if good else "FAIL")
	quit(0 if good else 1)
