extends SceneTree
## GILLWARDEN (order 14981) - independent acceptance harness (logic group).
##
## Injected by verify.py into a throw-away copy of the candidate project and run as:
##   godot --headless --path <copy> --script <copy>/__verify_harness.gd -- --out=<json>
##
## It does NOT read or call the candidate's tests or scripts/autopilot.gd. It loads
## res://scripts/core.gd, drives the API documented in PROBLEM.md section 4 with its
## own probes and its own "Warden-2" pilot, and writes a JSON report of checks.

var CoreScript = null
var core = null
var results: Array = []
var passed: int = 0
var failed: int = 0
var out_path: String = ""
var pilot_summary: Dictionary = {}
var idle_summary: Dictionary = {}
var _pi: int = 0

# Independent verifier pilot plan (NOT the candidate's demo plan).
const PILOT_PLAN: Array = [
	# --- central 2x2 block: two lanterns, a briar and a rimecap
	{"do": "place", "kind": "lantern", "cell": Vector2i(8, 6), "after": 0},
	{"do": "place", "kind": "lantern", "cell": Vector2i(8, 7), "after": 0},
	{"do": "place", "kind": "briar", "cell": Vector2i(9, 6), "after": 0},
	{"do": "place", "kind": "rimecap", "cell": Vector2i(9, 7), "after": 0},
	# --- lower loop cluster: lantern, briar, rimecap, mycore
	{"do": "upgrade", "cell": Vector2i(9, 6), "after": 1},
	{"do": "place", "kind": "lantern", "cell": Vector2i(10, 10), "after": 1},
	{"do": "upgrade", "cell": Vector2i(8, 6), "after": 2},
	{"do": "place", "kind": "briar", "cell": Vector2i(11, 10), "after": 2},
	{"do": "upgrade", "cell": Vector2i(8, 7), "after": 3},
	{"do": "place", "kind": "rimecap", "cell": Vector2i(9, 10), "after": 3},
	{"do": "upgrade", "cell": Vector2i(9, 6), "after": 4},
	{"do": "place", "kind": "mycore", "cell": Vector2i(10, 9), "after": 4},
	{"do": "upgrade", "cell": Vector2i(8, 6), "after": 5},
	{"do": "upgrade", "cell": Vector2i(8, 7), "after": 5},
	{"do": "place", "kind": "lantern", "cell": Vector2i(13, 8), "after": 6},
	{"do": "upgrade", "cell": Vector2i(9, 7), "after": 6},
	{"do": "upgrade", "cell": Vector2i(10, 10), "after": 7},
	{"do": "place", "kind": "lantern", "cell": Vector2i(14, 8), "after": 7},
	{"do": "upgrade", "cell": Vector2i(11, 10), "after": 8},
	{"do": "upgrade", "cell": Vector2i(10, 10), "after": 8},
	{"do": "upgrade", "cell": Vector2i(9, 7), "after": 9},
	{"do": "place", "kind": "lantern", "cell": Vector2i(13, 9), "after": 9},
	{"do": "upgrade", "cell": Vector2i(13, 8), "after": 9},
	{"do": "upgrade", "cell": Vector2i(11, 10), "after": 10},
]


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_path = a.substr(6)
	var loaded: bool = false
	if FileAccess.file_exists("res://scripts/core.gd"):
		CoreScript = load("res://scripts/core.gd")
		loaded = CoreScript != null
	ck("api.core_loads", loaded, "res://scripts/core.gd")
	if loaded:
		_t_api()
		_t_lifecycle()
		_t_build()
		_t_links()
		_t_targeting()
		_t_combat()
		_t_leaks()
		_t_skills()
		_t_flow()
		_t_pilot()
		_t_idle()
	var report: Dictionary = {"checks": results, "passed": passed, "failed": failed,
			"pilot": pilot_summary, "idle": idle_summary}
	if out_path != "":
		var f: FileAccess = FileAccess.open(out_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(report))
			f.close()
		else:
			print("HARNESS_WRITE_FAIL " + out_path)
	print("HARNESS_SUMMARY pass=%d fail=%d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func ck(id: String, ok: bool, detail: String = "") -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	results.append({"id": id, "ok": ok, "detail": str(detail).substr(0, 400)})
	print("HCHECK %s %s %s" % ["PASS" if ok else "FAIL", id, str(detail).substr(0, 200)])


func near(a: float, b: float, eps: float = 0.0001) -> bool:
	return absf(a - b) <= eps


func _fresh() -> bool:
	core = CoreScript.new()
	if core == null:
		return false
	core.start_game()
	return true


func _manual_combat() -> void:
	core.phase = "combat"
	core.wave_time = 0.0
	core.wave_queue = []
	core.prep_remaining = 0.0


func _spawn_at(kind: String, route: int, dist: float) -> Dictionary:
	core._spawn_enemy(kind, route)
	if core.enemies.is_empty():
		return {}
	var e: Dictionary = core.enemies[core.enemies.size() - 1]
	e["dist"] = dist
	e["pos"] = core._sample_route(route, dist)
	return e


func _tower_by_cell(col: int, row: int) -> Dictionary:
	var tid: int = int(core.tower_id_at(Vector2i(col, row)))
	if tid < 0:
		return {}
	var t = core.get_tower(tid)
	if typeof(t) == TYPE_DICTIONARY:
		return t
	return {}


func _eff_mul(t: Dictionary, key: String, default_value: float) -> float:
	var eff = t.get("eff", {})
	if typeof(eff) != TYPE_DICTIONARY:
		return -999.0
	return float((eff as Dictionary).get(key, default_value))


func _alive_ids() -> Array:
	var ids: Array = []
	for e in core.enemies:
		if not bool(e.get("dead", false)):
			ids.append(int(e["id"]))
	return ids


# ================================================================= API / CONTENT
func _t_api() -> void:
	core = CoreScript.new()
	ck("api.fresh_state", str(core.state) == "title" and str(core.phase) == "idle" and int(core.gold) == 260
			and int(core.integrity) == 20 and core.towers.is_empty() and core.enemies.is_empty(),
			"state=%s phase=%s gold=%s" % [str(core.state), str(core.phase), str(core.gold)])
	ck("api.tables", core.tower_defs.size() == 4 and core.enemy_defs.size() == 4
			and core.waves.size() == 10 and core.tower_order == ["lantern", "briar", "rimecap", "mycore"]
			and core.enemy_order == ["grub", "skitter", "shellback", "matriarch"], "defs 4/4 waves 10")
	var names: Array = ["start_game", "advance", "place_tower", "sell_tower", "upgrade_tower",
			"set_target_mode", "cycle_target_mode", "use_skill", "call_next_wave", "toggle_pause",
			"set_paused", "drain_events", "summary", "score", "get_tower", "tower_id_at",
			"is_buildable", "cell_for_position", "route_points", "route_length", "upgrade_cost",
			"tower_upgrade_cost", "skill_cooldown"]
	var missing: Array = []
	for nm in names:
		if not core.has_method(str(nm)):
			missing.append(str(nm))
	ck("api.public_methods", missing.is_empty(), "missing: " + ",".join(missing))
	var hooks: Array = ["_spawn_enemy", "_sample_route", "_pick_target", "_slow_at", "_damage_enemy",
			"_reap_dead", "_refresh_links", "_compute_effective"]
	var miss2: Array = []
	for nm in hooks:
		if not core.has_method(str(nm)):
			miss2.append(str(nm))
	ck("api.probe_hooks", miss2.is_empty(), "missing: " + ",".join(miss2))
	ck("api.economy_pinned", int(core.economy_cfg.get("starting_gold", -1)) == 260
			and int(core.economy_cfg.get("starting_integrity", -1)) == 20
			and near(float(core.economy_cfg.get("prep_time", -1.0)), 10.0)
			and near(float(core.economy_cfg.get("sell_refund", -1.0)), 0.7), "260 / 20 / 10 s / 0.7")
	ck("api.link_contract_pinned", int(core.link_cfg.get("max_links", -1)) == 2
			and int(core.link_cfg.get("range", -1)) == 2
			and near(float(core.link_cfg.get("base_damage_bonus", -1.0)), 0.15)
			and near(float(core.link_cfg.get("mycore_damage_per_level", -1.0)), 0.2)
			and near(float(core.link_cfg.get("mycore_rate_per_level", -1.0)), 0.08), "2 links / range 2 / .15 / .2 / .08")
	ck("api.level_contract_pinned", int(core.balance_cfg.get("max_level", -1)) == 3
			and near(float(core.balance_cfg.get("damage_mult_per_level", -1.0)), 1.5)
			and near(float(core.balance_cfg.get("interval_mult_per_level", -1.0)), 0.9)
			and near(float(core.balance_cfg.get("range_add_per_level", -1.0)), 0.25), "3 levels, x1.5, x0.9, +0.25 cell")
	ck("api.skills_pinned", near(float(core.skills_cfg.get("burst", {}).get("cooldown", -1.0)), 24.0)
			and near(float(core.skills_cfg.get("burst", {}).get("damage", -1.0)), 26.0)
			and near(float(core.skills_cfg.get("mend", {}).get("cooldown", -1.0)), 40.0)
			and int(core.skills_cfg.get("mend", {}).get("heal", -1)) == 3, "burst 26 dmg / 24 s; mend +3 / 40 s")
	var total: int = 0
	var ok_groups: bool = true
	for w in core.waves:
		if not w.has("groups") or (w["groups"] as Array).is_empty():
			ok_groups = false
		for g in w["groups"]:
			if not core.enemy_defs.has(g["kind"]) or not [0, 1].has(int(g["route"])) or int(g["count"]) <= 0:
				ok_groups = false
			total += int(g["count"])
	ck("api.waves_wellformed", ok_groups and total == 366 and core.waves[8]["label"] == "The Matriarch"
			and core.waves[9]["label"] == "Heart of the Vein", "groups ok, total=%d" % total)
	ck("api.map", int(core.cols) == 20 and int(core.rows) == 15 and near(float(core.cell), 48.0)
			and core.is_buildable(Vector2i(8, 6)) and not core.is_buildable(Vector2i(8, 5))
			and not core.is_buildable(Vector2i(1, 1)) and not core.is_buildable(Vector2i(20, 0))
			and core.route_points(0).size() == 8 and core.route_points(1).size() == 8, "20x15x48, 8 waypoints x2")
	ck("api.routes", core.route_points(0)[0].y == 120.0 and core.route_points(1)[0].y == 552.0
			and core.route_points(0)[core.route_points(0).size() - 1] == core.route_points(1)[core.route_points(1).size() - 1]
			and core.route_length(0) > 1400.0 and core.route_length(1) > 1400.0
			and core._sample_route(0, 0.0) == core.route_points(0)[0], "entries 120/552, shared exit, >1400 px each")


# ================================================================= LIFECYCLE
func _t_lifecycle() -> void:
	core = CoreScript.new()
	var before: int = int(core.place_tower(Vector2i(8, 6), "lantern")) if core.has_method("place_tower") else -1
	ck("life.title_blocks_building", before == -1, "place on title returns %d" % before)
	core.advance(1.0)
	ck("life.title_no_clock", near(float(core.elapsed), 0.0), "elapsed=%s" % str(core.elapsed))
	core.start_game()
	ck("life.start", str(core.state) == "playing" and str(core.phase) == "prep"
			and near(float(core.prep_remaining), 10.0) and near(float(core.elapsed), 0.0)
			and near(float(core.burst_cd), 0.0) and near(float(core.mend_cd), 0.0), "playing/prep/10 s")
	ck("life.start_resources", int(core.gold) == 260 and int(core.integrity) == 20
			and core.towers.is_empty() and core.enemies.is_empty() and core.links.is_empty(), "260/20/empty")
	core.advance(1.0)
	ck("life.advance_delta", near(float(core.prep_remaining), 9.0, 0.002) and near(float(core.elapsed), 1.0, 0.002),
			"prep=%s elapsed=%s" % [str(core.prep_remaining), str(core.elapsed)])
	core.advance(9.0)
	ck("life.wave_autostart", str(core.phase) == "combat" and int(core.wave_index) == 0
			and near(float(core.wave_time), 0.0, 0.002) and core.wave_queue.size() == 13,
			"phase=%s queue=%d" % [str(core.phase), core.wave_queue.size()])
	core.advance(1.0 / 30.0)
	ck("life.first_spawn", core.enemies.size() == 1, "enemies=%d" % core.enemies.size())
	core.advance(12.0)
	ck("life.all_spawned", core.wave_queue.is_empty() and core.enemies.size() == 13,
			"queue=%d enemies=%d" % [core.wave_queue.size(), core.enemies.size()])
	var called: bool = bool(core.call_next_wave())
	ck("life.no_call_in_combat", called == false and str(core.phase) == "combat", "call_next_wave=%s" % str(called))
	# events
	core = CoreScript.new()
	core.start_game()
	var evs: Array = core.drain_events()
	ck("life.run_start_event", evs.size() == 1 and str(evs[0].get("type", "")) == "run_start", str(evs.size()))
	ck("life.drain_clears", core.drain_events().is_empty(), "second drain empty")
	# pause
	if _fresh():
		core.advance(1.0)
		var paused_ok: bool = bool(core.toggle_pause())
		var t0: float = float(core.elapsed)
		var p0: float = float(core.prep_remaining)
		core.advance(3.0)
		ck("life.pause_freezes", paused_ok == true and bool(core.paused) and float(core.elapsed) == t0
				and float(core.prep_remaining) == p0, "elapsed=%s -> %s" % [str(t0), str(core.elapsed)])
		var resumed: bool = not bool(core.toggle_pause())
		core.advance(0.5)
		ck("life.pause_resumes", resumed and not bool(core.paused) and float(core.elapsed) > t0, "elapsed=%s" % str(core.elapsed))


# ================================================================= BUILD / ECONOMY
func _t_build() -> void:
	if not _fresh():
		return
	var t1: int = int(core.place_tower(Vector2i(8, 6), "lantern"))
	ck("build.lantern", t1 == 1 and int(core.gold) == 210 and core.towers.size() == 1
			and str(core.towers[0].get("kind", "")) == "lantern" and int(core.towers[0].get("level", 0)) == 1,
			"id=%d gold=%d" % [t1, int(core.gold)])
	var r_occ: int = int(core.place_tower(Vector2i(8, 6), "lantern"))
	var err_occ: String = str(core.last_error)
	var r_route: int = int(core.place_tower(Vector2i(8, 5), "lantern"))
	var err_route: String = str(core.last_error)
	var r_block: int = int(core.place_tower(Vector2i(1, 1), "lantern"))
	var err_block: String = str(core.last_error)
	var r_oob: int = int(core.place_tower(Vector2i(30, 2), "lantern"))
	var err_oob: String = str(core.last_error)
	var r_kind: int = int(core.place_tower(Vector2i(9, 6), "dragon"))
	var err_kind: String = str(core.last_error)
	ck("build.validation", r_occ == -1 and err_occ == "occupied" and r_route == -1 and err_route == "on_route"
			and r_block == -1 and err_block == "blocked" and r_oob == -1 and err_oob == "out_of_bounds"
			and r_kind == -1 and err_kind == "unknown_kind",
			"occ=%s route=%s blocked=%s oob=%s kind=%s" % [err_occ, err_route, err_block, err_oob, err_kind])
	ck("build.failed_place_keeps_gold", int(core.gold) == 210 and core.towers.size() == 1, "gold=%d" % int(core.gold))
	if _fresh():
		core.gold = 10
		var r_ng: int = int(core.place_tower(Vector2i(8, 6), "lantern"))
		ck("build.no_gold", r_ng == -1 and str(core.last_error) == "gold" and int(core.gold) == 10,
				"gold=%d err=%s" % [int(core.gold), str(core.last_error)])
	ck("build.upgrade_costs", int(core.upgrade_cost("lantern", 1)) == 45 and int(core.upgrade_cost("lantern", 2)) == 65
			and int(core.upgrade_cost("lantern", 3)) == -1 and int(core.upgrade_cost("briar", 1)) == 68
			and int(core.upgrade_cost("mycore", 1)) == 86 and int(core.upgrade_cost("mycore", 2)) == 124,
			"%s %s %s %s %s %s" % [str(core.upgrade_cost("lantern", 1)), str(core.upgrade_cost("lantern", 2)), str(core.upgrade_cost("lantern", 3)), str(core.upgrade_cost("briar", 1)), str(core.upgrade_cost("mycore", 1)), str(core.upgrade_cost("mycore", 2))])
	if not _fresh():
		return
	var lid: int = int(core.place_tower(Vector2i(8, 6), "lantern"))
	var u1: bool = bool(core.upgrade_tower(lid))
	var lvl1: int = int(core.towers[0].get("level", 0))
	var gold1: int = int(core.gold)
	var u2: bool = bool(core.upgrade_tower(lid))
	var lvl2: int = int(core.towers[0].get("level", 0))
	var gold2: int = int(core.gold)
	var u3: bool = bool(core.upgrade_tower(lid))
	ck("build.upgrade_flow", u1 and u2 and not u3 and lvl1 == 2 and lvl2 == 3 and gold1 == 165 and gold2 == 100
			and str(core.last_error) == "max_level", "gold %d -> %d -> %d, lvl %d -> %d -> %d, err=%s" % [gold1, gold2, int(core.gold), lvl1, lvl2, int(core.towers[0].get("level", 0)), str(core.last_error)])
	ck("build.upgrade_effects", near(_eff_mul(core.towers[0], "damage", -1.0), 20.25)
			and near(float(core.towers[0].get("eff", {}).get("range_px", -1.0)), 144.0)
			and near(float(core.towers[0].get("eff", {}).get("interval", -1.0)), 0.405),
			"dmg=%s rng=%s int=%s" % [str(_eff_mul(core.towers[0], "damage", -1.0)), str(core.towers[0].get("eff", {}).get("range_px", -1.0)), str(core.towers[0].get("eff", {}).get("interval", -1.0))])
	ck("build.tower_upgrade_cost", int(core.tower_upgrade_cost(lid)) == -1 and int(core.tower_upgrade_cost(999)) == -1
			and bool(core.get_tower(999).is_empty()), "max-level cost=-1, unknown tower empty")
	if _fresh():
		var nid: int = int(core.place_tower(Vector2i(8, 6), "lantern"))
		core.gold = 0
		var fail: bool = bool(core.upgrade_tower(nid))
		ck("build.upgrade_needs_gold", fail == false and str(core.last_error) == "gold"
				and int(core.towers[0].get("level", 0)) == 1, "err=%s" % str(core.last_error))
	var sref: int = int(core.sell_tower(12345)) if core.has_method("sell_tower") else -1
	ck("build.sell_unknown", sref == -1, "refund=%d" % sref)
	if not _fresh():
		return
	var sid: int = int(core.place_tower(Vector2i(8, 6), "lantern"))
	core.upgrade_tower(sid)
	core.upgrade_tower(sid)
	var g_before: int = int(core.gold)
	var refund: int = int(core.sell_tower(sid))
	ck("build.sell_invested", refund == 112 and int(core.gold) == g_before + 112 and core.towers.is_empty()
			and core.links.is_empty(), "invested 50+45+65=160 -> refund %d (expect 112), gold %d -> %d, err=%s" % [refund, g_before, int(core.gold), str(core.last_error)])
	ck("build.sell_stats", int(core.stats.get("sold", -1)) == 1 and int(core.stats.get("refunded", -1)) == 112,
			"sold=%s refunded=%s" % [str(core.stats.get("sold")), str(core.stats.get("refunded"))])
	if _fresh():
		var bid: int = int(core.place_tower(Vector2i(8, 6), "lantern"))
		var r35: int = int(core.sell_tower(bid))
		ck("build.sell_base", r35 == 35 and int(core.gold) == 245, "refund=%d gold=%d" % [r35, int(core.gold)])


# ================================================================= LINKS (THE HOOK)
func _t_links() -> void:
	if not _fresh():
		return
	var t1: int = int(core.place_tower(Vector2i(8, 6), "lantern"))
	ck("links.lone_tower", core.links.is_empty() and near(_eff_mul(core.towers[0], "damage_mult", -1.0), 1.0),
			"links=%d mult=%s" % [core.links.size(), str(_eff_mul(core.towers[0], "damage_mult", -1.0))])
	var t2: int = int(core.place_tower(Vector2i(7, 6), "lantern"))
	var ok_pair: bool = core.links.size() == 1 and core.links[0].size() == 2 and core.links[0].has(t1) and core.links[0].has(t2)
	var a1: Dictionary = core.get_tower(t1)
	ck("links.pair", ok_pair and near(_eff_mul(a1, "damage_mult", -1.0), 1.15)
			and (a1.get("links", []) as Array).has(t2), "links=%s mult=%s" % [str(core.links), str(_eff_mul(a1, "damage_mult", -1.0))])
	var t3: int = int(core.place_tower(Vector2i(9, 6), "briar"))
	ck("links.triangle", core.links.size() == 3 and near(_eff_mul(core.get_tower(t1), "damage_mult", -1.0), 1.30)
			and near(_eff_mul(core.get_tower(t3), "damage_mult", -1.0), 1.30)
			and (core.get_tower(t2).get("links", []) as Array).size() == 2,
			"links=%s mult1=%s mult3=%s" % [str(core.links), str(_eff_mul(core.get_tower(t1), "damage_mult", -1.0)), str(_eff_mul(core.get_tower(t3), "damage_mult", -1.0))])
	var t4: int = int(core.place_tower(Vector2i(8, 7), "rimecap"))
	var d4: Array = core.get_tower(t4).get("links", [])
	ck("links.fourth_recompute", core.links.size() == 4 and d4.size() == 2 and d4.has(t2) and d4.has(t3)
			and (core.get_tower(t1).get("links", []) as Array).size() == 2, "links=%s new=%s" % [str(core.links), str(d4)])
	core.gold += 200   # the 2x2 block spent 235 of the 260 starting gold
	var t5: int = int(core.place_tower(Vector2i(14, 8), "lantern"))
	ck("links.far_no_link", core.links.size() == 4 and (core.get_tower(t5).get("links", []) as Array).is_empty()
			and near(_eff_mul(core.get_tower(t5), "damage_mult", -1.0), 1.0), "links=%d far links=%s" % [core.links.size(), str(core.get_tower(t5).get("links", []))])
	var refund: int = int(core.sell_tower(t2))
	var bad_ref: bool = false
	for ln in core.links:
		if ln.has(t2):
			bad_ref = true
	var tl1: Array = core.get_tower(t1).get("links", [])
	ck("links.sell_rebuild", refund == 35 and not bad_ref and core.links.size() == 3 and tl1.size() == 2
			and tl1.has(t3) and tl1.has(t4), "refund=%d links=%s t1.links=%s" % [refund, str(core.links), str(tl1)])
	# diagonal / distance (free soil: (6,6) and (8,7) are offset (2,1) -> Chebyshev 2)
	if _fresh():
		core.place_tower(Vector2i(6, 6), "lantern")
		var dg: int = int(core.place_tower(Vector2i(8, 7), "lantern"))
		ck("links.chebyshev_range2", dg >= 0 and core.links.size() == 1 and (core.get_tower(dg).get("links", []) as Array).size() == 1, "links=%d" % core.links.size())
	if _fresh():
		core.place_tower(Vector2i(6, 6), "lantern")
		core.place_tower(Vector2i(9, 6), "lantern")
		ck("links.distance3", core.links.is_empty(), "links=%d" % core.links.size())
	# Mycore
	if not _fresh():
		return
	var m: int = int(core.place_tower(Vector2i(8, 6), "mycore"))
	var l: int = int(core.place_tower(Vector2i(8, 7), "lantern"))
	ck("links.mycore_base", core.links.size() == 1 and core.links[0].has(m) and core.links[0].has(l)
			and near(_eff_mul(core.get_tower(l), "damage_mult", -1.0), 1.35)
			and near(_eff_mul(core.get_tower(l), "rate_mult", -1.0), 1.08),
			"links=%s dmg=%s rate=%s" % [str(core.links), str(_eff_mul(core.get_tower(l), "damage_mult", -1.0)), str(_eff_mul(core.get_tower(l), "rate_mult", -1.0))])
	ck("links.mycore_no_attack", str(core.get_tower(m).get("eff", {}).get("role", "")) == "support"
			and core.get_tower(m).get("links", []).size() == 1, "role=%s" % str(core.get_tower(m).get("eff", {}).get("role", "")))
	core.gold = 500
	var mob: bool = bool(core.upgrade_tower(m))
	ck("links.mycore_l2", mob and near(_eff_mul(core.get_tower(l), "damage_mult", -1.0), 1.55)
			and near(_eff_mul(core.get_tower(l), "rate_mult", -1.0), 1.16),
			"dmg=%s rate=%s" % [str(_eff_mul(core.get_tower(l), "damage_mult", -1.0)), str(_eff_mul(core.get_tower(l), "rate_mult", -1.0))])
	var mob2: bool = bool(core.upgrade_tower(m))
	ck("links.mycore_l3", mob2 and near(_eff_mul(core.get_tower(l), "damage_mult", -1.0), 1.75)
			and near(_eff_mul(core.get_tower(l), "rate_mult", -1.0), 1.24),
			"dmg=%s rate=%s" % [str(_eff_mul(core.get_tower(l), "damage_mult", -1.0)), str(_eff_mul(core.get_tower(l), "rate_mult", -1.0))])
	if _fresh():
		core.gold = 1000
		core.place_tower(Vector2i(8, 6), "mycore")
		core.place_tower(Vector2i(8, 7), "lantern")
		core.place_tower(Vector2i(13, 12), "mycore")
		var far: int = int(core.place_tower(Vector2i(14, 12), "lantern"))
		var far_t: Dictionary = core.get_tower(far)
		ck("links.mycore_scoped", core.links.size() == 2 and (far_t.get("links", []) as Array).size() == 1
				and near(_eff_mul(far_t, "damage_mult", -1.0), 1.35),
				"links=%d far=%s dmg=%s" % [core.links.size(), str(far_t.get("links", [])), str(_eff_mul(far_t, "damage_mult", -1.0))])
	# invariant: no tower ever holds more than 2 links
	if _fresh():
		core.gold = 5000
		for pos in [Vector2i(8, 6), Vector2i(8, 7), Vector2i(9, 6), Vector2i(9, 7), Vector2i(7, 6), Vector2i(7, 7), Vector2i(10, 6), Vector2i(10, 7), Vector2i(6, 6)]:
			core.place_tower(pos, "lantern")
		var worst: int = 0
		for t in core.towers:
			worst = maxi(worst, (t.get("links", []) as Array).size())
		ck("links.max_two_per_tower", worst <= 2 and core.links.size() >= 1, "max degree=%d links=%d" % [worst, core.links.size()])


# ================================================================= TARGETING
func _t_targeting() -> void:
	if not _fresh():
		return
	var tid: int = int(core.place_tower(Vector2i(8, 6), "lantern"))
	_manual_combat()
	_spawn_at("grub", 0, 528.0)
	_spawn_at("shellback", 0, 468.0)
	var t: Dictionary = core.get_tower(tid)
	if str(t.get("target_mode", "")) != "first":
		ck("target.default_first", false, "target_mode=%s" % str(t.get("target_mode", "")))
	else:
		ck("target.default_first", core._pick_target(t) == 0, "picked=%d" % int(core._pick_target(t)))
	var set_last: bool = bool(core.set_target_mode(tid, "last"))
	ck("target.last", set_last and core._pick_target(t) == 1, "set=%s picked=%d" % [str(set_last), int(core._pick_target(t))])
	var set_strong: bool = bool(core.set_target_mode(tid, "strong"))
	ck("target.strong", set_strong and core._pick_target(t) == 1, "set=%s picked=%d" % [str(set_strong), int(core._pick_target(t))])
	var set_nearest: bool = bool(core.set_target_mode(tid, "nearest"))
	ck("target.nearest", set_nearest and core._pick_target(t) == 0, "set=%s picked=%d" % [str(set_nearest), int(core._pick_target(t))])
	var bad_set: bool = bool(core.set_target_mode(tid, "sniper"))
	ck("target.invalid_mode", bad_set == false and str(core.last_error) == "bad_mode", "err=%s" % str(core.last_error))
	var cyc: Array = []
	core.set_target_mode(tid, "first")
	cyc.append(str(core.cycle_target_mode(tid)))
	cyc.append(str(core.cycle_target_mode(tid)))
	cyc.append(str(core.cycle_target_mode(tid)))
	cyc.append(str(core.cycle_target_mode(tid)))
	ck("target.cycle_order", cyc == ["last", "strong", "nearest", "first"], str(cyc))
	var cy_unknown: String = str(core.cycle_target_mode(999))
	ck("target.unknown_tower", cy_unknown == "" and bool(core.set_target_mode(999, "first")) == false, "cycle='%s'" % cy_unknown)
	# strong really fires at the shellback: 9 raw - 4 armour = 5
	core.set_target_mode(tid, "strong")
	t = core.get_tower(tid)
	t["cooldown"] = 0.0
	core.advance(1.0 / 60.0)
	var hp_grub: float = -1.0
	var hp_shell: float = -1.0
	for e in core.enemies:
		if str(e.get("kind", "")) == "grub":
			hp_grub = float(e["hp"])
		elif str(e.get("kind", "")) == "shellback":
			hp_shell = float(e["hp"])
	ck("target.strong_fires", near(hp_shell, 145.0, 0.01) and near(hp_grub, 40.0, 0.01) and int(core.stats.get("shots", 0)) == 1
			and float(core.get_tower(tid).get("cooldown", 0.0)) > 0.0,
			"shellback=%s grub=%s shots=%s" % [str(hp_shell), str(hp_grub), str(core.stats.get("shots", 0))])
	if _fresh():
		core.place_tower(Vector2i(8, 6), "lantern")
		_manual_combat()
		core.advance(1.0 / 60.0)
		ck("target.no_enemy_no_shot", int(core.stats.get("shots", 0)) == 0 and near(float(core.towers[0].get("cooldown", 0.0)), 0.0)
				and int(core._pick_target(core.towers[0])) == -1, "shots=%s cooldown=%s" % [str(core.stats.get("shots", 0)), str(core.towers[0].get("cooldown", 0.0))])
	if _fresh():
		core.place_tower(Vector2i(8, 6), "lantern")
		_manual_combat()
		_spawn_at("grub", 0, 200.0)   # far outside the 120 px range
		core.advance(0.2)
		ck("target.out_of_range", int(core.stats.get("shots", 0)) == 0 and near(float(core.enemies[0]["hp"]), 40.0, 0.01),
				"shots=%s hp=%s" % [str(core.stats.get("shots", 0)), str(core.enemies[0].get("hp", -1.0))])


# ================================================================= COMBAT
func _t_combat() -> void:
	# linked lanterns fire together; 40 - 2*(9*1.15) = 19.3
	if _fresh():
		core.place_tower(Vector2i(8, 6), "lantern")
		core.place_tower(Vector2i(8, 7), "lantern")
		_manual_combat()
		_spawn_at("grub", 0, 576.0)
		core.advance(1.0 / 60.0)
		var hp: float = float(core.enemies[0]["hp"]) if not core.enemies.is_empty() else -1.0
		ck("combat.linked_damage", near(hp, 40.0 - 2.0 * 9.0 * 1.15, 0.02) and int(core.stats.get("shots", 0)) == 2,
				"hp=%s shots=%s" % [str(hp), str(core.stats.get("shots", 0))])
	# cadence: 0.5 s interval -> 2 shots in 1.0 s versus a matriarch; raw 9 - armour 7 = 2
	if _fresh():
		core.place_tower(Vector2i(8, 6), "lantern")
		_manual_combat()
		_spawn_at("matriarch", 0, 576.0)
		core.advance(1.0)
		var shots: int = int(core.stats.get("shots", 0))
		var hp2: float = float(core.enemies[0]["hp"]) if not core.enemies.is_empty() else -1.0
		ck("combat.cadence_armor", shots == 2 and near(hp2, 2600.0 - 4.0, 0.05), "shots=%d hp=%s" % [shots, str(hp2)])
	# briar splash: 3 grubs, two within 43.2 px of the impact point
	if _fresh():
		var bid: int = int(core.place_tower(Vector2i(8, 6), "briar"))
		_manual_combat()
		var e1: Dictionary = _spawn_at("grub", 0, 576.0)
		var e2: Dictionary = _spawn_at("grub", 0, 556.0)
		var e3: Dictionary = _spawn_at("grub", 0, 380.0)
		core.set_target_mode(bid, "first")
		core.advance(1.0 / 60.0)
		ck("combat.briar_splash", near(float(e1.get("hp", -1.0)), 24.0, 0.01) and near(float(e2.get("hp", -1.0)), 24.0, 0.01)
				and near(float(e3.get("hp", -1.0)), 40.0, 0.01) and near(float(core.get_tower(bid).get("damage_dealt", -1.0)), 32.0, 0.01),
				"hp=%s/%s/%s dealt=%s" % [str(e1.get("hp", -1.0)), str(e2.get("hp", -1.0)), str(e3.get("hp", -1.0)), str(core.get_tower(bid).get("damage_dealt", -1.0))])
	# flat armour floor + reaping bounty
	if _fresh():
		_manual_combat()
		var sh: Dictionary = _spawn_at("shellback", 0, 400.0)
		core._damage_enemy(sh, 3.0, -1)
		var hp3: float = float(sh.get("hp", -1.0))
		core._damage_enemy(sh, 16.0, -1)
		ck("combat.armor_floor", near(hp3, 149.0, 0.001) and near(float(sh.get("hp", -1.0)), 137.0, 0.001),
				"after 3 raw: %s, after 16 raw: %s" % [str(hp3), str(sh.get("hp", -1.0))])
	if _fresh():
		_manual_combat()
		var sk: Dictionary = _spawn_at("skitter", 0, 300.0)
		var g0: int = int(core.gold)
		core._damage_enemy(sk, 100.0, -1)
		var dead: bool = bool(sk.get("dead", false))
		core._reap_dead()
		ck("combat.kill_bounty", dead and core.enemies.is_empty() and int(core.gold) == g0 + 3
				and int(core.stats.get("kills", 0)) == 1, "dead=%s gold %d -> %d kills=%s" % [str(dead), g0, int(core.gold), str(core.stats.get("kills", 0))])
	# rimecap slow
	if _fresh():
		var rid: int = int(core.place_tower(Vector2i(8, 6), "rimecap"))
		_manual_combat()
		var g: Dictionary = _spawn_at("grub", 0, 528.0)
		var s_in: float = float(core._slow_at(g["pos"]))
		var s_out: float = float(core._slow_at(Vector2(50, 50)))
		ck("combat.slow_value", near(s_in, 0.30, 0.0001) and near(s_out, 0.0, 0.0001), "in=%s out=%s" % [str(s_in), str(s_out)])
		core.advance(1.0)
		ck("combat.slow_movement", near(float(g.get("dist", -1.0)), 528.0 + 42.0 * 0.7, 0.02) and int(core.stats.get("shots", 0)) == 0,
				"dist=%s shots=%s" % [str(g.get("dist", -1.0)), str(core.stats.get("shots", 0))])
		core.gold = 500
		core.upgrade_tower(rid)
		ck("combat.slow_upgrade", near(float(core._slow_at(g["pos"])), 0.35, 0.0001), "slow=%s" % str(core._slow_at(g["pos"])))
	if _fresh():
		_manual_combat()
		var g2: Dictionary = _spawn_at("grub", 0, 528.0)
		core.advance(1.0)
		ck("combat.no_slow_baseline", near(float(g2.get("dist", -1.0)), 570.0, 0.01), "dist=%s" % str(g2.get("dist", -1.0)))
	if _fresh():
		core.place_tower(Vector2i(8, 6), "rimecap")
		core.place_tower(Vector2i(8, 7), "rimecap")
		ck("combat.slow_no_stack", near(float(core._slow_at(Vector2(408.0, 264.0))), 0.30, 0.0001),
				"slow=%s" % str(core._slow_at(Vector2(408.0, 264.0))))


# ================================================================= LEAKS / DEFEAT
func _t_leaks() -> void:
	if not _fresh():
		return
	_manual_combat()
	_spawn_at("grub", 0, core.route_length(0) - 5.0)
	core.advance(1.0)
	ck("leak.grub", core.enemies.is_empty() and int(core.integrity) == 19 and int(core.stats.get("leaks", 0)) == 1
			and int(core.stats.get("leaked_integrity", 0)) == 1, "integrity=%d leaks=%s" % [int(core.integrity), str(core.stats.get("leaks"))])
	if _fresh():
		_manual_combat()
		_spawn_at("shellback", 1, core.route_length(1) - 3.0)
		core.advance(1.0)
		ck("leak.shellback", int(core.integrity) == 18, "integrity=%d" % int(core.integrity))
	if _fresh():
		_manual_combat()
		_spawn_at("matriarch", 0, core.route_length(0) - 3.0)
		core.advance(1.0)
		ck("leak.matriarch", int(core.integrity) == 12 and str(core.state) == "playing", "integrity=%d state=%s" % [int(core.integrity), str(core.state)])
	if _fresh():
		_manual_combat()
		core.integrity = 1
		_spawn_at("shellback", 0, core.route_length(0) - 2.0)
		core.advance(1.0)
		ck("defeat.trigger", str(core.state) == "defeat" and str(core.phase) == "ended" and int(core.integrity) == 0
				and core.enemies.is_empty(), "state=%s integrity=%d enemies=%d" % [str(core.state), int(core.integrity), core.enemies.size()])
		var t_def: float = float(core.elapsed)
		core.advance(5.0)
		ck("defeat.frozen", float(core.elapsed) == t_def and int(core.place_tower(Vector2i(8, 6), "lantern")) == -1
				and bool(core.use_skill("mend")) == false, "elapsed frozen, build/skill refused")
		core.start_game()
		ck("restart.after_defeat", str(core.state) == "playing" and str(core.phase) == "prep" and int(core.gold) == 260
				and int(core.integrity) == 20 and int(core.wave_index) == 0 and core.towers.is_empty()
				and near(float(core.elapsed), 0.0) and near(float(core.prep_remaining), 10.0)
				and core.links.is_empty() and int(core.stats.get("kills", -1)) == 0
				and near(float(core.burst_cd), 0.0) and near(float(core.mend_cd), 0.0) and bool(core.paused) == false,
				"elapsed=%s prep=%s gold=%d stats.kills=%s burst_cd=%s paused=%s" % [str(core.elapsed), str(core.prep_remaining), int(core.gold), str(core.stats.get("kills")), str(core.burst_cd), str(core.paused)])


# ================================================================= SKILLS
func _t_skills() -> void:
	if not _fresh():
		return
	var b0: bool = bool(core.use_skill("burst"))
	var e0: String = str(core.last_error)
	var m0: bool = bool(core.use_skill("mend"))
	var e1: String = str(core.last_error)
	var u0: bool = bool(core.use_skill("fireball"))
	ck("skills.refusals", b0 == false and e0 == "no_targets" and near(float(core.burst_cd), 0.0)
			and m0 == false and e1 == "full_integrity" and near(float(core.mend_cd), 0.0) and u0 == false,
			"burst='%s' mend='%s'" % [e0, e1])
	if _fresh():
		core._spawn_enemy("grub", 0)
		core._spawn_enemy("grub", 1)
		core._spawn_enemy("skitter", 0)
		core._spawn_enemy("shellback", 1)
		var g0: int = int(core.gold)
		var fired: bool = bool(core.use_skill("burst"))
		var hp: Array = []
		for e in core.enemies:
			hp.append(snappedf(float(e.get("hp", -1.0)), 0.01))
		ck("skills.burst_all", fired and hp.size() == 4 and near(hp[0], 14.0, 0.001) and near(hp[1], 14.0, 0.001)
				and near(hp[2], 2.0, 0.001) and near(hp[3], 128.0, 0.001) and int(core.gold) == g0,
				"hp=%s gold %d -> %d" % [str(hp), g0, int(core.gold)])
		ck("skills.burst_cooldown", near(float(core.burst_cd), 24.0, 0.0001) and int(core.stats.get("bursts", 0)) == 1
				and bool(core.use_skill("burst")) == false and str(core.last_error) == "cooldown",
				"cd=%s bursts=%s err=%s" % [str(core.burst_cd), str(core.stats.get("bursts")), str(core.last_error)])
		core.advance(1.0)
		ck("skills.cooldown_ticks", near(float(core.burst_cd), 23.0, 0.01), "cd=%s" % str(core.burst_cd))
	if _fresh():
		_manual_combat()
		core._spawn_enemy("skitter", 0)
		if not core.enemies.is_empty():
			core.enemies[core.enemies.size() - 1]["hp"] = 10.0
		var g1: int = int(core.gold)
		var kb: bool = bool(core.use_skill("burst"))
		ck("skills.burst_kill_wave", kb and core.enemies.is_empty() and int(core.stats.get("kills", 0)) == 1
				and str(core.phase) == "prep" and int(core.wave_index) == 1 and int(core.gold) == g1 + 3 + 12
				and near(float(core.prep_remaining), 10.0, 0.01),
				"gold %d -> %d phase=%s wave=%d" % [g1, int(core.gold), str(core.phase), int(core.wave_index)])
	if not _fresh():
		return
	core.integrity = 15
	var m1: bool = bool(core.use_skill("mend"))
	var after: int = int(core.integrity)
	var cd1: float = float(core.mend_cd)
	var m2: bool = bool(core.use_skill("mend"))
	ck("skills.mend", m1 and after == 18 and near(cd1, 40.0) and m2 == false and str(core.last_error) == "cooldown",
			"integrity=%d cd=%s second=%s err=%s" % [after, str(cd1), str(m2), str(core.last_error)])
	core.integrity = 19
	core.mend_cd = 0.0
	var m3: bool = bool(core.use_skill("mend"))
	var clamp_ok: bool = m3 and int(core.integrity) == 20
	core.mend_cd = 0.0
	var m4: bool = bool(core.use_skill("mend"))
	ck("skills.mend_clamp", clamp_ok and m4 == false and str(core.last_error) == "full_integrity",
			"integrity=%d err=%s" % [int(core.integrity), str(core.last_error)])
	if _fresh():
		core.integrity = 17
		core.use_skill("mend")
		core.advance(2.0)
		ck("skills.mend_ticks_in_prep", near(float(core.mend_cd), 38.0, 0.02), "cd=%s" % str(core.mend_cd))
	core = CoreScript.new()
	ck("skills.title_refused", bool(core.use_skill("burst")) == false and bool(core.use_skill("mend")) == false
			and near(float(core.burst_cd), 0.0) and near(float(core.mend_cd), 0.0), "skills unavailable on title")


# ================================================================= FLOW
func _t_flow() -> void:
	if not _fresh():
		return
	core.prep_remaining = 3.7
	var g0: int = int(core.gold)
	var called: bool = bool(core.call_next_wave())
	ck("flow.early_call_bonus", called and str(core.phase) == "combat" and int(core.gold) == g0 + 3
			and int(core.stats.get("early_bonus", -1)) == 3 and int(core.stats.get("earned", -1)) == 3,
			"gold %d -> %d early_bonus=%s" % [g0, int(core.gold), str(core.stats.get("early_bonus"))])
	ck("flow.call_twice_refused", bool(core.call_next_wave()) == false, "second call returns false")
	# coarse vs fine stepping
	var ok_det: bool = true
	if _fresh():
		var b = CoreScript.new()
		b.start_game()
		core.advance(10.0)
		for i in range(600):
			b.advance(1.0 / 60.0)
		ok_det = str(core.phase) == str(b.phase) and int(core.wave_index) == int(b.wave_index) \
				and core.enemies.size() == b.enemies.size() and near(float(core.elapsed), float(b.elapsed), 0.0001)
		var maxdp: float = 0.0
		for i in range(mini(core.enemies.size(), b.enemies.size())):
			maxdp = maxf(maxdp, absf(float(core.enemies[i]["pos"].x) - float(b.enemies[i]["pos"].x)))
		ok_det = ok_det and maxdp < 0.01
	ck("flow.deterministic_substeps", ok_det, "advance(10.0) == 600 x advance(1/60)")
	# summary keys / score formula on a small hand-made state
	if not _fresh():
		return
	var s: Dictionary = core.summary()
	var have: bool = true
	for k in ["state", "victory", "defeat", "gold", "integrity", "max_integrity", "wave_index", "waves_cleared",
			"wave_total", "kills", "leaks", "earned", "spent", "score", "elapsed"]:
		if not s.has(k):
			have = false
	ck("flow.summary_keys", have and int(s.get("wave_total", -1)) == 10 and str(s.get("state", "")) == "playing",
			"missing keys or wrong state")
	ck("flow.score_formula", int(core.score()) == int(s.get("earned", 0)) + int(s.get("kills", 0)) * 10 + int(s.get("integrity", 0)) * 100 + int(s.get("wave_index", 0)) * 50,
			"score=%d summary=%s" % [int(core.score()), str(s.get("score"))])
	# wave-10 HP budget must dwarf wave 1 (content escalation, independent re-derivation)
	var hp1: float = 0.0
	var hp10: float = 0.0
	for g in core.waves[0]["groups"]:
		hp1 += float(g["count"]) * float(core.enemy_defs[g["kind"]]["hp"])
	for g in core.waves[9]["groups"]:
		hp10 += float(g["count"]) * float(core.enemy_defs[g["kind"]]["hp"])
	ck("flow.escalation", hp10 > hp1 * 6.0 and hp1 > 0.0, "wave1 hp %.0f, wave10 hp %.0f" % [hp1, hp10])


# ================================================================= INDEPENDENT PILOT
func _pilot_plan_step() -> void:
	if str(core.state) != "playing":
		return
	var loops: int = 0
	while _pi < PILOT_PLAN.size() and loops < 12:
		loops += 1
		var it: Dictionary = PILOT_PLAN[_pi]
		if int(core.wave_index) < int(it.get("after", 0)):
			break
		var op: String = str(it.get("do", ""))
		if op == "place":
			var cell_v: Vector2i = it["cell"]
			if int(core.tower_id_at(cell_v)) >= 0:
				_pi += 1
				continue
			if bool(core.is_buildable(cell_v)) == false:
				_pi += 1
				continue
			var kind: String = str(it["kind"])
			if not core.tower_defs.has(kind):
				_pi += 1
				continue
			var cst: int = int(core.tower_defs[kind].get("cost", 0))
			if int(core.gold) < cst:
				break
			var nid: int = int(core.place_tower(cell_v, kind))
			if nid < 0:
				break
			_pi += 1
		elif op == "upgrade":
			var tid: int = int(core.tower_id_at(it["cell"]))
			if tid < 0:
				_pi += 1
				continue
			var ucost: int = int(core.tower_upgrade_cost(tid))
			if ucost < 0:
				_pi += 1
				continue
			if int(core.gold) < ucost:
				break
			if bool(core.upgrade_tower(tid)) == false:
				break
			_pi += 1
		else:
			_pi += 1
	if str(core.phase) == "prep" and int(core.wave_index) < core.waves.size():
		var stalled: bool = true
		if _pi < PILOT_PLAN.size():
			var nx: Dictionary = PILOT_PLAN[_pi]
			if int(nx.get("after", 0)) <= int(core.wave_index):
				if str(nx["do"]) == "place":
					var cst2: int = int(core.tower_defs[str(nx["kind"])].get("cost", 0))
					stalled = int(core.gold) < cst2
				elif str(nx["do"]) == "upgrade":
					var tid2: int = int(core.tower_id_at(nx["cell"]))
					var uc2: int = int(core.tower_upgrade_cost(tid2)) if tid2 >= 0 else -1
					stalled = uc2 < 0 or int(core.gold) < uc2
		if stalled:
			core.call_next_wave()


func _pilot_react() -> void:
	if str(core.phase) != "combat":
		return
	if float(core.mend_cd) <= 0.0 and int(core.integrity) <= int(core.max_integrity) - 5:
		core.use_skill("mend")
	if float(core.burst_cd) <= 0.0:
		var n: int = 0
		var boss: bool = false
		for e in core.enemies:
			if bool(e.get("dead", false)):
				continue
			n += 1
			if str(e.get("kind", "")) == "matriarch":
				boss = true
		var threshold: int = 10 if int(core.wave_index) < 4 else 7
		if boss or n >= threshold:
			core.use_skill("burst")


func _pilot_run(dt: float, rec: Dictionary) -> Dictionary:
	core = CoreScript.new()
	core.start_game()
	_pi = 0
	var steps: int = 0
	var bad: int = 0
	var saw_boss: bool = false
	var max_links: int = 0
	while str(core.state) == "playing" and steps < 40000 and float(core.elapsed) < 640.0:
		_pilot_plan_step()
		_pilot_react()
		core.advance(dt)
		steps += 1
		if int(core.gold) < 0:
			bad |= 1
		if int(core.integrity) < 0 or int(core.integrity) > int(core.max_integrity):
			bad |= 2
		for t in core.towers:
			if int(t.get("level", 0)) < 1 or int(t.get("level", 0)) > 3:
				bad |= 4
			if (t.get("links", []) as Array).size() > 2:
				bad |= 8
		for ln in core.links:
			if (ln as Array).size() != 2 or bool(core.get_tower(int(ln[0])).is_empty()) or bool(core.get_tower(int(ln[1])).is_empty()):
				bad |= 16
		max_links = maxi(max_links, core.links.size())
		for e in core.enemies:
			if str(e.get("kind", "")) == "matriarch":
				saw_boss = true
	rec["bad"] = bad
	rec["saw_boss"] = saw_boss
	rec["max_links"] = max_links
	rec["steps"] = steps
	rec["plan_index"] = _pi
	return core.summary()


func _t_pilot() -> void:
	var rec: Dictionary = {}
	var s1: Dictionary = _pilot_run(1.0 / 30.0, rec)
	pilot_summary = s1.duplicate(true)
	ck("pilot.victory", str(s1.get("state", "")) == "victory", "state=%s wave_index=%s integrity=%s kills=%s leaks=%s elapsed=%s" % [str(s1.get("state")), str(s1.get("wave_index")), str(s1.get("integrity")), str(s1.get("kills")), str(s1.get("leaks")), str(s1.get("elapsed"))])
	ck("pilot.ten_waves", int(s1.get("waves_cleared", -1)) == 10 and int(s1.get("wave_index", -1)) == 10, "cleared=%s" % str(s1.get("waves_cleared")))
	ck("pilot.integrity_positive", int(s1.get("integrity", 0)) > 0 and int(s1.get("integrity", 0)) <= 20, "integrity=%s" % str(s1.get("integrity")))
	ck("pilot.all_crawlers_accounted", int(s1.get("kills", -1)) + int(s1.get("leaks", -1)) == 366, "kills %s + leaks %s" % [str(s1.get("kills")), str(s1.get("leaks"))])
	ck("pilot.built_and_upgraded", int(s1.get("built", 0)) >= 9 and int(s1.get("upgrades", 0)) >= 8, "built=%s upgrades=%s" % [str(s1.get("built")), str(s1.get("upgrades"))])
	ck("pilot.used_links", int(rec.get("max_links", 0)) >= 6 and int(s1.get("links", 0)) >= 4, "max_links=%s final=%s" % [str(rec.get("max_links")), str(s1.get("links"))])
	ck("pilot.used_both_arts", int(s1.get("bursts", 0)) >= 4 and int(s1.get("mends", 0)) >= 1, "bursts=%s mends=%s" % [str(s1.get("bursts")), str(s1.get("mends"))])
	ck("pilot.saw_matriarch", bool(rec.get("saw_boss", false)), "matriarch observed=%s" % str(rec.get("saw_boss")))
	ck("pilot.invariants", int(rec.get("bad", -1)) == 0, "bad bitmask=%s" % str(rec.get("bad")))
	ck("pilot.gold_conservation", int(s1.get("gold", -1)) == 260 + int(s1.get("earned", 0)) - int(s1.get("spent", 0)), "gold=%s earned=%s spent=%s" % [str(s1.get("gold")), str(s1.get("earned")), str(s1.get("spent"))])
	ck("pilot.score_formula", int(s1.get("score", 0)) == int(s1.get("earned", 0)) + int(s1.get("kills", 0)) * 10 + int(s1.get("integrity", 0)) * 100 + int(s1.get("waves_cleared", 0)) * 50 + 1000, "score=%s" % str(s1.get("score")))
	ck("pilot.duration", float(s1.get("elapsed", 0.0)) > 180.0 and float(s1.get("elapsed", 0.0)) < 640.0, "elapsed=%s" % str(s1.get("elapsed")))
	var rec2: Dictionary = {}
	var s2: Dictionary = _pilot_run(1.0 / 30.0, rec2)
	ck("pilot.reproducible", int(s2.get("score", -1)) == int(s1.get("score", -2)) and int(s2.get("kills", -1)) == int(s1.get("kills", -2))
			and int(s2.get("integrity", -1)) == int(s1.get("integrity", -2)) and near(float(s2.get("elapsed", -1.0)), float(s1.get("elapsed", -2.0)), 0.001),
			"run2 score=%s kills=%s integrity=%s elapsed=%s" % [str(s2.get("score")), str(s2.get("kills")), str(s2.get("integrity")), str(s2.get("elapsed"))])
	# restart right after the victory
	core.start_game()
	ck("pilot.restart_after_victory", str(core.state) == "playing" and str(core.phase) == "prep" and int(core.gold) == 260
			and int(core.integrity) == 20 and int(core.wave_index) == 0 and core.towers.is_empty() and core.enemies.is_empty()
			and core.links.is_empty() and near(float(core.elapsed), 0.0) and near(float(core.prep_remaining), 10.0)
			and int(core.stats.get("kills", -1)) == 0 and near(float(core.burst_cd), 0.0),
			"after victory restart: elapsed=%s prep=%s kills=%s links=%s" % [str(core.elapsed), str(core.prep_remaining), str(core.stats.get("kills")), str(core.links.size())])
	var evs_after: Array = core.drain_events()
	ck("pilot.restart_only_run_start", evs_after.size() == 1 and str(evs_after[0].get("type", "")) == "run_start", "events=%d" % evs_after.size())


func _t_idle() -> void:
	core = CoreScript.new()
	core.start_game()
	var steps: int = 0
	while str(core.state) == "playing" and steps < 30000:
		core.advance(1.0 / 30.0)
		steps += 1
	idle_summary = core.summary()
	ck("idle.loses", str(core.state) == "defeat" and int(core.integrity) == 0, "state=%s integrity=%s" % [str(core.state), str(core.integrity)])
	ck("idle.leaks_20", int(core.stats.get("leaks", -1)) == 20 and int(core.stats.get("kills", -1)) == 0, "leaks=%s kills=%s" % [str(core.stats.get("leaks")), str(core.stats.get("kills"))])
	ck("idle.wave2", int(core.wave_index) == 1 and float(core.elapsed) > 60.0 and float(core.elapsed) < 130.0, "wave_index=%s elapsed=%s" % [str(core.wave_index), str(core.elapsed)])
	ck("idle.gold_reward", int(core.gold) == 272, "gold=%s" % str(core.gold))
	ck("idle.summary", bool(idle_summary.get("defeat", false)) and int(idle_summary.get("score", 0)) > 0, "score=%s" % str(idle_summary.get("score")))
