class_name SaveManager
extends RefCounted

const SAVE_PATH := "user://operation_warpspeed_save.cfg"

static var _loaded: bool = false
static var best_score: int = 0
static var best_clear_time: float = -1.0
static var best_accuracy: float = 0.0
static var total_clears: int = 0
static var music_volume: float = 1.0
static var sfx_volume: float = 1.0
static var pending_start_level: int = 1

static func load_data() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	var err: Error = cfg.load(SAVE_PATH)
	if err != OK:
		return
	best_score = int(cfg.get_value("records", "best_score", 0))
	best_clear_time = float(cfg.get_value("records", "best_clear_time", -1.0))
	best_accuracy = float(cfg.get_value("records", "best_accuracy", 0.0))
	total_clears = int(cfg.get_value("records", "total_clears", 0))
	music_volume = clampf(float(cfg.get_value("audio", "music_volume", 1.0)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", 1.0)), 0.0, 1.0)

static func save_data() -> void:
	_loaded = true
	var cfg := ConfigFile.new()
	cfg.set_value("records", "best_score", best_score)
	cfg.set_value("records", "best_clear_time", best_clear_time)
	cfg.set_value("records", "best_accuracy", best_accuracy)
	cfg.set_value("records", "total_clears", total_clears)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.save(SAVE_PATH)

static func record_run(score: int, accuracy_pct: float, clear_time_sec: float, victory: bool) -> Dictionary:
	load_data()
	var new_best_score: bool = false
	var new_best_time: bool = false
	if score > best_score:
		best_score = score
		new_best_score = true
	if accuracy_pct > best_accuracy:
		best_accuracy = accuracy_pct
	if victory:
		total_clears += 1
		if clear_time_sec > 0.0 and (best_clear_time < 0.0 or clear_time_sec < best_clear_time):
			best_clear_time = clear_time_sec
			new_best_time = true
	save_data()
	return {
		"new_best_score": new_best_score,
		"new_best_time": new_best_time,
		"best_score": best_score,
		"best_clear_time": best_clear_time,
	}

static func set_audio_volumes(music_vol: float, sfx_vol: float) -> void:
	load_data()
	music_volume = clampf(music_vol, 0.0, 1.0)
	sfx_volume = clampf(sfx_vol, 0.0, 1.0)
	save_data()

static func format_time(sec: float) -> String:
	if sec < 0.0:
		return "--:--"
	var total_s: int = int(floor(sec))
	var mins: int = int(total_s / 60)
	var rem_s: int = total_s % 60
	return "%02d:%02d" % [mins, rem_s]
