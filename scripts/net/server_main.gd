extends Node

## Entry point of the match server: godot --headless --path <project> res://scenes/server.tscn -- --port=8130
## Listens on 127.0.0.1 unless --bind=<address> is given. --data=<file.json> keeps the
## all-time leaderboard there (none kept without it). --stats=<dir> writes the anonymous
## counts for the public dashboard there (live.json, history.json; see ServerStats).
## --tuning=<file.json> has the changed numbers of matches (MatchTuning). With --list it only
## prints them all, and with --set=<key>=<value> (any number of times) it changes the file.

func _ready() -> void:
	var port := 8130
	var bind := "127.0.0.1"
	var test_duration := 0
	var data_path := ""
	var stats_dir := ""
	var tuning_path := ""
	var sets: Array[String] = []
	var list := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			port = int(arg.get_slice("=", 1))
		elif arg.begins_with("--bind="):
			bind = arg.get_slice("=", 1)
		elif arg.begins_with("--data="):
			data_path = arg.get_slice("=", 1)
		elif arg.begins_with("--stats="):
			stats_dir = arg.get_slice("=", 1)
		elif arg.begins_with("--tuning="):
			tuning_path = arg.get_slice("=", 1)
		elif arg.begins_with("--set="):
			sets.append(arg.trim_prefix("--set="))
		elif arg == "--list":
			list = true
		elif arg.begins_with("--test-duration="):
			test_duration = int(arg.get_slice("=", 1))
	if list or not sets.is_empty():
		_tune(tuning_path, sets, list)
		return
	var net := get_node("/root/Net")
	var err: int = net.start_server(port, bind)
	if err != OK:
		push_error("could not listen on %s:%d (error %d)" % [bind, port, err])
		get_tree().quit(1)
		return
	net.server.duration_override = test_duration
	net.server.load_board(data_path)
	net.server.tuning_path = tuning_path
	net.server.tuning() # says in the log what it is, and what is wrong with it
	net.server.stats.configure(stats_dir)
	print("Hopernova match server on %s:%d" % [bind, port])


func _tune(path: String, sets: Array[String], list: bool) -> void:
	var wrong := "" if path != "" else "say which file: --tuning=<file.json>"
	if wrong == "" and not sets.is_empty():
		wrong = MatchTuning.change_file(path, sets)
	var values: Variant = MatchTuning.parse(MatchTuning.read_text(path))
	if wrong == "" and values == null:
		wrong = "%s cannot be read: a comma, quote or bracket is wrong" % path
	if wrong != "":
		print("NOT CHANGED  " + wrong)
		get_tree().quit(1)
		return
	var tuning := MatchTuning.from_values(MatchTuning.with_machine(values, MatchTuning.machine_opens_all()))
	for line in tuning.problems:
		print("LEFT OUT  " + line)
	if list:
		print(tuning.listing())
	else:
		print("Changed from the usual: %s\nNew matches have it; matches in play keep theirs." % (str(tuning.changed()) if not tuning.changed().is_empty() else "nothing"))
	get_tree().quit()
