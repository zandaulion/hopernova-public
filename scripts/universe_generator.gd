class_name UniverseGenerator
extends RefCounted

## Builds the data for one universe from a seed: clusters, planets, orbs, relics, slingshot
## rings, hazards and the sky palette. Pure data, no nodes: UniverseManager streams it.
## The same seed always produces the same universe. Bump ProgressionManager.GENERATOR_VERSION
## whenever this file changes what a seed produces.

enum Layout {
	BLOOM,       # organic branching growth from a core planet
	RING,        # concentric rings around a core, some with a missing arc
	SPIRAL,      # 2-3 spiral arms winding out from a core
	CHAIN,       # a meandering archipelago path with short spurs
	ARCHIPELAGO, # separate clumps of moons, bridged with ink across wider gaps
}

const LAYOUT_SUFFIXES := {
	Layout.BLOOM: ["Bloom", "Hollow", "Sanctum", "Atoll"],
	Layout.RING: ["Halo", "Crown", "Rings", "Coronet"],
	Layout.SPIRAL: ["Spiral", "Whorl", "Gyre", "Vortex"],
	Layout.CHAIN: ["Chain", "Strand", "Reach", "Drift"],
	Layout.ARCHIPELAGO: ["Shoals", "Isles", "Scatter", "Archipelago"],
}

## Rare cluster traits. At most one per cluster; the starting cluster never has one.
const TRAITS := {
	"relic_hoard": {"label": "Relic Hoard", "chance": 0.08},  # i18n
	"rich_veins": {"label": "Rich Veins", "chance": 0.10},  # i18n
	"dead_calm": {"label": "Dead Calm", "chance": 0.08},  # i18n
	"storm_cell": {"label": "Storm Cell", "chance": 0.07},  # i18n
	"giant_heart": {"label": "Giant's Heart", "chance": 0.07},  # i18n
}

const NAME_START: Array[String] = [
	"Ae", "Ca", "Ve", "So", "Ny", "Ly", "Cy", "Dra", "O", "Ze", "He", "Ta", "Se",
	"Ka", "Mi", "Pri", "E", "Po", "Va", "Ri", "Tha", "Qui", "Ix", "Be", "Mo", "Sy",
]
const NAME_MID: Array[String] = ["ra", "li", "ne", "ri", "sa", "lo", "ta", "ve", "ni", "ru", "the", "ca", "dor", "ma"]
const NAME_END: Array[String] = ["a", "is", "on", "ar", "ia", "us", "ex", "en", "or", "ys", "um", "eth", "ae", "ix"]

const PLANET_R_MIN := 1.75
const PLANET_R_MAX := 2.85
const CORE_RADIUS := 3.1
const GIANT_RADIUS := 5.6
const MIN_GAP := 3.1      # minimum surface-to-surface gap between planets
const HOP_GAP_MIN := 3.9  # typical hop between neighbours
const HOP_GAP_MAX := 6.4
const REACH_GAP := 10.0   # widest ordinary gap between neighbours (rings and hazards sit in these)
# Rifts: a band cleared through a cluster so the far side is too far to hop (hop reach is
# 7.5 m, crystal flings 13 m) but close enough to bridge with a drawn ramp.
const RIFT_MIN := 10.0     # every gap across a rift is at least this
const RIFT_MAX := 14.0     # and the narrowest crossing is at most this
const RIFT_EDGE_GAP := 16.0 # planets this close across a rift are kept plain (no bouncer, no bob)
const RIFT_MIN_PLANETS := 20
const POCKET_MIN := 6.0    # open-space orb ribbons sit this far from every surface...
const POCKET_MAX := 9.5    # ...and no further, so they stay inside the ramp zone

var clusters: Array[Dictionary] = []
var planets: Array[Dictionary] = []
var orbs: Array[Dictionary] = []
var relics: Array[Dictionary] = []
var rings: Array[Dictionary] = []
var hazards: Array[Dictionary] = []
var sky: Dictionary = {}

var _rng := RandomNumberGenerator.new()
var _w: float = 980.0
var _h: float = 980.0
var _clusters_min: int = 20
var _clusters_max: int = 28
var _used_names: Dictionary = {}


## A universe of one of UniverseManager.SIZES (generate() also puts the torus at its size).
func generate_sized(seed_val: int, size_id: int) -> void:
	var s: Dictionary = UniverseManager.SIZES[clampi(size_id, 0, UniverseManager.SIZES.size() - 1)]
	var n: Vector2i = s["clusters"]
	generate(seed_val, float(s["side"]), float(s["side"]), n.x, n.y)


func generate(seed_val: int, width: float, height: float, clusters_min: int = 20, clusters_max: int = 28) -> void:
	_rng.seed = seed_val
	_w = width
	_h = height
	# Everything placed below wraps on the torus, so it must be this one.
	UniverseManager.UNIVERSE_W = width
	UniverseManager.UNIVERSE_H = height
	_clusters_min = clusters_min
	_clusters_max = clusters_max
	clusters.clear()
	planets.clear()
	orbs.clear()
	relics.clear()
	rings.clear()
	hazards.clear()
	_used_names.clear()

	sky = _roll_sky()
	var sites := _place_cluster_sites()
	var biomes := _assign_biomes(sites)
	for cid in range(sites.size()):
		_build_cluster(cid, sites[cid], biomes[cid])
	_assign_planet_effects(seed_val)
	_assign_trap_planets(seed_val)


## Planet effects come from their own random stream, after everything else, so they never
## change where anything is in a universe made before effects existed.
func _assign_planet_effects(seed_val: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_val, "planet_effects"])
	var twin_index := 0
	for c in clusters:
		var ids: Array = c["planet_ids"]
		var free: Array[int] = []
		for k in ids.size():
			var p: Dictionary = planets[int(ids[k])]
			var t := int(p["type"])
			if t == Planetoid.PlanetType.CRYSTAL_BOUNCER:
				p["effect"] = PlanetEffects.Effect.BOUNCE
				continue
			if t == Planetoid.PlanetType.HEAVY_CRIMSON:
				p["effect"] = PlanetEffects.Effect.HEAVY
				continue
			var roll := rng.randf()
			var which := PlanetEffects.pick(rng.randf())
			if k == 0:
				continue # each cluster's first planet (a start planet) stays plain
			if roll < PlanetEffects.ROLL_CHANCE:
				# By a rift, nothing that could carry you or a relic across it without ink.
				if bool(p["rift_edge"]) and (which == PlanetEffects.Effect.MAGNET or which == PlanetEffects.Effect.REPEL):
					continue
				p["effect"] = which
			else:
				free.append(int(ids[k]))
		# A teleport pair: two plain planets on the same side of any rift, not too close.
		if ids.size() >= 8 and rng.randf() < PlanetEffects.TWIN_CHANCE and free.size() >= 2:
			var a := free[rng.randi_range(0, free.size() - 1)]
			var best := -1
			var best_score := INF
			var want := rng.randf_range(PlanetEffects.TWIN_MIN_DIST + 6.0, PlanetEffects.TWIN_MAX_DIST - 6.0)
			for b in free:
				if b == a or int(planets[b]["rift_side"]) != int(planets[a]["rift_side"]) or bool(planets[b]["rift_edge"]):
					continue
				var d := UniverseManager.wrapped_dist(planets[a]["pos"] as Vector3, planets[b]["pos"] as Vector3)
				if d < PlanetEffects.TWIN_MIN_DIST or d > PlanetEffects.TWIN_MAX_DIST:
					continue
				if absf(d - want) < best_score:
					best_score = absf(d - want)
					best = b
			if best >= 0 and not bool(planets[a]["rift_edge"]):
				for pair in [[a, best], [best, a]]:
					var pd: Dictionary = planets[int(pair[0])]
					pd["effect"] = PlanetEffects.Effect.TELEPORT
					pd["twin"] = int(pair[1])
					pd["twin_index"] = twin_index
				twin_index += 1


## One trap planet per cluster (PlanetEffects.Effect.TRAP), from a stream of its own like the
## effects, so it moves nothing else. Never the first planet (a start planet), never one with
## an effect already, never a moving one; one of the bigger planets, so a lap round it takes
## a moment and the warnings have time to be seen.
func _assign_trap_planets(seed_val: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_val, "trap_planets"])
	for c in clusters:
		var ids: Array = c["planet_ids"]
		var cands: Array[int] = []
		for k in range(1, ids.size()):
			var p: Dictionary = planets[int(ids[k])]
			if int(p["effect"]) != PlanetEffects.Effect.NONE or int(p["type"]) == Planetoid.PlanetType.MOVING_ORBITAL:
				continue
			cands.append(int(ids[k]))
		if cands.is_empty():
			# Every planet has an effect already: the biggest one that is not a teleport
			# twin (those come in pairs) becomes the trap instead.
			for k in range(1, ids.size()):
				var p: Dictionary = planets[int(ids[k])]
				if int(p["effect"]) != PlanetEffects.Effect.TELEPORT and int(p["type"]) != Planetoid.PlanetType.MOVING_ORBITAL:
					cands.append(int(ids[k]))
			if cands.is_empty():
				continue
			cands.sort_custom(func(a: int, b: int) -> bool: return float(planets[a]["radius"]) > float(planets[b]["radius"]))
			cands.resize(1)
		cands.sort_custom(func(a: int, b: int) -> bool: return float(planets[a]["radius"]) > float(planets[b]["radius"]))
		var top := maxi(1, ceili(cands.size() * 0.5))
		var pid := cands[rng.randi_range(0, top - 1)]
		planets[pid]["effect"] = PlanetEffects.Effect.TRAP
		c["trap"] = pid


# --- Universe level -------------------------------------------------------------

func _roll_sky() -> Dictionary:
	var h := _rng.randf()
	var h2 := fposmod(h + _rng.randf_range(0.3, 0.55), 1.0)
	return {
		"zenith_color": Color.from_hsv(h, 0.75, 0.06),
		"horizon_color": Color.from_hsv(fposmod(h + 0.05, 1.0), 0.7, 0.11),
		"nebula_primary": Color.from_hsv(h, _rng.randf_range(0.55, 0.8), _rng.randf_range(0.28, 0.4)),
		"nebula_secondary": Color.from_hsv(h2, _rng.randf_range(0.6, 0.85), _rng.randf_range(0.26, 0.36)),
		"star_density": _rng.randf_range(110.0, 165.0),
	}


func _place_cluster_sites() -> Array[Dictionary]:
	## Poisson-style placement on the torus. Each site has a bound radius; the void between
	## neighbouring bounds starts wide and narrows as placement gets harder.
	var sites: Array[Dictionary] = []
	var start := Vector3(_w * 0.5, _h * 0.5, 0.0)
	sites.append({"center": start, "bound": 50.0, "difficulty": 0.0})
	var target := _rng.randi_range(_clusters_min, _clusters_max)
	var max_dist := 0.5 * sqrt(_w * _w + _h * _h)
	var attempts := 0
	const MAX_ATTEMPTS := 4000
	while sites.size() < target and attempts < MAX_ATTEMPTS:
		attempts += 1
		var bound := _rng.randf_range(36.0, 72.0)
		var void_gap := lerpf(48.0, 24.0, float(attempts) / float(MAX_ATTEMPTS))
		var cand := Vector3(_rng.randf_range(0.0, _w), _rng.randf_range(0.0, _h), 0.0)
		var ok := true
		for s in sites:
			if UniverseManager.wrapped_dist(cand, s["center"] as Vector3) < bound + float(s["bound"]) + void_gap:
				ok = false
				break
		if ok:
			var d := clampf(UniverseManager.wrapped_dist(cand, start) / max_dist, 0.0, 1.0)
			sites.append({"center": cand, "bound": bound, "difficulty": d})
	return sites


func _assign_biomes(sites: Array[Dictionary]) -> Array[int]:
	## Gentle biomes near the start, harsh ones far out. Every biome appears at least once.
	var out: Array[int] = []
	for i in range(sites.size()):
		if i == 0:
			out.append(UniverseManager.ClusterBiome.SANCTUARY_NEBULA)
			continue
		var d := float(sites[i]["difficulty"])
		var weights: Array[float]
		# order: SANCTUARY, AMETHYST, CRIMSON, TEMPEST, CLOCKWORK
		if d < 0.33:
			weights = [3.0, 3.0, 0.3, 0.5, 2.0]
		elif d < 0.66:
			weights = [1.0, 2.0, 1.5, 2.0, 2.0]
		else:
			weights = [0.5, 1.0, 3.0, 3.0, 1.5]
		out.append(_weighted_pick(weights))

	for biome in range(5):
		if out.has(biome) or out.size() < 6:
			continue
		# Convert a cluster of the most common biome (never the start) to the missing one.
		var counts := [0, 0, 0, 0, 0]
		for b in out:
			counts[b] += 1
		var common := counts.find(counts.max())
		var candidates: Array[int] = []
		for i in range(1, out.size()):
			if out[i] == common:
				candidates.append(i)
		out[candidates[_rng.randi_range(0, candidates.size() - 1)]] = biome
	return out


func _weighted_pick(weights: Array[float]) -> int:
	var total := 0.0
	for w in weights:
		total += w
	var r := _rng.randf() * total
	for i in range(weights.size()):
		r -= weights[i]
		if r <= 0.0:
			return i
	return weights.size() - 1


func _make_name(layout: Layout) -> String:
	for _try in range(40):
		var n: String = NAME_START[_rng.randi_range(0, NAME_START.size() - 1)]
		if _rng.randf() < 0.55:
			n += NAME_MID[_rng.randi_range(0, NAME_MID.size() - 1)]
		n += NAME_END[_rng.randi_range(0, NAME_END.size() - 1)]
		if not _used_names.has(n):
			_used_names[n] = true
			var suffixes: Array = LAYOUT_SUFFIXES[layout]
			return "%s %s" % [n, suffixes[_rng.randi_range(0, suffixes.size() - 1)]]
	return "Cluster %d" % clusters.size()


# --- Cluster level ----------------------------------------------------------------

func _pick_layout(cid: int, biome: int) -> Layout:
	if cid == 0:
		return Layout.BLOOM
	# order: BLOOM, RING, SPIRAL, CHAIN, ARCHIPELAGO
	var w: Array[float] = [3.0, 2.0, 2.0, 2.0, 2.0]
	match biome:
		UniverseManager.ClusterBiome.CLOCKWORK_ORBIT:
			w[Layout.RING] += 2.0
			w[Layout.SPIRAL] += 2.0
		UniverseManager.ClusterBiome.TEMPEST_BELT:
			w[Layout.CHAIN] += 2.5
		UniverseManager.ClusterBiome.AMETHYST_PINBALL:
			w[Layout.ARCHIPELAGO] += 2.0
		UniverseManager.ClusterBiome.CRIMSON_FORGE:
			w[Layout.SPIRAL] += 1.5
	return _weighted_pick(w) as Layout


func _pick_trait(cid: int, layout: Layout) -> String:
	if cid == 0:
		return ""
	for key in TRAITS.keys():
		if key == "giant_heart" and not (layout in [Layout.BLOOM, Layout.RING, Layout.SPIRAL]):
			continue
		if _rng.randf() < float(TRAITS[key]["chance"]):
			return str(key)
	return ""


func _build_cluster(cid: int, site: Dictionary, biome: int) -> void:
	var center := site["center"] as Vector3
	var bound := float(site["bound"])
	var difficulty := float(site["difficulty"])
	var layout := _pick_layout(cid, biome)
	var trait_key := _pick_trait(cid, layout)
	var cname := _make_name(layout)

	var area := PI * bound * bound
	var target := clampi(int(roundf(area * _rng.randf_range(0.0040, 0.0060))), 18, 80)

	# 1. Planet positions (local 2D offsets from the cluster centre) and radii.
	var offs: Array[Vector2] = [Vector2.ZERO]
	var rads: Array[float] = [GIANT_RADIUS if trait_key == "giant_heart" else CORE_RADIUS]
	match layout:
		Layout.RING:
			_layout_ring(offs, rads, bound, target)
		Layout.SPIRAL:
			_layout_spiral(offs, rads, bound, target)
		Layout.CHAIN:
			_layout_chain(offs, rads, bound, target)
		Layout.ARCHIPELAGO:
			_layout_archipelago(offs, rads, bound, target)
		_:
			_grow_bloom(offs, rads, bound, target - 1, 0, Vector2.ZERO, INF)
	# Shapes that ran out of room (small archipelagos, tight rings) are topped up so every
	# cluster has enough to explore.
	var floor_count := int(float(target) * 0.75)
	if offs.size() < floor_count:
		_grow_bloom(offs, rads, bound, floor_count - offs.size(), 0, Vector2.ZERO, INF)
	var rift := {}
	if offs.size() >= RIFT_MIN_PLANETS:
		rift = _carve_rift(offs, rads, cid == 0)
	_prune_unreachable(offs, rads)
	var nbr := _nearest_gaps(offs, rads)
	# Which side of the rift each planet is on, how close it is to the other side, and the
	# narrowest crossing (where the rift relic and orbs hang).
	var side: Array[int] = []
	var cross_gap: Array[float] = []
	var crossing := {}
	if not rift.is_empty():
		crossing = _rift_sides(offs, rads, rift, side, cross_gap)
		if crossing.is_empty():
			rift = {}
	if rift.is_empty():
		side.resize(offs.size())
		side.fill(0)
		cross_gap.resize(offs.size())
		cross_gap.fill(INF)

	# 2. Planet archetypes.
	var types: Array[int] = []
	var themes: Array[int] = []
	var amps: Array[float] = []
	for i in range(offs.size()):
		var info := _pick_biome_planet(biome, i)
		if cross_gap[i] <= RIFT_EDGE_GAP and (int(info["type"]) == Planetoid.PlanetType.CRYSTAL_BOUNCER or int(info["type"]) == Planetoid.PlanetType.MOVING_ORBITAL):
			# A crystal fling or a bobbing planet could carry you across the rift without ink.
			info = {"type": Planetoid.PlanetType.NORMAL, "theme": ModelLibrary.PlanetTheme.CERULEAN_ICE}
		var p_type := int(info["type"])
		var amp := 0.0
		if p_type == Planetoid.PlanetType.MOVING_ORBITAL:
			# Moving planets bob vertically; keep the bob inside the room their neighbours leave.
			amp = minf(_rng.randf_range(1.5, 2.5), (float(nbr[i]["gap"]) - 1.0) * 0.5)
			if amp < 0.8:
				p_type = Planetoid.PlanetType.NORMAL
				info["theme"] = ModelLibrary.PlanetTheme.CERULEAN_ICE
				amp = 0.0
		types.append(p_type)
		themes.append(int(info["theme"]))
		amps.append(amp)

	# 3. Global planet records & orbs.
	var planet_ids: Array[int] = []
	var orb_ids: Array[int] = []
	# Fuel orbs thin out with distance from the start: far clusters must be swept carefully.
	# Many orbs hang in open space instead (ribbons, below), where only a drawn ramp reaches.
	var orbs_per := 1
	if biome == UniverseManager.ClusterBiome.SANCTUARY_NEBULA:
		orbs_per += 1
	if trait_key == "rich_veins":
		orbs_per = 3
	for i in range(offs.size()):
		var pid := planets.size()
		var p_pos := UniverseManager.wrap_pos(center + Vector3(offs[i].x, offs[i].y, 0.0))
		var g_range := _rng.randf_range(4.2, 5.4)
		planets.append({
			"id": pid,
			"cluster_id": cid,
			"pos": p_pos,
			"radius": rads[i],
			"gravity_range": g_range,
			"gravity_radius": rads[i] + g_range + (1.4 if types[i] == Planetoid.PlanetType.HEAVY_CRIMSON else 0.0),
			"theme": themes[i],
			"type": types[i],
			"visited": false,
			"escaped_bonus": false,
			"move_amp": amps[i],
			"move_speed": _rng.randf_range(1.0, 1.4),
			"move_phase": _rng.randf_range(0.0, TAU),
			"rift_edge": cross_gap[i] <= RIFT_EDGE_GAP,
			"rift_side": side[i],
			"effect": PlanetEffects.Effect.NONE,
			"twin": -1,
			"twin_index": 0,
		})
		planet_ids.append(pid)
		var count := orbs_per + (1 if (i % 3 == 0 and orbs_per < 4 and difficulty < 0.35) else 0)
		var base_a := _rng.randf_range(0.0, TAU)
		for oi in range(count):
			var oa := base_a + float(oi) * (TAU / float(count))
			orb_ids.append(orbs.size())
			orbs.append({
				"id": orbs.size(),
				"cluster_id": cid,
				"pos": UniverseManager.wrap_pos(p_pos + Vector3(cos(oa), sin(oa), 0.0) * (rads[i] + 1.25)),
				"collected": false,
			})

	# 4. Landmarks: beacon, relics, slingshot rings, hazards. Spots are kept apart.
	var taken: Array[Vector2] = []
	var by_dist := _indices_by_distance(offs)

	var beacon_i: int
	if not rift.is_empty():
		# The beacon waits across the rift. In the starting cluster it is the far-side planet
		# nearest the start, so the first bridge is short and comes early.
		var far_sorted: Array[int] = []
		for i in by_dist:
			if side[i] == 1:
				far_sorted.append(i)
		if cid == 0:
			beacon_i = far_sorted[0]
		else:
			beacon_i = far_sorted[_rng.randi_range(far_sorted.size() / 2, far_sorted.size() - 1)]
	elif cid == 0:
		beacon_i = by_dist[mini(2, by_dist.size() - 1)]
	else:
		var outer_from := by_dist.size() / 2
		beacon_i = by_dist[_rng.randi_range(outer_from, by_dist.size() - 1)]
	var beacon_off := _free_spot_near(beacon_i, offs, rads, 2.3, true)
	taken.append(beacon_off)

	var relic_ids: Array[int] = []
	var relic_count := 2
	if biome == UniverseManager.ClusterBiome.CRIMSON_FORGE:
		relic_count = 3
	if trait_key == "relic_hoard":
		relic_count = 5
	var relic_spots: Array[Vector2] = []
	if not rift.is_empty():
		# One relic hangs over the middle of the narrowest crossing: bridge the rift to take it.
		relic_spots.append(crossing["mid"] as Vector2)
		taken.append(crossing["mid"] as Vector2)
	var relic_planets := _pick_relic_planets(offs, by_dist, beacon_i, relic_count - relic_spots.size(), cid == 0)
	if not rift.is_empty() and not relic_planets.is_empty():
		var has_far := false
		for ri in relic_planets:
			has_far = has_far or side[ri] == 1
		if not has_far:
			# At least one planet relic is across the rift too.
			var far_opts: Array[int] = []
			for i in range(offs.size()):
				if side[i] == 1 and i != beacon_i:
					far_opts.append(i)
			if not far_opts.is_empty():
				relic_planets[relic_planets.size() - 1] = far_opts[_rng.randi_range(0, far_opts.size() - 1)]
	for ri in relic_planets:
		var spot := _free_spot_near(ri, offs, rads, 2.5, false)
		taken.append(spot)
		relic_spots.append(spot)
	for spot in relic_spots:
		relic_ids.append(relics.size())
		relics.append({
			"id": relics.size(),
			"cluster_id": cid,
			"pos": UniverseManager.wrap_pos(center + Vector3(spot.x, spot.y, 0.0)),
			"collected": false,
		})

	# Open-space orb ribbons: out of hop reach, collected by riding a ramp through them.
	var ribbon_pts: Array[Vector2] = []
	if not rift.is_empty():
		var a := crossing["a"] as Vector2
		var b := crossing["b"] as Vector2
		for t in [0.35, 0.65]:
			ribbon_pts.append(a.lerp(b, t))
	ribbon_pts.append_array(_pocket_ribbons(offs, rads, taken, maxi(2, offs.size() / 10)))
	for rp in ribbon_pts:
		orb_ids.append(orbs.size())
		orbs.append({
			"id": orbs.size(),
			"cluster_id": cid,
			"pos": UniverseManager.wrap_pos(center + Vector3(rp.x, rp.y, 0.0)),
			"collected": false,
			"open_space": true,
		})

	var gaps := _gap_spots(offs, rads, nbr)
	var ring_ids: Array[int] = []
	for g in _take_gap_spots(gaps, 3, taken, 3.0, Vector2.INF, 0.0):
		var d2 := g["dir"] as Vector2
		ring_ids.append(rings.size())
		rings.append({
			"id": rings.size(),
			"cluster_id": cid,
			"pos": UniverseManager.wrap_pos(center + Vector3((g["pos"] as Vector2).x, (g["pos"] as Vector2).y, 0.0)),
			"dir": Vector3(d2.x, d2.y, 0.0),
		})

	var hazard_ids: Array[int] = []
	var is_tempest := biome == UniverseManager.ClusterBiome.TEMPEST_BELT
	var h_count := int(roundf(float(offs.size()) / (6.0 if is_tempest else 9.0) * (0.6 + 0.8 * difficulty)))
	var wind_chance := 1.0 if is_tempest else 0.15
	if trait_key == "dead_calm":
		h_count = 0
	elif trait_key == "storm_cell":
		h_count = int(roundf(float(offs.size()) / 5.0))
		wind_chance = 1.0
	# Keep the first steps of the starting cluster hazard-free.
	var safe_c := Vector2.ZERO if cid == 0 else Vector2.INF
	for g in _take_gap_spots(gaps, h_count, taken, 3.5, safe_c, 16.0):
		hazard_ids.append(hazards.size())
		hazards.append({
			"id": hazards.size(),
			"cluster_id": cid,
			"pos": UniverseManager.wrap_pos(center + Vector3((g["pos"] as Vector2).x, (g["pos"] as Vector2).y, 0.0)),
			"kind": "wind" if _rng.randf() < wind_chance else "mine",
			"updraft": _rng.randf() < 0.5,
		})

	var extent := 0.0
	for i in range(offs.size()):
		extent = maxf(extent, offs[i].length() + rads[i])

	clusters.append({
		"id": cid,
		"name": cname,
		"biome": biome,
		"layout": layout,
		"trait": trait_key,
		"difficulty": difficulty,
		"center": center,
		"radius": extent + 2.0,
		"planet_ids": planet_ids,
		"orb_ids": orb_ids,
		"relic_ids": relic_ids,
		"ring_ids": ring_ids,
		"hazard_ids": hazard_ids,
		"beacon_pos": UniverseManager.wrap_pos(center + Vector3(beacon_off.x, beacon_off.y, 0.0)),
		"comet_angle": _rng.randf_range(0.0, TAU),
		"comet_cw": _rng.randf() < 0.5,
		"discovered": false,
		"awakened": false,
		"visited_count": 0,
		"has_rift": not rift.is_empty(),
		"trap": -1,
	})


func _pick_biome_planet(biome: int, pi: int) -> Dictionary:
	if pi == 0:
		return {"type": Planetoid.PlanetType.NORMAL, "theme": ModelLibrary.PlanetTheme.GILDED_RINGED}
	var r := _rng.randf()
	match biome:
		UniverseManager.ClusterBiome.AMETHYST_PINBALL:
			if r < 0.65:
				return {"type": Planetoid.PlanetType.CRYSTAL_BOUNCER, "theme": ModelLibrary.PlanetTheme.AMETHYST_CRYSTAL}
			elif r < 0.8:
				return {"type": Planetoid.PlanetType.MOVING_ORBITAL, "theme": ModelLibrary.PlanetTheme.SOLAR_AMBER}
			return {"type": Planetoid.PlanetType.NORMAL, "theme": ModelLibrary.PlanetTheme.CERULEAN_ICE}
		UniverseManager.ClusterBiome.CRIMSON_FORGE:
			if r < 0.55:
				return {"type": Planetoid.PlanetType.HEAVY_CRIMSON, "theme": ModelLibrary.PlanetTheme.CRIMSON_DWARF}
			elif r < 0.75:
				return {"type": Planetoid.PlanetType.CRYSTAL_BOUNCER, "theme": ModelLibrary.PlanetTheme.AMETHYST_CRYSTAL}
			return {"type": Planetoid.PlanetType.NORMAL, "theme": ModelLibrary.PlanetTheme.GILDED_RINGED}
		UniverseManager.ClusterBiome.CLOCKWORK_ORBIT:
			if r < 0.6:
				return {"type": Planetoid.PlanetType.MOVING_ORBITAL, "theme": ModelLibrary.PlanetTheme.SOLAR_AMBER}
			elif r < 0.78:
				return {"type": Planetoid.PlanetType.CRYSTAL_BOUNCER, "theme": ModelLibrary.PlanetTheme.AMETHYST_CRYSTAL}
			return {"type": Planetoid.PlanetType.NORMAL, "theme": ModelLibrary.PlanetTheme.CERULEAN_ICE}
		UniverseManager.ClusterBiome.TEMPEST_BELT:
			if r < 0.25:
				return {"type": Planetoid.PlanetType.HEAVY_CRIMSON, "theme": ModelLibrary.PlanetTheme.CRIMSON_DWARF}
			elif r < 0.48:
				return {"type": Planetoid.PlanetType.MOVING_ORBITAL, "theme": ModelLibrary.PlanetTheme.SOLAR_AMBER}
			return {"type": Planetoid.PlanetType.NORMAL, "theme": ModelLibrary.PlanetTheme.CERULEAN_ICE}
		_:
			if r < 0.12:
				return {"type": Planetoid.PlanetType.CRYSTAL_BOUNCER, "theme": ModelLibrary.PlanetTheme.AMETHYST_CRYSTAL}
			elif r < 0.22:
				return {"type": Planetoid.PlanetType.MOVING_ORBITAL, "theme": ModelLibrary.PlanetTheme.SOLAR_AMBER}
			return {"type": Planetoid.PlanetType.NORMAL, "theme": ModelLibrary.PlanetTheme.CERULEAN_ICE if (pi % 2 == 0) else ModelLibrary.PlanetTheme.GILDED_RINGED}


# --- Layouts (local 2D; index 0 is always the core at the centre) -------------------------

func _rand_r() -> float:
	return _rng.randf_range(PLANET_R_MIN, PLANET_R_MAX)


func _fits(p: Vector2, r: float, offs: Array[Vector2], rads: Array[float], bound: float) -> bool:
	if p.length() + r > bound:
		return false
	for k in range(offs.size()):
		var sep := r + rads[k] + MIN_GAP
		if p.distance_squared_to(offs[k]) < sep * sep:
			return false
	return true


func _grow_bloom(offs: Array[Vector2], rads: Array[float], bound: float, add_count: int, from_idx: int, around: Vector2, local_bound: float) -> void:
	## Adds planets by hopping off random existing planets with index >= from_idx,
	## staying within local_bound of `around`.
	var added := 0
	var fails := 0
	while added < add_count and fails < maxi(add_count, 4) * 40:
		var parent := _rng.randi_range(from_idx, offs.size() - 1)
		var r := _rand_r()
		var cand := offs[parent] + Vector2.from_angle(_rng.randf_range(0.0, TAU)) * (rads[parent] + r + _rng.randf_range(HOP_GAP_MIN, HOP_GAP_MAX))
		if cand.distance_to(around) + r > local_bound or not _fits(cand, r, offs, rads, bound):
			fails += 1
			continue
		offs.append(cand)
		rads.append(r)
		added += 1


func _layout_ring(offs: Array[Vector2], rads: Array[float], bound: float, target: int) -> void:
	var ring_r := rads[0] + 2.3 + _rng.randf_range(4.4, 5.6)
	while ring_r + 3.0 < bound and offs.size() < target:
		var slot := 2.0 * 2.3 + _rng.randf_range(4.2, 5.6)
		var count := maxi(3, int(TAU * ring_r / slot))
		var phase := _rng.randf() * TAU
		var hole := _rng.randf() * TAU if _rng.randf() < 0.5 else -1.0
		for i in range(count):
			var a := phase + TAU * float(i) / float(count)
			if hole >= 0.0 and absf(wrapf(a - hole, -PI, PI)) < 0.5:
				continue
			var r := _rand_r()
			var cand := Vector2.from_angle(a) * (ring_r + _rng.randf_range(-0.7, 0.7))
			if _fits(cand, r, offs, rads, bound):
				offs.append(cand)
				rads.append(r)
		ring_r += _rng.randf_range(9.2, 10.4)


func _layout_spiral(offs: Array[Vector2], rads: Array[float], bound: float, target: int) -> void:
	var arms := _rng.randi_range(2, 3)
	# Radial distance between neighbouring arm passes. Wide enough that the arms read as a
	# spiral; each arm is connected along its length and to the core, so the open space
	# between arms is a choice (follow the arm, or bridge across with ink), never a dead end.
	var pitch := _rng.randf_range(15.0, 19.0)
	var b := pitch * float(arms) / TAU
	var start_r := rads[0] + 2.3 + _rng.randf_range(4.2, 5.2)
	var phase0 := _rng.randf() * TAU
	var per_arm := maxi(4, (target - 1) / arms)
	for arm in range(arms):
		var theta := start_r / b
		var last := Vector2.INF
		var last_r := 0.0
		var placed := 0
		var want_gap := _rng.randf_range(HOP_GAP_MIN, 5.6)
		while placed < per_arm:
			var rr := b * theta
			if rr + 3.0 > bound:
				break
			var p := Vector2.from_angle(theta + phase0 + TAU * float(arm) / float(arms)) * rr
			var r := _rand_r()
			if last == Vector2.INF or p.distance_to(last) >= last_r + r + want_gap:
				if _fits(p, r, offs, rads, bound):
					offs.append(p)
					rads.append(r)
					last = p
					last_r = r
					placed += 1
					want_gap = _rng.randf_range(HOP_GAP_MIN, 5.6)
			theta += 0.6 / maxf(rr, 1.0)


func _layout_chain(offs: Array[Vector2], rads: Array[float], bound: float, target: int) -> void:
	var heading := _rng.randf() * TAU
	var tip := 0
	var stuck := 0
	var tries := 0
	while offs.size() < target and tries < target * 40:
		tries += 1
		if stuck > 25:
			# Dead end: branch off from somewhere else on the chain.
			tip = _rng.randi_range(0, offs.size() - 1)
			heading = _rng.randf() * TAU
			stuck = 0
		var r := _rand_r()
		var h := heading + _rng.randf_range(-0.55, 0.55)
		var cand := offs[tip] + Vector2.from_angle(h) * (rads[tip] + r + _rng.randf_range(HOP_GAP_MIN, HOP_GAP_MAX))
		if cand.length() + r > bound * 0.92:
			heading = lerp_angle(heading, (-offs[tip]).angle(), 0.6)
			stuck += 1
			continue
		if not _fits(cand, r, offs, rads, bound):
			heading += _rng.randf_range(-1.2, 1.2)
			stuck += 1
			continue
		offs.append(cand)
		rads.append(r)
		tip = offs.size() - 1
		heading = h
		stuck = 0
		if _rng.randf() < 0.12:
			_grow_bloom(offs, rads, bound, _rng.randi_range(2, 4), tip, offs[tip], 12.0)


func _layout_archipelago(offs: Array[Vector2], rads: Array[float], bound: float, target: int) -> void:
	var clumps := _rng.randi_range(3, 5)
	var per_clump := maxi(4, target / (clumps + 1))
	_grow_bloom(offs, rads, bound, per_clump - 1, 0, Vector2.ZERO, 11.0)
	for _c in range(clumps):
		for _attempt in range(60):
			var from := _rng.randi_range(0, offs.size() - 1)
			var r := _rng.randf_range(2.6, 3.2)
			var hub := offs[from] + Vector2.from_angle(_rng.randf() * TAU) * (rads[from] + r + _rng.randf_range(7.0, 9.5))
			if hub.length() + r + 6.0 > bound:
				continue
			# The hub must keep its distance from every existing planet, so the gap it
			# crosses is a real ink bridge, not a hop.
			var clear := true
			for k in range(offs.size()):
				if hub.distance_to(offs[k]) - rads[k] - r < 7.0:
					clear = false
					break
			if not clear:
				continue
			offs.append(hub)
			rads.append(r)
			_grow_bloom(offs, rads, bound, per_clump - 1, offs.size() - 1, hub, 10.0)
			break


func _prune_unreachable(offs: Array[Vector2], rads: Array[float]) -> void:
	## Drops planets that cannot be reached from the core by hops or ink bridges (RIFT_MAX).
	var n := offs.size()
	var seen: Array[bool] = []
	seen.resize(n)
	seen.fill(false)
	seen[0] = true
	var queue: Array[int] = [0]
	while not queue.is_empty():
		var i: int = queue.pop_back()
		for j in range(n):
			if not seen[j] and offs[i].distance_to(offs[j]) - rads[i] - rads[j] <= RIFT_MAX:
				seen[j] = true
				queue.append(j)
	for i in range(n - 1, 0, -1):
		if not seen[i]:
			offs.remove_at(i)
			rads.remove_at(i)


func _carve_rift(offs: Array[Vector2], rads: Array[float], is_start: bool) -> Dictionary:
	## Clears a straight band through the cluster. Every planet keeps RIFT_MIN / 2 between its
	## surface and the band's centre line, so every gap across is at least RIFT_MIN. Tries a few
	## lines and keeps the first whose narrowest crossing is bridgeable and whose sides both
	## have room to explore. Returns {"n", "c"} for the line p.dot(n) = c, or {} for no rift.
	var extent := 0.0
	for i in range(offs.size()):
		extent = maxf(extent, offs[i].length() + rads[i])
	var half := RIFT_MIN * 0.5
	for attempt in range(16):
		var n := Vector2.from_angle(_rng.randf_range(0.0, TAU))
		var c := _rng.randf_range(13.0, 16.0) if is_start else _rng.randf_range(maxf(13.0, extent * 0.3), maxf(14.0, extent * 0.62))
		var near_n := 0
		var far_n := 0
		var keep: Array[bool] = []
		for i in range(offs.size()):
			var d := offs[i].dot(n) - c
			var k := absf(d) - rads[i] >= half
			if i == 0 and not k:
				break
			keep.append(k)
			if k:
				if d < 0.0:
					near_n += 1
				else:
					far_n += 1
		if keep.size() < offs.size() or near_n < 8 or far_n < 6:
			continue
		var best := INF
		for i in range(offs.size()):
			if not keep[i] or offs[i].dot(n) > c:
				continue
			for j in range(offs.size()):
				if keep[j] and offs[j].dot(n) > c:
					best = minf(best, offs[i].distance_to(offs[j]) - rads[i] - rads[j])
		if best > RIFT_MAX:
			continue
		# The cut must not strand planets: at least 85% of what is left stays bridgeable from
		# the core, with room to explore on both sides.
		var seen: Array[bool] = []
		seen.resize(offs.size())
		seen.fill(false)
		seen[0] = true
		var queue: Array[int] = [0]
		while not queue.is_empty():
			var a: int = queue.pop_back()
			for b in range(offs.size()):
				if keep[b] and not seen[b] and offs[a].distance_to(offs[b]) - rads[a] - rads[b] <= RIFT_MAX:
					seen[b] = true
					queue.append(b)
		var r_near := 0
		var r_far := 0
		for i in range(offs.size()):
			if seen[i]:
				if offs[i].dot(n) > c:
					r_far += 1
				else:
					r_near += 1
		if r_near < 8 or r_far < 6 or float(r_near + r_far) < 0.85 * float(near_n + far_n):
			continue
		for i in range(offs.size() - 1, 0, -1):
			if not keep[i]:
				offs.remove_at(i)
				rads.remove_at(i)
		return {"n": n, "c": c}
	return {}


func _rift_sides(offs: Array[Vector2], rads: Array[float], rift: Dictionary, side: Array[int], cross_gap: Array[float]) -> Dictionary:
	## Fills side (0 near the core, 1 across) and each planet's nearest gap across the rift.
	## Returns the narrowest crossing {"a", "b", "mid"} (points on the two surfaces), or {} if
	## pruning left too little on the far side.
	var n := rift["n"] as Vector2
	var c := float(rift["c"])
	side.clear()
	cross_gap.clear()
	var far_n := 0
	for i in range(offs.size()):
		side.append(1 if offs[i].dot(n) > c else 0)
		far_n += side[i]
		cross_gap.append(INF)
	if far_n < 5:
		return {}
	var best := INF
	var bi := -1
	var bj := -1
	for i in range(offs.size()):
		for j in range(offs.size()):
			if side[i] == 0 and side[j] == 1:
				var g := offs[i].distance_to(offs[j]) - rads[i] - rads[j]
				cross_gap[i] = minf(cross_gap[i], g)
				cross_gap[j] = minf(cross_gap[j], g)
				if g < best:
					best = g
					bi = i
					bj = j
	if bi < 0 or best > RIFT_MAX:
		return {}
	var dir := (offs[bj] - offs[bi]).normalized()
	var a := offs[bi] + dir * rads[bi]
	var b := offs[bj] - dir * rads[bj]
	return {"a": a, "b": b, "mid": a.lerp(b, 0.5)}


func _pocket_ribbons(offs: Array[Vector2], rads: Array[float], taken: Array[Vector2], count: int) -> Array[Vector2]:
	## Short arcs of 4 orbs in open space between POCKET_MIN and POCKET_MAX from every surface.
	var out: Array[Vector2] = []
	var extent := 0.0
	for i in range(offs.size()):
		extent = maxf(extent, offs[i].length() + rads[i])
	var made := 0
	var centres: Array[Vector2] = []
	for attempt in range(400):
		if made >= count:
			break
		var p := Vector2.from_angle(_rng.randf_range(0.0, TAU)) * sqrt(_rng.randf()) * extent
		var dir := Vector2.from_angle(_rng.randf_range(0.0, TAU))
		var bend := _rng.randf_range(-0.25, 0.25)
		var pts: Array[Vector2] = []
		var ok := true
		for k in range(4):
			var t := float(k) - 1.5
			var q := p + dir.rotated(bend * t) * (t * 1.35)
			var d := INF
			for i in range(offs.size()):
				d = minf(d, q.distance_to(offs[i]) - rads[i])
			if d < POCKET_MIN - 0.8 or d > POCKET_MAX + 0.8:
				ok = false
				break
			pts.append(q)
		if not ok:
			continue
		var dc := INF
		for i in range(offs.size()):
			dc = minf(dc, p.distance_to(offs[i]) - rads[i])
		if dc < POCKET_MIN or dc > POCKET_MAX:
			continue
		for t in taken:
			if p.distance_to(t) < 5.0:
				ok = false
				break
		for cc in centres:
			if p.distance_to(cc) < 9.0:
				ok = false
				break
		if not ok:
			continue
		centres.append(p)
		taken.append(p)
		out.append_array(pts)
		made += 1
	return out


func _nearest_gaps(offs: Array[Vector2], rads: Array[float]) -> Array[Dictionary]:
	## For each planet: its nearest neighbour and the surface gap to it.
	var out: Array[Dictionary] = []
	for i in range(offs.size()):
		var best := -1
		var best_gap := INF
		for j in range(offs.size()):
			if i == j:
				continue
			var g := offs[i].distance_to(offs[j]) - rads[i] - rads[j]
			if g < best_gap:
				best_gap = g
				best = j
		out.append({"other": best, "gap": best_gap if best >= 0 else 99.0})
	return out


# --- Landmark placement ------------------------------------------------------------

func _indices_by_distance(offs: Array[Vector2]) -> Array[int]:
	var idx: Array[int] = []
	for i in range(offs.size()):
		idx.append(i)
	idx.sort_custom(func(a: int, b: int) -> bool: return offs[a].length_squared() < offs[b].length_squared())
	return idx


func _free_spot_near(i: int, offs: Array[Vector2], rads: Array[float], clearance: float, prefer_up: bool) -> Vector2:
	## A point `clearance` above planet i's surface that does not sit inside a neighbour.
	for k in range(16):
		var a := PI * 0.5 if (prefer_up and k == 0) else _rng.randf_range(0.0, TAU)
		var p := offs[i] + Vector2.from_angle(a) * (rads[i] + clearance)
		var ok := true
		for j in range(offs.size()):
			if j != i and p.distance_to(offs[j]) < rads[j] + 1.6:
				ok = false
				break
		if ok:
			return p
	return offs[i] + Vector2.UP * (rads[i] + clearance)


func _pick_relic_planets(offs: Array[Vector2], by_dist: Array[int], beacon_i: int, count: int, is_start: bool) -> Array[int]:
	## Relics favour remote planets. In the starting cluster the first one sits close by.
	var out: Array[int] = []
	if is_start:
		var near := by_dist[mini(4, by_dist.size() - 1)]
		if near != beacon_i:
			out.append(near)
	var max_len := 1.0
	for o in offs:
		max_len = maxf(max_len, o.length())
	var weights: Array[float] = []
	for i in range(offs.size()):
		var w := pow(offs[i].length() / max_len, 2.0) + 0.05
		if i == 0 or i == beacon_i or out.has(i):
			w = 0.0
		weights.append(w)
	while out.size() < count:
		var total := 0.0
		for w in weights:
			total += w
		if total <= 0.0:
			break
		var pick := _weighted_pick(weights)
		out.append(pick)
		weights[pick] = 0.0
	return out


func _gap_spots(offs: Array[Vector2], rads: Array[float], nbr: Array[Dictionary]) -> Array[Dictionary]:
	## Midpoints of open gaps between each planet and its nearest neighbour, shuffled.
	var spots: Array[Dictionary] = []
	var seen_pairs: Dictionary = {}
	for i in range(offs.size()):
		var j := int(nbr[i]["other"])
		var g := float(nbr[i]["gap"])
		if j < 0 or g < 3.0 or g > REACH_GAP:
			continue
		var key := Vector2i(mini(i, j), maxi(i, j))
		if seen_pairs.has(key):
			continue
		seen_pairs[key] = true
		var dir := (offs[j] - offs[i]).normalized()
		spots.append({"pos": offs[i] + dir * (rads[i] + g * 0.5), "dir": dir})
	# Fisher-Yates with our own RNG keeps the shuffle deterministic.
	for k in range(spots.size() - 1, 0, -1):
		var m := _rng.randi_range(0, k)
		var tmp := spots[k]
		spots[k] = spots[m]
		spots[m] = tmp
	return spots


func _take_gap_spots(spots: Array[Dictionary], count: int, taken: Array[Vector2], min_sep: float, avoid_c: Vector2, avoid_r: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var i := 0
	while out.size() < count and i < spots.size():
		var s := spots[i]
		i += 1
		var p := s["pos"] as Vector2
		if avoid_c != Vector2.INF and p.distance_to(avoid_c) < avoid_r:
			continue
		var ok := true
		for t in taken:
			if p.distance_to(t) < min_sep:
				ok = false
				break
		if not ok:
			continue
		taken.append(p)
		out.append(s)
	# Used spots are removed so later calls do not reuse them.
	for s in out:
		spots.erase(s)
	return out
