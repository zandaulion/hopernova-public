extends "res://tests/test_case.gd"

# Ship & colour test: every catalogue ship loads as its Meshy model (not the fallback),
# faces +X with its nozzle at the tail, tints, swaps in place; Factions maps colours; the
# server hands out, refuses and bumps colours by the rules.

class FakeNet extends Node:
	var sent: Array = []
	@warning_ignore("native_method_override")
	func rpc_id(peer: int, method: StringName, ...args: Array) -> Error:
		while args.size() < 3:
			args.append(null)
		sent.append([peer, str(method), args])
		return OK
	func last(peer: int, method: String) -> Array:
		for i in range(sent.size() - 1, -1, -1):
			if int(sent[i][0]) == peer and sent[i][1] == method:
				return sent[i][2]
		return []


func _row(list: Array, slot: int) -> Dictionary:
	for p in list:
		if int(p["slot"]) == slot:
			return p
	return {}

func _initialize() -> void:
	# --- Models ----------------------------------------------------------------------
	var bad := []
	for i in ShipCatalog.count():
		var id := ShipCatalog.id_at(i)
		var built := ModelLibrary.create_ship_visual(id)
		var mroot: Node3D = built["root"]
		var box := Transform3D(mroot.basis, Vector3.ZERO) * ModelLibrary._compute_combined_aabb(mroot)
		var longest := maxf(box.size.x, maxf(box.size.y, box.size.z))
		var nz: Vector3 = built["nozzle"]
		var ok: bool = built["is_meshy"] and absf(longest - 1.6) < 0.05 and nz.x < -0.2 and box.size.y < 1.25
		if not ok:
			bad.append("%s meshy=%s longest=%.2f nozzle=%s size=%s" % [id, built["is_meshy"], longest, nz, box.size])
		mroot.free()
	check(bad.is_empty(), "all %d ships load as models, 1.6 m long, nozzle at the tail %s" % [ShipCatalog.count(), bad])
	var fb := ModelLibrary.create_ship_visual("no-such-ship")
	check(fb["is_meshy"] and (fb["root"] as Node3D).name == "MeshyModel_ship_shuttle", "an unknown ship id flies the shuttle")
	(fb["root"] as Node3D).free()
	check(ShipCatalog.index_of(ShipCatalog.id_at(-1)) == ShipCatalog.count() - 1, "◀ from the first ship wraps to the last")

	# Tint: hull albedo multiplied toward the colour, the shared material left alone.
	var t := ModelLibrary.create_ship_visual("dart")
	var troot: Node3D = t["root"]
	ModelLibrary.tint_model(troot, Factions.COLORS[1])
	var mi: MeshInstance3D = troot.find_children("*", "MeshInstance3D", true, false)[0]
	var over := mi.get_surface_override_material(0) as StandardMaterial3D
	var base := mi.mesh.surface_get_material(0) as StandardMaterial3D
	check(over != null and over != base and over.albedo_color.g < base.albedo_color.g * 0.8 and over.albedo_color.r > base.albedo_color.r * 0.95,
		"tinting red makes a red-leaning copy of the hull material (%s from %s), shared one untouched" % [over.albedo_color if over else null, base.albedo_color])
	troot.free()

	# ShipVisual: set before ready, then swap.
	var sv3 := ShipVisual.new()
	sv3.ship_id = "whale"
	sv3.color_index = 3
	root.add_child(sv3)
	await process_frame
	check(sv3._model.name == "MeshyModel_ship_whale", "a ShipVisual builds the ship it was given")
	sv3.set_look("crab", 4)
	await process_frame
	var models := sv3._roll.find_children("MeshyModel_*", "", false, false)
	check(models.size() == 1 and models[0].name == "MeshyModel_ship_crab", "set_look swaps the model, leaving one (%s)" % [models])
	check(sv3._flame_root.position.x < -0.2,
		"the flame moved to the new tail (x=%.2f)" % sv3._flame_root.position.x)
	sv3.queue_free()

	# --- Planets: grey until owned ----------------------------------------------------
	var pl := Planetoid.new()
	pl.setup(2.8, 4.0, ModelLibrary.PlanetTheme.CERULEAN_ICE)
	root.add_child(pl)
	pl.set_owner_color(Factions.NONE)
	check(pl._surface_mat != null and is_equal_approx(float(pl._surface_mat.get_shader_parameter("saturation")), Planetoid.GREY_SATURATION),
		"an unowned planet is grey")
	pl.set_owner_color(0, true)
	await create_timer(1.2).timeout
	check(is_equal_approx(float(pl._surface_mat.get_shader_parameter("saturation")), 1.0), "a claimed planet fills with colour")
	var crystal := Planetoid.new()
	crystal.setup(2.8, 4.0, ModelLibrary.PlanetTheme.AMETHYST_CRYSTAL)
	crystal.set_owner_color(Factions.NONE)
	var ac: StandardMaterial3D = crystal._accents[0][0] if not crystal._accents.is_empty() else null
	check(ac != null and absf(ac.albedo_color.r - ac.albedo_color.b) < 0.15, "its crystals go grey too (%s)" % [ac.albedo_color if ac else null])
	pl.queue_free()
	crystal.free()

	# --- Factions --------------------------------------------------------------------
	Factions.use_solo_color(6)
	check(Factions.color_of(Factions.PLAYER) == Factions.COLORS[6] and Factions.name_of(0) == "PINK", "solo: slot 0 wears the chosen colour")
	check(Factions.color_of(3) == Factions.COLORS[3], "other slots keep their own")
	Factions.use_player_colors([{"slot": 0, "color": 2}, {"slot": 1, "color": 0}, {"slot": 2}])
	check(Factions.color_of(0) == Factions.COLORS[2] and Factions.color_of(1) == Factions.COLORS[0] and Factions.color_of(2) == Factions.COLORS[2],
		"match: colours from the player list; no colour → the slot's")
	check(Factions.color_of(Factions.NONE) == Factions.UNCLAIMED_COLOR, "nobody stays grey")

	# --- Server ----------------------------------------------------------------------
	var net := FakeNet.new()
	root.add_child(net)
	var sv := MatchServer.new(net)
	sv.on_hello(1001, "host", "HOST PILOT", "dev-a", "")
	var room: MatchServer.Room = sv._rooms.values()[0]
	sv.on_hello(1002, "join", "FRIEND", "dev-b", room.code)
	var lob: Array = net.last(1002, "_cl_lobby")[0]
	check(int(_row(lob, 0)["color"]) == 0 and int(_row(lob, 1)["color"]) == 1 and str(_row(lob, 1)["ship"]) == "shuttle",
		"a phone that says nothing gets its slot's colour and the shuttle")
	sv.on_wear(1001, "manta", 7)
	lob = net.last(1002, "_cl_lobby")[0]
	check(int(_row(lob, 0)["color"]) == 7 and str(_row(lob, 0)["ship"]) == "manta", "the host picks MANTA in blue; everyone sees it")
	sv.on_wear(1002, "racer", 7)
	lob = net.last(1002, "_cl_lobby")[0]
	check(int(_row(lob, 1)["color"]) == 1 and str(_row(lob, 1)["ship"]) == "racer", "blue is taken: the friend keeps red but gets the racer")
	sv.on_wear(1002, "evil-ship", 99)
	check(str(room.players[1]["ship"]) == "racer" and int(room.players[1]["color"]) == 1, "nonsense is ignored")
	sv.on_wear(1001, "manta", 0)
	sv.on_wear(1002, "racer", 7)
	check(int(room.players[1]["color"]) == 7, "once the host leaves blue, the friend can have it")

	sv.on_start(1001, 600, 4, 1)
	var cols := {}
	var ships_ok := true
	for s in room.players.keys():
		cols[int(room.players[s]["color"])] = true
		ships_ok = ships_ok and ShipCatalog.is_known(str(room.players[s]["ship"]))
	check(cols.size() == room.players.size() and room.players.size() == 6, "6 pilots, 6 different colours (%s)" % [cols.keys()])
	check(ships_ok, "AI pilots fly catalogue ships")
	var info: Dictionary = net.last(1002, "_cl_start")[0]
	check((info["players"] as Array).all(func(p): return p.has("color") and p.has("ship")), "the start info carries every look")

	# Mid-match: a look change from a phone already in is ignored...
	sv.on_wear(1001, "crab", 5)
	check(str(room.players[0]["ship"]) == "manta", "in a match the look is fixed")
	# ...but a phone that just arrived gets one, and its colour must be free.
	sv.on_hello(1003, "join", "LATE", "dev-c", room.code)
	var late := sv._slot_of(room, 1003)
	var bot_col := int(room.players[sv._ai_slots(room)[0]]["color"])
	sv.on_wear(1003, "gull", bot_col)
	check(str(room.players[late]["ship"]) == "gull", "a late arrival's ship counts")
	check(int(room.players[late]["color"]) != bot_col, "but an AI pilot's colour is not taken mid-match (its planets wear it)")

	# Lobby after a match: an AI colour is handed over and the pilot gets another.
	room.state = "lobby"
	var ai_slot: int = sv._ai_slots(room)[0]
	var want := int(room.players[ai_slot]["color"])
	sv.on_wear(1002, "racer", want)
	check(int(room.players[1]["color"]) == want and int(room.players[ai_slot]["color"]) != want, "in the lobby, a person takes an AI pilot's colour")
	cols = {}
	for s in room.players.keys():
		cols[int(room.players[s]["color"])] = true
	check(cols.size() == room.players.size(), "still no two pilots share a colour")
	var rk: Array = sv._ranking(room)
	check(rk.all(func(r): return r.has("color")), "the results carry colours")

	done()
