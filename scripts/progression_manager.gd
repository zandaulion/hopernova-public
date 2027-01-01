class_name ProgressionManager
extends Node

## Manages persistent Closed-Universe save state, Star Relics, and 4 Suit Upgrades:
## - fuel_tank:       Max Jet Fuel (100 -> 300)
## - jet_thruster:    Lower fuel burn + faster/longer inter-cluster Hyper-Coast
## - starlight_brush: Longer-lasting Gold Ramps & larger Blue Singularity Wells
## - aegis_hull:      +15 max hull per level and a recharging shield that absorbs a hit

signal progression_changed
signal relics_banked(count: int)
signal upgrade_bought(key: String, level: int)

const SAVE_PATH := "user://hopernova_universe.json"
const SAVE_TMP_PATH := "user://hopernova_universe.json.tmp"
## Bump SAVE_VERSION when the save layout changes.
const SAVE_VERSION := 3 # 2: hull, carried relics, safe cluster; 3: planet owners
## Bump GENERATOR_VERSION whenever UniverseManager.generate_universe() changes what a seed
## produces: saved planet/orb/relic ids would then point at different things, so the
## exploration state is dropped (relics & upgrades are kept) and a fresh universe is rolled.
const GENERATOR_VERSION := 4
const BASE_HULL := 100.0
const HULL_PER_AEGIS_LEVEL := 15.0
const MAX_LEVEL := 5

const UPGRADE_INFO := {
	"fuel_tank": {
		"title": "FUEL TANK",  # i18n
		"desc": "Expand Jet Fuel capacity to cross wider frontier voids",  # i18n
	},
	"jet_thruster": {
		"title": "JET THRUSTER",  # i18n
		"desc": "Lower fuel burn & faster inter-cluster Hyper-Coast",  # i18n
	},
	"starlight_brush": {
		"title": "STARLIGHT BRUSH",  # i18n
		"desc": "Longer-lasting gold paths & stronger Blue Singularity pull",  # i18n
	},
	"aegis_hull": {
		"title": "AEGIS SHIELD",  # i18n
		"desc": "Tougher hull (+15 per level) & a shield that absorbs hits",  # i18n
	},
}

var universe_seed: int = 0
var relics: int = 0
var total_relics_found: int = 0
var upgrades: Dictionary = {
	"fuel_tank": 0,
	"jet_thruster": 0,
	"starlight_brush": 0,
	"aegis_hull": 0,
}

# Persistent exploration state snapshots (synced with UniverseManager)
var saved_player_pos: Vector3 = Vector3.ZERO
var has_saved_player_pos: bool = false
var saved_fuel: float = 70.0
var saved_discovered_clusters: Array[int] = []
var saved_awakened_clusters: Array[int] = []
var saved_constellation_links: Array = [] # Array of [from_cid, to_cid]
var saved_visited_planets: Array[int] = []
var camera_zoom: float = 0.0 # the player's chosen camera height; 0 = default. Kept across new universes.
var saved_planet_owners: Array = [] # Array of [planet_id, owner]; only owned planets
var saved_collected_orbs: Array[int] = []
## Seconds between the save and now (a save from before 1.0.10 has no time: long ago).
var saved_away_s: float = 0.0
var saved_collected_relics: Array[int] = []

## Suit integrity. Reaching 0 is a suit breach: respawn at the safe cluster's beacon and
## lose every carried (unbanked) relic.
var hull: float = BASE_HULL
## Relics picked up but not yet banked at an awakened beacon (relic ids).
var carried_relics: Array[int] = []
## The awakened cluster whose beacon the player last touched; breaches respawn there.
var safe_cluster_id: int = 0

## Set by load_from_disk() when the save came from an older universe generator.
var universe_regenerated: bool = false


func has_save_file() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func reset_new_universe() -> void:
	universe_seed = randi()
	relics = 0
	total_relics_found = 0
	upgrades = {
		"fuel_tank": 0,
		"jet_thruster": 0,
		"starlight_brush": 0,
		"aegis_hull": 0,
	}
	has_saved_player_pos = false
	hull = BASE_HULL
	carried_relics.clear()
	safe_cluster_id = 0
	saved_fuel = 0.0
	saved_discovered_clusters.clear()
	saved_awakened_clusters.clear()
	saved_constellation_links.clear()
	saved_visited_planets.clear()
	saved_planet_owners.clear()
	saved_collected_orbs.clear()
	saved_collected_relics.clear()
	progression_changed.emit()


func get_upgrade_level(key: String) -> int:
	return int(upgrades.get(key, 0))


func get_upgrade_cost(key: String) -> int:
	var lvl := get_upgrade_level(key)
	if lvl >= MAX_LEVEL:
		return -1
	return lvl + 1 # Costs 1, 2, 3, 4, 5 Star Relics


func can_afford_any_upgrade() -> bool:
	for k in UPGRADE_INFO.keys():
		var c := get_upgrade_cost(str(k))
		if c > 0 and relics >= c:
			return true
	return false


func try_buy_upgrade(key: String) -> bool:
	var cost := get_upgrade_cost(key)
	if cost <= 0 or relics < cost:
		return false
	relics -= cost
	upgrades[key] = get_upgrade_level(key) + 1
	progression_changed.emit()
	upgrade_bought.emit(key, get_upgrade_level(key))
	return true


func add_relic(amount: int = 1) -> void:
	relics += amount
	total_relics_found += amount
	progression_changed.emit()


func carry_relic(relic_id: int) -> void:
	if not carried_relics.has(relic_id):
		carried_relics.append(relic_id)
	progression_changed.emit()


func bank_carried_relics() -> int:
	var n := carried_relics.size()
	if n > 0:
		relics += n
		total_relics_found += n
		carried_relics.clear()
		progression_changed.emit()
		relics_banked.emit(n)
	return n


func drop_carried_relics() -> Array[int]:
	var lost := carried_relics.duplicate()
	carried_relics.clear()
	progression_changed.emit()
	return lost


# --- Computed Gameplay Multipliers ---

func get_max_hull() -> float:
	return BASE_HULL + HULL_PER_AEGIS_LEVEL * float(get_upgrade_level("aegis_hull"))


func get_max_fuel() -> float:
	var lvl := get_upgrade_level("fuel_tank")
	var table: Array[float] = [100.0, 130.0, 165.0, 205.0, 250.0, 300.0]
	return table[clampi(lvl, 0, MAX_LEVEL)]


func get_jet_cost() -> float:
	var lvl := get_upgrade_level("jet_thruster")
	var table: Array[float] = [50.0, 43.0, 37.0, 31.0, 26.0, 22.0]
	return table[clampi(lvl, 0, MAX_LEVEL)]


func get_jet_speed() -> float:
	var lvl := get_upgrade_level("jet_thruster")
	return 25.5 + float(lvl) * 1.4


func get_jet_warp_duration() -> float:
	var lvl := get_upgrade_level("jet_thruster")
	return 3.8 + float(lvl) * 0.42


func get_ramp_lifetime() -> float:
	var lvl := get_upgrade_level("starlight_brush")
	return 3.0 + float(lvl) * 0.55


func get_singularity_lifetime() -> float:
	var lvl := get_upgrade_level("starlight_brush")
	return 3.4 + float(lvl) * 0.55


func get_singularity_radius_mult() -> float:
	var lvl := get_upgrade_level("starlight_brush")
	return 1.0 + float(lvl) * 0.08


func has_aegis_shield() -> bool:
	return get_upgrade_level("aegis_hull") > 0


func get_aegis_recharge_time() -> float:
	var lvl := get_upgrade_level("aegis_hull")
	var table: Array[float] = [999.0, 16.0, 12.0, 8.5, 5.5, 3.2]
	return table[clampi(lvl, 0, MAX_LEVEL)]


# --- Save & Load ---

func load_from_disk() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return false
	var text := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return false
	var d := parsed as Dictionary
	var save_version := int(d.get("save_version", 0)) # 0 = saves written before versioning
	if save_version > SAVE_VERSION:
		push_warning("Save file is from a newer version (%d > %d); reading what we can." % [save_version, SAVE_VERSION])
	universe_seed = int(d.get("universe_seed", randi()))
	relics = int(d.get("relics", 0))
	total_relics_found = int(d.get("total_relics_found", 0))
	saved_fuel = float(d.get("saved_fuel", 70.0))
	camera_zoom = float(d.get("camera_zoom", 0.0))

	var u_dict: Variant = d.get("upgrades", {})
	if u_dict is Dictionary:
		for k in upgrades.keys():
			upgrades[k] = int((u_dict as Dictionary).get(k, 0))

	var p_arr: Variant = d.get("player_pos", [])
	if p_arr is Array and (p_arr as Array).size() >= 2:
		saved_player_pos = Vector3(float((p_arr as Array)[0]), float((p_arr as Array)[1]), 0.0)
		has_saved_player_pos = true
	else:
		has_saved_player_pos = false

	saved_discovered_clusters = _to_int_array(d.get("discovered_clusters", []))
	saved_awakened_clusters = _to_int_array(d.get("awakened_clusters", []))
	saved_visited_planets = _to_int_array(d.get("visited_planets", []))
	saved_collected_orbs = _to_int_array(d.get("collected_orbs", []))
	saved_away_s = maxf(0.0, Time.get_unix_time_from_system() - float(d.get("saved_at", 0.0)))
	saved_collected_relics = _to_int_array(d.get("collected_relics", []))
	carried_relics = _to_int_array(d.get("carried_relics", []))
	safe_cluster_id = int(d.get("safe_cluster", 0))
	hull = clampf(float(d.get("hull", get_max_hull())), 1.0, get_max_hull())

	saved_planet_owners.clear()
	var owners_raw: Variant = d.get("planet_owners", []) # absent before save version 3
	if owners_raw is Array:
		for pair in (owners_raw as Array):
			if pair is Array and (pair as Array).size() == 2:
				saved_planet_owners.append([int((pair as Array)[0]), int((pair as Array)[1])])

	saved_constellation_links.clear()
	var links_raw: Variant = d.get("constellation_links", [])
	if links_raw is Array:
		for pair in (links_raw as Array):
			if pair is Array and (pair as Array).size() == 2:
				saved_constellation_links.append([int((pair as Array)[0]), int((pair as Array)[1])])

	# Saves from before versioning were written by generator version 1.
	var gen_version := int(d.get("generator_version", 1))
	universe_regenerated = gen_version != GENERATOR_VERSION
	if universe_regenerated:
		_drop_exploration_state()

	progression_changed.emit()
	return true


func _drop_exploration_state() -> void:
	universe_seed = randi()
	has_saved_player_pos = false
	saved_discovered_clusters.clear()
	saved_awakened_clusters.clear()
	saved_constellation_links.clear()
	saved_visited_planets.clear()
	saved_planet_owners.clear()
	saved_collected_orbs.clear()
	saved_collected_relics.clear()
	carried_relics.clear()
	safe_cluster_id = 0
	hull = get_max_hull()


func save_to_disk(universe: UniverseManager, player_pos: Vector3, fuel: float) -> void:
	if universe == null:
		return
	var disc_c: Array[int] = []
	var awak_c: Array[int] = []
	for c in universe.clusters:
		if bool(c["discovered"]):
			disc_c.append(int(c["id"]))
		if bool(c["awakened"]):
			awak_c.append(int(c["id"]))

	var vis_p: Array[int] = []
	for p in universe.planets:
		if bool(p["visited"]):
			vis_p.append(int(p["id"]))

	var owners: Array = []
	for p in universe.planets:
		if int(p["owner"]) != Factions.NONE:
			owners.append([int(p["id"]), int(p["owner"])])

	var col_o: Array[int] = []
	for o in universe.orbs:
		if universe.is_orb_gone(int(o["id"])):
			col_o.append(int(o["id"]))

	var col_r: Array[int] = []
	for r in universe.relics:
		if bool(r["collected"]):
			col_r.append(int(r["id"]))

	var wp := UniverseManager.wrap_pos(player_pos)
	var payload := {
		"save_version": SAVE_VERSION,
		"generator_version": GENERATOR_VERSION,
		"universe_seed": universe_seed,
		"relics": relics,
		"total_relics_found": total_relics_found,
		"upgrades": upgrades,
		"player_pos": [wp.x, wp.y],
		"saved_fuel": fuel,
		"discovered_clusters": disc_c,
		"awakened_clusters": awak_c,
		"constellation_links": universe.constellation_links,
		"visited_planets": vis_p,
		"planet_owners": owners,
		"camera_zoom": camera_zoom,
		"collected_orbs": col_o,
		"saved_at": Time.get_unix_time_from_system(),
		"collected_relics": col_r,
		"carried_relics": carried_relics,
		"safe_cluster": safe_cluster_id,
		"hull": hull,
	}

	# Write to a temp file, then swap it in, so a kill mid-write cannot corrupt the save.
	var f := FileAccess.open(SAVE_TMP_PATH, FileAccess.WRITE)
	if f == null:
		push_warning("Could not write save: %s" % error_string(FileAccess.get_open_error()))
		return
	f.store_string(JSON.stringify(payload))
	f.close()
	var dir := DirAccess.open("user://")
	if dir == null or dir.rename(SAVE_TMP_PATH.get_file(), SAVE_PATH.get_file()) != OK:
		push_warning("Could not replace save file")
	universe_regenerated = false


func _to_int_array(raw: Variant) -> Array[int]:
	var out: Array[int] = []
	if raw is Array:
		for item in (raw as Array):
			out.append(int(item))
	return out
