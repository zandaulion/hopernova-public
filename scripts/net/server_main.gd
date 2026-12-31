extends Node

## Entry point of the match server: godot --headless --path <project> res://scenes/server.tscn -- --port=8130
## Listens on 127.0.0.1 unless --bind=<address> is given. --data=<file.json> keeps the
## all-time leaderboard there (none kept without it). --stats=<dir> writes the anonymous
## counts for the public dashboard there (live.json, history.json; see ServerStats).

func _ready() -> void:
	var port := 8130
	var bind := "127.0.0.1"
	var test_duration := 0
	var data_path := ""
	var stats_dir := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			port = int(arg.get_slice("=", 1))
		elif arg.begins_with("--bind="):
			bind = arg.get_slice("=", 1)
		elif arg.begins_with("--data="):
			data_path = arg.get_slice("=", 1)
		elif arg.begins_with("--stats="):
			stats_dir = arg.get_slice("=", 1)
		elif arg.begins_with("--test-duration="):
			test_duration = int(arg.get_slice("=", 1))
	var net := get_node("/root/Net")
	var err: int = net.start_server(port, bind)
	if err != OK:
		push_error("could not listen on %s:%d (error %d)" % [bind, port, err])
		get_tree().quit(1)
		return
	net.server.duration_override = test_duration
	net.server.load_board(data_path)
	net.server.stats.configure(stats_dir)
	print("Hopernova match server on %s:%d" % [bind, port])
