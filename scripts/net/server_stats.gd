class_name ServerStats
extends RefCounted

## Anonymous match statistics for the public dashboard (hopernova.space/stats.html).
## The match server calls match_started / match_finished / sample; this writes two files
## into the folder given with --stats=<dir>:
##   live.json     what is happening now, rewritten every SAMPLE_S seconds
##   history.json  one entry per UTC day, kept for HISTORY_DAYS days
## Counts only: no pilot names, no device ids, and no room codes (a code lets anyone join)
## except, in live.json, those of games their hosts opened to everyone.
## Without --stats nothing is kept or written.

const SAMPLE_S := 10.0
const HISTORY_DAYS := 400
const VERSION := 1

var _dir := ""
var _days: Dictionary = {} # "YYYY-MM-DD" -> day entry (see _day)
var _timer := 0.0
var _dirty := false


func configure(dir: String) -> void:
	_dir = dir.trim_suffix("/")
	if _dir == "":
		return
	DirAccess.make_dir_recursive_absolute(_dir)
	var path := _dir + "/history.json"
	if FileAccess.file_exists(path):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary and parsed.get("days") is Dictionary:
			_days = parsed["days"]
	else:
		_dirty = true  # an empty history at once, so the pages never fetch a missing file
	print("match statistics in %s (%d days of history)" % [_dir, _days.size()])


func enabled() -> bool:
	return _dir != ""


static func today() -> String:
	return Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_system()))


func _day(key: String) -> Dictionary:
	if not _days.has(key):
		_days[key] = {"matches": 0, "finished": 0, "people": 0, "ai": 0, "late_joins": 0, "takeovers": 0,
			"minutes": 0.0, "peak_matches": 0, "peak_people": 0,
			"goals": {"clusters": 0, "race": 0, "planets": 0}, "sizes": [0, 0, 0, 0]}
	return _days[key]


## A match began: `people` connected people, `ai` AI pilots.
func match_started(people: int, ai: int, goal: String, size_id: int) -> void:
	if not enabled():
		return
	var d := _day(today())
	d["matches"] = int(d["matches"]) + 1
	d["people"] = int(d["people"]) + people
	d["ai"] = int(d["ai"]) + ai
	var goals: Dictionary = d["goals"]
	if goals.has(goal):
		goals[goal] = int(goals[goal]) + 1
	var sizes: Array = d["sizes"]
	while sizes.size() < UniverseManager.SIZES.size():
		sizes.append(0) # days counted before MICRO had three sizes
	if size_id >= 0 and size_id < sizes.size():
		sizes[size_id] = int(sizes[size_id]) + 1
	_dirty = true


## A person joined a match already running; `took_over` when they took an AI pilot's
## place, so that seat is not counted twice (once as AI, once as a person).
func late_join(took_over: bool = false) -> void:
	if not enabled():
		return
	var d := _day(today())
	d["late_joins"] = int(d["late_joins"]) + 1
	if took_over:
		d["takeovers"] = int(d.get("takeovers", 0)) + 1
	_dirty = true


## A match ended (the clock, a win, or everyone leaving) after `played_s` seconds.
## The minutes go to the day it ends on.
func match_finished(played_s: float) -> void:
	if not enabled():
		return
	var d := _day(today())
	d["finished"] = int(d["finished"]) + 1
	d["minutes"] = snappedf(float(d["minutes"]) + maxf(0.0, played_s) / 60.0, 0.1)
	_dirty = true


## Every frame from MatchServer.tick: every SAMPLE_S seconds, record the peaks and write
## live.json (and history.json when it changed). `live` comes from MatchServer.live_stats().
func tick(delta: float, live: Callable) -> void:
	if not enabled():
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = SAMPLE_S
	var now: Dictionary = live.call()
	var d := _day(today())
	var playing: int = (now["matches"] as Array).size()
	if playing > int(d["peak_matches"]):
		d["peak_matches"] = playing
		_dirty = true
	if int(now["people_online"]) > int(d["peak_people"]):
		d["peak_people"] = int(now["people_online"])
		_dirty = true
	now["version"] = VERSION
	now["updated"] = int(Time.get_unix_time_from_system())
	now["sample_s"] = int(SAMPLE_S)
	_write("live.json", now)
	if _dirty:
		_trim()
		_write("history.json", {"version": VERSION, "updated": now["updated"], "days": _days})
		_dirty = false


func _trim() -> void:
	if _days.size() <= HISTORY_DAYS:
		return
	var keys := _days.keys()
	keys.sort()
	for i in keys.size() - HISTORY_DAYS:
		_days.erase(keys[i])


## Written to a temporary file and renamed, so the page never reads half a file.
func _write(name: String, data: Dictionary) -> void:
	var path := _dir + "/" + name
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("could not write %s (error %d)" % [tmp, FileAccess.get_open_error()])
		return
	f.store_string(JSON.stringify(data))
	f.close()
	DirAccess.rename_absolute(tmp, path)
