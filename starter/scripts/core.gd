extends RefCounted
## STARTER BUILD (order 14981) - DELIBERATELY INCOMPLETE.
## The header comment below describes the finished rules; this file is the task skeleton.
## See starter/README.md for the list of planted defects and TODOs.
## GILLWARDEN - Lanterns of the Hollow Vein (order 14981)
## Pure, deterministic tower-defence rules core. No nodes, no rendering, no input.
##
## All content (map, towers, enemies, waves, economy, links, skills) is loaded from
## res://data/content.json.  The public API is documented in PROBLEM.md section 4.
## Time is advanced only through advance(dt); the UI never mutates simulation state.

const CONTENT_PATH := "res://data/content.json"
const TARGET_MODES: Array = ["first", "last", "strong", "nearest"]
const TARGET_LABELS := {"first": "FIRST", "last": "LAST", "strong": "STRONG", "nearest": "NEAREST"}
const MAX_STEP := 1.0 / 60.0

# ---------------------------------------------------------------- content tables
var content: Dictionary = {}
var cols: int = 20
var rows: int = 15
var cell: float = 48.0
var tower_order: Array = []
var enemy_order: Array = []
var tower_defs: Dictionary = {}
var enemy_defs: Dictionary = {}
var waves: Array = []
var economy_cfg: Dictionary = {}
var link_cfg: Dictionary = {}
var balance_cfg: Dictionary = {}
var skills_cfg: Dictionary = {}

# ---------------------------------------------------------------- run state (public)
var state: String = "title"          # title | playing | victory | defeat
var phase: String = "idle"           # idle | prep | combat | ended
var paused: bool = false
var gold: int = 0
var integrity: int = 0
var max_integrity: int = 0
var wave_index: int = 0               # cleared waves (0-based next wave while playing)
var prep_remaining: float = 0.0
var wave_time: float = 0.0
var elapsed: float = 0.0
var burst_cd: float = 0.0
var mend_cd: float = 0.0
var towers: Array = []
var enemies: Array = []
var links: Array = []                 # Array of [id_a, id_b]
var events: Array = []
var wave_queue: Array = []
var stats: Dictionary = {}
var last_error: String = ""

# ---------------------------------------------------------------- private state
var _path_cells: Dictionary = {}
var _blocked_cells: Dictionary = {}
var _route_data: Array = []
var _next_tower_id: int = 1
var _next_enemy_id: int = 1

func _init() -> void:
	_load_content()
	_build_map()
	_reset_to_title()


# ================================================================= CONTENT / MAP
func _load_content() -> void:
	var text: String = FileAccess.get_file_as_string(CONTENT_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("GILLWARDEN core: cannot parse " + CONTENT_PATH)
		return
	content = parsed as Dictionary
	tower_order = content.get("tower_order", [])
	enemy_order = content.get("enemy_order", [])
	tower_defs = content.get("towers", {})
	enemy_defs = content.get("enemies", {})
	waves = content.get("waves", [])
	economy_cfg = content.get("economy", {})
	link_cfg = content.get("links", {})
	balance_cfg = content.get("balance", {})
	skills_cfg = content.get("skills", {})


func _build_map() -> void:
	var mapd: Dictionary = content.get("map", {})
	cols = int(mapd.get("cols", 20))
	rows = int(mapd.get("rows", 15))
	cell = float(mapd.get("cell", 48.0))
	_path_cells.clear()
	_blocked_cells.clear()
	_route_data.clear()
	for entry in mapd.get("blocked", []):
		_blocked_cells[Vector2i(int(entry[0]), int(entry[1]))] = true
	var routes: Dictionary = mapd.get("routes", {})
	for route_key in ["a", "b"]:
		var wps: Array = routes.get(route_key, [])
		var wp_cells: Array = []
		for p in wps:
			wp_cells.append(Vector2i(int(p[0]), int(p[1])))
		var pts: PackedVector2Array = PackedVector2Array()
		for wc in wp_cells:
			pts.append(_cell_center(wc))
		var prefix: PackedFloat32Array = PackedFloat32Array()
		prefix.append(0.0)
		var total: float = 0.0
		for i in range(pts.size() - 1):
			total += pts[i].distance_to(pts[i + 1])
			prefix.append(total)
		_route_data.append({"points": pts, "prefix": prefix, "length": total, "cells": wp_cells})
		for i in range(wp_cells.size() - 1):
			for c in _cells_on_segment(wp_cells[i], wp_cells[i + 1]):
				if c.x >= 0 and c.x < cols and c.y >= 0 and c.y < rows:
					_path_cells[c] = true


func _cells_on_segment(a: Vector2i, b: Vector2i) -> Array:
	var out: Array = [a]
	var cur: Vector2i = a
	var dx: int = signi(b.x - a.x)
	var dy: int = signi(b.y - a.y)
	var guard: int = 0
	while cur != b and guard < 256:
		if cur.x != b.x:
			cur.x += dx
		if cur.y != b.y:
			cur.y += dy
		out.append(cur)
		guard += 1
	return out


func _cell_center(c: Vector2i) -> Vector2:
	return Vector2((float(c.x) + 0.5) * cell, (float(c.y) + 0.5) * cell)


func cell_for_position(pos: Vector2) -> Vector2i:
	return Vector2i(int(floor(pos.x / cell)), int(floor(pos.y / cell)))


func is_buildable(c: Vector2i) -> bool:
	if c.x < 0 or c.y < 0 or c.x >= cols or c.y >= rows:
		return false
	if _path_cells.has(c) or _blocked_cells.has(c):
		return false
	return tower_id_at(c) == -1


func path_cells() -> Dictionary:
	return _path_cells


func blocked_cells() -> Dictionary:
	return _blocked_cells


func route_points(route_index: int) -> PackedVector2Array:
	if route_index < 0 or route_index >= _route_data.size():
		return PackedVector2Array()
	return _route_data[route_index]["points"]


func route_length(route_index: int) -> float:
	if route_index < 0 or route_index >= _route_data.size():
		return 0.0
	return float(_route_data[route_index]["length"])


func _sample_route(route_index: int, dist: float) -> Vector2:
	var rd: Dictionary = _route_data[route_index]
	var pts: PackedVector2Array = rd["points"]
	var pref: PackedFloat32Array = rd["prefix"]
	if dist <= 0.0:
		return pts[0]
	for i in range(pts.size() - 1):
		if dist <= pref[i + 1]:
			var seg: float = pref[i + 1] - pref[i]
			var f: float = 0.0 if seg <= 0.0 else (dist - pref[i]) / seg
			return pts[i].lerp(pts[i + 1], f)
	return pts[pts.size() - 1]


# ================================================================= RUN LIFECYCLE
func _reset_to_title() -> void:
	state = "title"
	phase = "idle"
	paused = false
	max_integrity = int(economy_cfg.get("starting_integrity", 20))
	gold = int(economy_cfg.get("starting_gold", 260))
	integrity = max_integrity
	wave_index = 0
	prep_remaining = 0.0
	wave_time = 0.0
	elapsed = 0.0
	burst_cd = 0.0
	mend_cd = 0.0
	towers = []
	enemies = []
	links = []
	events = []
	wave_queue = []
	_next_tower_id = 1
	_next_enemy_id = 1
	last_error = ""
	stats = {"kills": 0, "leaks": 0, "earned": 0, "spent": 0, "refunded": 0, "shots": 0,
			"bursts": 0, "mends": 0, "leaked_integrity": 0, "built": 0, "sold": 0,
			"upgrades": 0, "early_bonus": 0}


func start_game() -> void:
	# BUG: partial reset only. elapsed, cooldowns, links, stats, events and the
	# paused flag survive a restart. Should be a complete fresh run.
	state = "playing"
	phase = "prep"
	prep_remaining = float(economy_cfg.get("prep_time", 10.0))
	gold = int(economy_cfg.get("starting_gold", 260))
	integrity = int(economy_cfg.get("starting_integrity", 20))
	wave_index = 0
	towers = []
	enemies = []
	wave_queue = []
	_next_tower_id = 1
	_next_enemy_id = 1
	_emit({"type": "run_start"})


func _defeat() -> void:
	if state != "playing":
		return
	integrity = 0
	state = "defeat"
	phase = "ended"
	paused = false
	enemies.clear()
	wave_queue.clear()
	_emit({"type": "defeat"})


func toggle_pause() -> bool:
	if state != "playing":
		return paused
	paused = not paused
	return paused


func set_paused(value: bool) -> void:
	if state == "playing":
		paused = value


func advance(dt: float) -> void:
	## Advance the simulation by dt seconds (clamped to <= 1/60 s substeps).
	if state != "playing" or paused or dt <= 0.0:
		return
	var steps: int = int(ceil(dt / MAX_STEP))
	if steps < 1:
		steps = 1
	var step: float = dt / float(steps)
	for i in range(steps):
		if state != "playing":
			break
		_step(step)


func _step(dt: float) -> void:
	elapsed += dt
	burst_cd = maxf(0.0, burst_cd - dt)
	mend_cd = maxf(0.0, mend_cd - dt)
	if phase == "prep":
		prep_remaining -= dt
		if prep_remaining <= 0.0:
			_start_wave()
		return
	if phase != "combat":
		return
	wave_time += dt
	_spawn_due()
	_update_enemies(dt)
	if state != "playing":
		return
	_update_towers(dt)
	_check_wave_end()


func _start_wave() -> void:
	if wave_index >= waves.size():
		return
	phase = "combat"
	prep_remaining = 0.0
	wave_time = 0.0
	wave_queue = _build_queue(waves[wave_index])
	_emit({"type": "wave_start", "wave": wave_index + 1, "label": str(waves[wave_index].get("label", ""))})


func _build_queue(wave: Dictionary) -> Array:
	var queue: Array = []
	var seq: int = 0
	for g in wave.get("groups", []):
		var count: int = int(g.get("count", 0))
		var gap: float = float(g.get("gap", 1.0))
		var delay: float = float(g.get("delay", 0.0))
		for i in range(count):
			queue.append({"t": delay + gap * float(i), "seq": seq, "kind": str(g.get("kind", "grub")),
					"route": int(g.get("route", 0))})
			seq += 1
	queue.sort_custom(_queue_less)
	return queue


func _queue_less(a: Dictionary, b: Dictionary) -> bool:
	if not is_equal_approx(float(a["t"]), float(b["t"])):
		return float(a["t"]) < float(b["t"])
	return int(a["seq"]) < int(b["seq"])


func _spawn_due() -> void:
	while not wave_queue.is_empty() and float(wave_queue[0].get("t", 0.0)) <= wave_time:
		var s: Dictionary = wave_queue.pop_front()
		_spawn_enemy(str(s["kind"]), int(s["route"]))


func _spawn_enemy(kind: String, route_index: int) -> int:
	if not enemy_defs.has(kind):
		return -1
	if route_index < 0 or route_index >= _route_data.size():
		return -1
	var def: Dictionary = enemy_defs[kind]
	var hp: float = float(def.get("hp", 1.0))
	var pts: PackedVector2Array = _route_data[route_index]["points"]
	var e: Dictionary = {"id": _next_enemy_id, "kind": kind, "route": route_index, "hp": hp,
			"max_hp": hp, "dist": 0.0, "pos": pts[0], "slow": 0.0, "dead": false, "killed_by": -1}
	_next_enemy_id += 1
	enemies.append(e)
	return int(e["id"])


func call_next_wave() -> bool:
	# Starts the pending wave. BUG: the early-call gold bonus is always 0
	# (the field prep_remaining * call_bonus_per_second is never paid).
	if state != "playing" or phase != "prep":
		return false
	_emit({"type": "call", "bonus": 0, "wave": wave_index + 1})
	_start_wave()
	return true


func _check_wave_end() -> void:
	if state != "playing" or phase != "combat":
		return
	if not wave_queue.is_empty():
		return
	for e in enemies:
		if not bool(e.get("dead", false)):
			return
	var reward: int = 0
	if wave_index < waves.size():
		reward = int(waves[wave_index].get("reward", 0))
	gold += reward
	stats["earned"] = int(stats["earned"]) + reward
	_emit({"type": "wave_clear", "wave": wave_index + 1, "reward": reward})
	wave_index += 1
	if wave_index >= waves.size():
		wave_index = waves.size()
		state = "victory"
		phase = "ended"
		paused = false
		_emit({"type": "victory"})
	else:
		phase = "prep"
		prep_remaining = float(economy_cfg.get("prep_time", 10.0))
		wave_time = 0.0


# ================================================================= TOWER ACTIONS
func _tower_index(id: int) -> int:
	for i in range(towers.size()):
		if int(towers[i]["id"]) == id:
			return i
	return -1


func get_tower(id: int) -> Dictionary:
	var idx: int = _tower_index(id)
	if idx < 0:
		return {}
	return towers[idx]


func tower_id_at(c: Vector2i) -> int:
	for t in towers:
		if t["cell"] == c:
			return int(t["id"])
	return -1


func place_tower(c: Vector2i, kind: String) -> int:
	## Returns the new tower id, or -1 (see last_error: not_playing, unknown_kind,
	## out_of_bounds, on_route, blocked, occupied, gold).
	last_error = ""
	if state != "playing":
		last_error = "not_playing"
		return -1
	if not tower_defs.has(kind):
		last_error = "unknown_kind"
		return -1
	if c.x < 0 or c.y < 0 or c.x >= cols or c.y >= rows:
		last_error = "out_of_bounds"
		return -1
	if _path_cells.has(c):
		last_error = "on_route"
		return -1
	if _blocked_cells.has(c):
		last_error = "blocked"
		return -1
	if tower_id_at(c) != -1:
		last_error = "occupied"
		return -1
	var cost: int = int(tower_defs[kind].get("cost", 0))
	if gold < cost:
		last_error = "gold"
		return -1
	gold -= cost
	stats["spent"] = int(stats["spent"]) + cost
	stats["built"] = int(stats["built"]) + 1
	var t: Dictionary = {"id": _next_tower_id, "kind": kind, "cell": c, "pos": _cell_center(c),
			"level": 1, "cooldown": 0.0, "target_mode": "first", "invested": cost,
			"kills": 0, "damage_dealt": 0.0, "links": [], "eff": {}}
	_next_tower_id += 1
	towers.append(t)
	_refresh_links()
	_emit({"type": "build", "id": int(t["id"]), "kind": kind, "cell": c})
	return int(t["id"])


func sell_tower(id: int) -> int:
	## Refunds floor(invested * sell_refund); returns the refund or -1.
	last_error = ""
	if state != "playing":
		last_error = "not_playing"
		return -1
	var idx: int = _tower_index(id)
	if idx < 0:
		last_error = "no_such_tower"
		return -1
	var t: Dictionary = towers[idx]
	var refund: int = int(floor(float(t["invested"]) * 0.5))  # BUG: pays 50% instead of 70%
	gold += refund
	stats["refunded"] = int(stats["refunded"]) + refund
	stats["sold"] = int(stats["sold"]) + 1
	towers.remove_at(idx)
	_refresh_links()
	_emit({"type": "sell", "id": id, "refund": refund})
	return refund


func upgrade_cost(kind: String, level: int) -> int:
	# TODO: upgrades are not implemented in the starter.
	return -1


func tower_upgrade_cost(id: int) -> int:
	var t: Dictionary = get_tower(id)
	if t.is_empty():
		return -1
	return upgrade_cost(str(t["kind"]), int(t["level"]))


func upgrade_tower(id: int) -> bool:
	# TODO: upgrades are not implemented in the starter.
	last_error = "not_implemented"
	return false


func set_target_mode(id: int, mode: String) -> bool:
	# TODO: target selection is not implemented in the starter.
	last_error = "not_implemented"
	return false


func cycle_target_mode(id: int) -> String:
	# TODO: target selection is not implemented in the starter.
	last_error = "not_implemented"
	return ""


# ================================================================= LINKS (THE HOOK)
func _refresh_links() -> void:
	# TODO: the mycelium link graph is not implemented in the starter.
	links = []
	for t in towers:
		t["links"] = []
	_refresh_all_effective()


func _link_pair_less(p: Dictionary, q: Dictionary) -> bool:
	if int(p["cheb"]) != int(q["cheb"]):
		return int(p["cheb"]) < int(q["cheb"])
	if not is_equal_approx(float(p["euclid"]), float(q["euclid"])):
		return float(p["euclid"]) < float(q["euclid"])
	if int(p["a"]) != int(q["a"]):
		return int(p["a"]) < int(q["a"])
	return int(p["b"]) < int(q["b"])


func _refresh_all_effective() -> void:
	for t in towers:
		t["eff"] = _compute_effective(t)


func _compute_effective(t: Dictionary) -> Dictionary:
	# TODO: link bonuses are not implemented yet (damage_mult / rate_mult stay 1.0).
	var def: Dictionary = tower_defs[t["kind"]]
	var lvl: int = int(t["level"])
	var dmg_step: float = pow(float(balance_cfg.get("damage_mult_per_level", 1.5)), float(lvl - 1))
	var int_step: float = pow(float(balance_cfg.get("interval_mult_per_level", 0.9)), float(lvl - 1))
	return {
		"role": str(def.get("role", "attack")),
		"damage": float(def.get("damage", 0.0)) * dmg_step,
		"range_px": (float(def.get("range", 0.0)) + float(balance_cfg.get("range_add_per_level", 0.25)) * float(lvl - 1)) * cell,
		"interval": float(def.get("interval", 0.0)) * int_step,
		"splash_px": float(def.get("splash", 0.0)) * cell,
		"slow": float(def.get("slow", 0.0)) + float(balance_cfg.get("slow_add_per_level", 0.05)) * float(lvl - 1),
		"damage_mult": 1.0,
		"rate_mult": 1.0,
		"level": lvl,
	}


# ================================================================= COMBAT
func _enemy_radius(kind: String) -> float:
	return float(enemy_defs[kind].get("radius", 9.0))


func _slow_at(p: Vector2) -> float:
	# TODO: rimecap aura slows are not implemented in the starter.
	return 0.0


func _update_enemies(dt: float) -> void:
	if enemies.is_empty():
		return
	var i: int = enemies.size() - 1
	while i >= 0:
		var e: Dictionary = enemies[i]
		if bool(e.get("dead", false)):
			i -= 1
			continue
		var def: Dictionary = enemy_defs[e["kind"]]
		var slow: float = _slow_at(e["pos"])
		e["slow"] = slow
		e["dist"] = float(e["dist"]) + float(def.get("speed", 0.0)) * (1.0 - slow) * dt
		var rd: Dictionary = _route_data[int(e["route"])]
		if float(e["dist"]) >= float(rd["length"]):
			var pts: PackedVector2Array = rd["points"]
			e["pos"] = pts[pts.size() - 1]
			_leak_enemy(i)
			if state != "playing":
				return
		else:
			e["pos"] = _sample_route(int(e["route"]), float(e["dist"]))
		i -= 1


func _leak_enemy(index: int) -> void:
	var e: Dictionary = enemies[index]
	var amt: int = int(enemy_defs[e["kind"]].get("leak", 1))
	integrity = maxi(0, integrity - amt)
	stats["leaks"] = int(stats["leaks"]) + 1
	stats["leaked_integrity"] = int(stats["leaked_integrity"]) + amt
	_emit({"type": "leak", "pos": e["pos"], "amount": amt, "kind": e["kind"]})
	enemies.remove_at(index)
	if integrity <= 0:
		_defeat()


func _update_towers(dt: float) -> void:
	# TODO: towers never fire in the starter. There is no cooldown, no targeting,
	# no projectile/spore damage and no kill handling at all.
	pass


func _pick_target(t: Dictionary) -> int:
	# TODO: four target modes (first/last/strong/nearest) are not implemented.
	return -1


func _fire(t: Dictionary, target: Dictionary) -> void:
	var eff: Dictionary = t["eff"]
	stats["shots"] = int(stats["shots"]) + 1
	var from: Vector2 = t["pos"]
	var to: Vector2 = target["pos"]
	var raw: float = float(eff["damage"]) * float(eff["damage_mult"])
	var splash_px: float = float(eff["splash_px"])
	var tid: int = int(t["id"])
	_emit({"type": "shot", "from": from, "to": to, "kind": str(t["kind"]), "splash": splash_px, "tower": tid})
	if splash_px > 0.0:
		for i in range(enemies.size()):
			var e: Dictionary = enemies[i]
			if bool(e.get("dead", false)):
				continue
			var ep: Vector2 = e["pos"]
			if ep.distance_to(to) <= splash_px:
				_damage_enemy(e, raw, tid)
	else:
		if not bool(target.get("dead", false)):
			_damage_enemy(target, raw, tid)


func _damage_enemy(e: Dictionary, raw: float, by_tower: int) -> float:
	# BUG: flat armour is ignored (raw damage is applied as-is, floor 1).
	var dmg: float = maxf(1.0, raw)
	e["hp"] = float(e["hp"]) - dmg
	if by_tower >= 0:
		var t: Dictionary = get_tower(by_tower)
		if not t.is_empty():
			t["damage_dealt"] = float(t["damage_dealt"]) + dmg
	if float(e["hp"]) <= 0.0 and not bool(e.get("dead", false)):
		e["dead"] = true
		e["killed_by"] = by_tower
	return dmg


func _reap_dead() -> void:
	var i: int = enemies.size() - 1
	while i >= 0:
		var e: Dictionary = enemies[i]
		if bool(e.get("dead", false)):
			var bounty: int = int(enemy_defs[e["kind"]].get("bounty", 0))
			gold += bounty
			stats["earned"] = int(stats["earned"]) + bounty
			stats["kills"] = int(stats["kills"]) + 1
			var by: int = int(e.get("killed_by", -1))
			if by >= 0:
				var t: Dictionary = get_tower(by)
				if not t.is_empty():
					t["kills"] = int(t["kills"]) + 1
			_emit({"type": "kill", "pos": e["pos"], "kind": str(e["kind"]), "bounty": bounty})
			enemies.remove_at(i)
		i -= 1


# ================================================================= SKILLS
func skill_cooldown(name: String) -> float:
	if name == "burst":
		return burst_cd
	if name == "mend":
		return mend_cd
	return 0.0


func use_skill(name: String) -> bool:
	# TODO: Spore Burst and Vein Mend are not implemented in the starter.
	last_error = "not_implemented"
	return false


# ================================================================= EVENTS / SUMMARY
func _emit(ev: Dictionary) -> void:
	ev["at"] = elapsed
	events.append(ev)
	if events.size() > 4096:
		events = events.slice(events.size() - 2048)


func drain_events() -> Array:
	var out: Array = events
	events = []
	return out


func score() -> int:
	var s: int = 0
	if not stats.is_empty():
		s = int(stats.get("earned", 0)) + int(stats.get("kills", 0)) * 10
	s += integrity * 100 + wave_index * 50
	if state == "victory":
		s += 1000
	return s


func summary() -> Dictionary:
	var cleared: int = wave_index
	return {
		"state": state,
		"victory": state == "victory",
		"defeat": state == "defeat",
		"gold": gold,
		"integrity": integrity,
		"max_integrity": max_integrity,
		"wave_index": wave_index,
		"waves_cleared": cleared,
		"wave_total": waves.size(),
		"kills": int(stats.get("kills", 0)),
		"leaks": int(stats.get("leaks", 0)),
		"earned": int(stats.get("earned", 0)),
		"spent": int(stats.get("spent", 0)),
		"built": int(stats.get("built", 0)),
		"upgrades": int(stats.get("upgrades", 0)),
		"bursts": int(stats.get("bursts", 0)),
		"mends": int(stats.get("mends", 0)),
		"early_bonus": int(stats.get("early_bonus", 0)),
		"links": links.size(),
		"towers": towers.size(),
		"elapsed": elapsed,
		"score": score(),
	}
