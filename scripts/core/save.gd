extends RefCounted
## Save/load to user://save.json.
##  - atomic-ish writes: temp file -> previous save becomes .bak -> new file renamed in place;
##  - corrupted main file falls back to .bak;
##  - saves from a newer version are refused;
##  - loaded data is sanitized (types, ranges, unknown ids) and events are never persisted;
##  - NO offline progression: saved_at is stored for information only and never used to grant income.

const Economy = preload("res://scripts/core/economy.gd")
const Balance = preload("res://scripts/core/balance.gd")
const Catalog = preload("res://scripts/core/catalog.gd")

const SAVE_PATH := "user://save.json"
## v2: DATACORE rename, R&D became a paid cycle started by the player (rnd_timer = 0 means idle).
const SAVE_VERSION := 2


static func _abs(path: String) -> String:
	return ProjectSettings.globalize_path(path)


static func has_save(path: String = SAVE_PATH) -> bool:
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")


static func save_game(state: Dictionary, path: String = SAVE_PATH) -> bool:
	var data: Dictionary = state.duplicate(true)
	data.erase("events")
	data["version"] = SAVE_VERSION
	data["saved_at"] = Time.get_unix_time_from_system()
	var text: String = JSON.stringify(data, "\t")

	var tmp_path: String = path + ".tmp"
	var f: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()

	# Keep the last good save as .bak, then move the new file into place.
	if FileAccess.file_exists(path):
		var bak_path: String = path + ".bak"
		if FileAccess.file_exists(bak_path):
			DirAccess.remove_absolute(_abs(bak_path))
		DirAccess.rename_absolute(_abs(path), _abs(bak_path))
	var err: int = DirAccess.rename_absolute(_abs(tmp_path), _abs(path))
	if err == OK:
		return true

	# Filesystem refused the rename: fall back to a direct write.
	var f2: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f2 == null:
		return false
	f2.store_string(text)
	f2.close()
	DirAccess.remove_absolute(_abs(tmp_path))
	return true


static func _load_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var json: JSON = JSON.new()
	var err: int = json.parse(f.get_as_text())
	f.close()
	if err != OK or typeof(json.data) != TYPE_DICTIONARY:
		return {}
	var raw: Dictionary = json.data
	var ver: int = int(raw.get("version", 1))
	if ver < 1 or ver > SAVE_VERSION:
		# Future (or nonsense) versions are refused rather than half-read.
		return {}
	if ver < 2:
		# v1 ran a free passive R&D timer from the first second. In v2 research must be
		# started and paid for, so an old running timer is cancelled instead of migrated.
		raw["rnd_timer"] = 0.0
	return sanitize(raw)


static func load_game(path: String = SAVE_PATH) -> Dictionary:
	var loaded: Dictionary = _load_file(path)
	if not loaded.is_empty():
		return loaded
	# Main file missing/corrupted/newer: try the backup of the previous good save.
	return _load_file(path + ".bak")


static func delete_save(path: String = SAVE_PATH) -> void:
	for p in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(_abs(p))


## JSON turns every number into a float and trusts the file too much.
## Rebuild a clean state with proper types and clamped values.
static func sanitize(raw: Dictionary) -> Dictionary:
	var diff_id: String = str(raw.get("difficulty", "normal"))
	if not Balance.DIFFICULTIES.has(diff_id):
		diff_id = "normal"
	var state: Dictionary = Economy.new_state(diff_id)
	state["cash"] = float(raw.get("cash", state["cash"]))
	if not is_finite(float(state["cash"])):
		state["cash"] = float(Economy.new_state(diff_id)["cash"])
	state["rnd_points"] = maxi(0, int(raw.get("rnd_points", 0)))
	var timer: float = float(raw.get("rnd_timer", 0.0))
	state["rnd_timer"] = clampf(timer, 0.0, Balance.RND_CYCLE) if is_finite(timer) else 0.0
	state["play_time"] = maxf(0.0, float(raw.get("play_time", 0.0)))
	state["total_earned"] = maxf(0.0, float(raw.get("total_earned", 0.0)))

	var goals: Array = []
	var raw_goals: Variant = raw.get("goals_done", [])
	if typeof(raw_goals) == TYPE_ARRAY:
		for g in raw_goals:
			goals.append(str(g))
	state["goals_done"] = goals

	var raw_centers: Variant = raw.get("centers", [])
	if typeof(raw_centers) == TYPE_ARRAY:
		for c in raw_centers:
			if typeof(c) != TYPE_DICTIONARY:
				continue
			var city_id: String = str(c.get("city", ""))
			if Catalog.city(city_id).is_empty():
				continue
			if Economy.is_occupied(state, city_id):
				continue
			var center: Dictionary = {
				"city": city_id,
				"level": clampi(int(c.get("level", 1)), 1, Catalog.MAX_LEVEL),
				"gpus": {},
				"cooling_bought": maxi(0, int(c.get("cooling_bought", 0))),
				"build_remaining": maxf(0.0, float(c.get("build_remaining", 0.0))),
				"invested": maxf(0.0, float(c.get("invested", 0.0))),
			}
			var raw_gpus: Variant = c.get("gpus", {})
			if typeof(raw_gpus) == TYPE_DICTIONARY:
				for gid in raw_gpus:
					if Catalog.GPUS.has(gid):
						var n: int = maxi(0, int(raw_gpus[gid]))
						if n > 0:
							center["gpus"][str(gid)] = n
			state["centers"].append(center)
	return state
