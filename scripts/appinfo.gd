class_name AppInfo
extends RefCounted
## Build info and update-pack helpers.
## IMPORTANT: this file and boot.gd / boot.tscn are NOT part of update packs
## (see the *Update presets in export_presets.cfg), so they always come from the
## installed app. Changing them requires installing a new app build.

## Stamped by CI (build number of the installed app). 0 when running from source.
const APP_BUILD := 0
const REPO := "20091211mn/dtdgy"
const RELEASES_PAGE := "https://github.com/20091211mn/dtdgy/releases/latest"
const VERSION_URL := "https://github.com/20091211mn/dtdgy/releases/latest/download/version.json"

const DIR := "user://updates"
const PCK_PATH := "user://updates/update.pck"
const TMP_PATH := "user://updates/update.tmp"
const INFO_PATH := "user://updates/installed.json"
const FLAG_PATH := "user://updates/pending.flag"


static func current_build() -> int:
	return int(Engine.get_meta("content_build", APP_BUILD))


static func _remove_update() -> void:
	for p in [PCK_PATH, INFO_PATH, FLAG_PATH, TMP_PATH]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


## Loads a previously downloaded update pack (if it is newer than the app itself).
## If the previous launch with an update never reached the menu, the update is
## considered broken and is removed (automatic rollback).
static func apply_installed() -> int:
	if Engine.has_meta("content_build"):
		return current_build()
	var b := APP_BUILD
	if FileAccess.file_exists(FLAG_PATH):
		_remove_update()
	elif FileAccess.file_exists(INFO_PATH) and FileAccess.file_exists(PCK_PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(INFO_PATH))
		if d is Dictionary and int(d.get("build", 0)) > APP_BUILD:
			var f := FileAccess.open(FLAG_PATH, FileAccess.WRITE)
			if f != null:
				f.store_string("1")
				f.close()
			if ProjectSettings.load_resource_pack(PCK_PATH, true):
				b = int(d["build"])
			else:
				_remove_update()
	Engine.set_meta("content_build", b)
	return b


## Registers a freshly downloaded pack as installed. Returns true on success.
static func install_downloaded(build: int, sha256: String) -> bool:
	if FileAccess.file_exists(PCK_PATH):
		DirAccess.remove_absolute(PCK_PATH)
	if DirAccess.rename_absolute(TMP_PATH, PCK_PATH) != OK:
		return false
	var f := FileAccess.open(INFO_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify({"build": build, "sha256": sha256}))
	f.close()
	if FileAccess.file_exists(FLAG_PATH):
		DirAccess.remove_absolute(FLAG_PATH)
	return true


## Called by the game once the main menu is up: the update works, keep it.
static func mark_ok() -> void:
	if FileAccess.file_exists(FLAG_PATH):
		DirAccess.remove_absolute(FLAG_PATH)
