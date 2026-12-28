extends SceneTree
## GILLWARDEN (order 14981) - headless acceptance tests for the rules core.
## Run:  godot --headless --path reference --script "$PWD/tests/test_core.gd"
## Prints TAP (ok / not ok) and exits non-zero when anything fails.

const Core = preload("res://scripts/core.gd")
const Pilot = preload("res://scripts/autopilot.gd")
const ROUTE_A_LEN_CELLS := 32

var passed: int = 0
var failed: int = 0


func check(cond: bool, name: String, detail: String = "") -> void:
	if cond:
		passed += 1
		print("ok %d - %s" % [passed + failed, name])
	else:
		failed += 1
		print("not ok %d - %s%s" % [passed + failed, name, (" [" + detail + "]") if detail != "" else ""])


func near(a: float, b: float, eps: float = 0.0001) -> bool:
	return absf(a - b) <= eps


func _fresh() -> RefCounted:
	var c = Core.new()
	c.start_game()
	return c


func _manual_combat(c: RefCounted) -> void:
	c.phase = "combat"
	c.wave_time = 0.0
	c.wave_queue = []
	c.prep_remaining = 0.0


func _spawn_at(c: RefCounted, kind: String, route: int, dist: float) -> Dictionary:
	c._spawn_enemy(kind, route)
	var e: Dictionary = c.enemies[c.enemies.size() - 1]
	e["dist"] = dist
	e["pos"] = c._sample_route(route, dist)
	return e


func _find_enemy(c: RefCounted, id: int) -> Dictionary:
	for e in c.enemies:
		if int(e["id"]) == id:
			return e
	return {}


func _run_idle(c: RefCounted, dt: float = 1.0 / 30.0) -> int:
	var steps: int = 0
	while str(c.state) == "playing" and steps < 30000:
		c.advance(dt)
		steps += 1
	return steps


func _init() -> void:
	_test_content()
	_test_map_and_routes()
	_test_lifecycle()
	_test_build_rules()
	_test_links()
	_test_mycore_and_upgrades()
	_test_targeting()
	_test_firing_splash_and_armor()
	_test_slow_and_leaks()
	_test_defeat_and_restart()
	_test_skills()
	_test_determinism()
	_test_full_runs()
	print("# pass %d / # fail %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


# ------------------------------------------------------------------ content
func _test_content() -> void:
	var c = Core.new()
	check(c.state == "title" and c.phase == "idle", "new core boots into title/idle")
	check(c.waves.size() == 10, "content has ten waves")
	check(c.tower_order.size() == 4 and c.tower_defs.size() == 4, "four tower kinds are defined")
	check(c.enemy_order.size() == 4 and c.enemy_defs.size() == 4, "four enemy kinds are defined")
	check(c.tower_order == ["lantern", "briar", "rimecap", "mycore"], "tower order is lantern/briar/rimecap/mycore")
	check(c.enemy_order == ["grub", "skitter", "shellback", "matriarch"], "enemy order is grub/skitter/shellback/matriarch")
	check(int(c.economy_cfg["starting_gold"]) == 260 and int(c.economy_cfg["starting_integrity"]) == 20, "starting gold 260 / integrity 20")
	check(near(float(c.economy_cfg["prep_time"]), 10.0) and near(float(c.economy_cfg["sell_refund"]), 0.7), "prep 10 s / sell refund 70%")
	check(int(c.link_cfg["max_links"]) == 2 and int(c.link_cfg["range"]) == 2, "links: max 2 per tower, range 2 cells")
	check(near(float(c.link_cfg["base_damage_bonus"]), 0.15), "base link bonus +15% damage")
	check(near(float(c.link_cfg["mycore_damage_per_level"]), 0.2) and near(float(c.link_cfg["mycore_rate_per_level"]), 0.08), "Mycore link bonus +20% dmg / +8% rate per level")
	check(int(c.balance_cfg["max_level"]) == 3 and near(float(c.balance_cfg["damage_mult_per_level"]), 1.5), "three levels, x1.5 damage per level")
	check(c.skills_cfg.has("burst") and c.skills_cfg.has("mend"), "two vein arts: burst + mend")
	check(c.tower_defs["lantern"]["role"] == "attack" and c.tower_defs["rimecap"]["role"] == "slow" and c.tower_defs["mycore"]["role"] == "support", "tower roles attack/slow/support")
	check(c.tower_defs["lantern"]["interval"] == 0.5 and c.tower_defs["briar"]["splash"] == 0.9, "lantern 0.5s interval, briar splash 0.9 cells")
	check(c.enemy_defs["shellback"]["armor"] == 4.0 and c.enemy_defs["matriarch"]["leak"] == 8, "shellback armour 4, matriarch leak 8")
	# wave sanity
	var valid_routes: Array = [0, 1]
	var total_enemies: int = 0
	var ok_groups: bool = true
	for w in c.waves:
		if not w.has("groups") or (w["groups"] as Array).is_empty():
			ok_groups = false
		for g in w["groups"]:
			if not c.enemy_defs.has(g["kind"]) or not valid_routes.has(int(g["route"])) or int(g["count"]) <= 0:
				ok_groups = false
			total_enemies += int(g["count"])
	check(ok_groups, "every wave group names a valid enemy and route with count > 0")
	check(total_enemies == 366, "ten waves schedule 366 crawlers in total", "got %d" % total_enemies)
	check(c.waves[8]["label"] == "The Matriarch" and c.waves[9]["label"] == "Heart of the Vein", "final two waves are named")
	check(c.waves[0]["groups"][0]["kind"] == "grub" and c.waves[9]["groups"][1]["kind"] == "matriarch", "wave 1 opens with grubs, wave 10 has two Matriarchs")
	# upgrade costs
	check(c.upgrade_cost("lantern", 1) == 45 and c.upgrade_cost("lantern", 2) == 65 and c.upgrade_cost("lantern", 3) == -1, "lantern upgrades cost 45 / 65 / none")
	check(c.upgrade_cost("briar", 1) == 68 and c.upgrade_cost("mycore", 1) == 86, "briar 67.5 rounds to 68, mycore 85.5 rounds to 86")


# ------------------------------------------------------------------ map
func _test_map_and_routes() -> void:
	var c = Core.new()
	check(c.cols == 20 and c.rows == 15 and near(c.cell, 48.0), "map is 20x15 cells of 48 px")
	check(c.is_buildable(Vector2i(8, 6)), "cell (8,6) is buildable soil")
	check(not c.is_buildable(Vector2i(8, 5)), "cell (8,5) is tunnel and cannot hold a tower")
	check(not c.is_buildable(Vector2i(3, 4)), "vertical tunnel cell (3,4) is blocked for building")
	check(not c.is_buildable(Vector2i(1, 1)), "decorative rock (1,1) is blocked")
	check(not c.is_buildable(Vector2i(-1, 0)) and not c.is_buildable(Vector2i(20, 14)), "out-of-bounds cells are not buildable")
	check(c.path_cells().has(Vector2i(13, 7)) and c.path_cells().has(Vector2i(12, 7)), "both routes share the merged exit tunnel at row 7")
	var pa: PackedVector2Array = c.route_points(0)
	var pb: PackedVector2Array = c.route_points(1)
	check(pa.size() == 8 and pb.size() == 8, "both routes have 8 waypoints")
	check(near(pa[0].y, 120.0) and near(pb[0].y, 552.0), "gallery A enters at y=120, gallery B at y=552")
	check(pa[0].x < 0.0 and pa[pa.size() - 1].x > 960.0, "routes start left of the board and end right of the board")
	check(pa[pa.size() - 1] == pb[pb.size() - 1], "both galleries terminate at the same Vein Heart exit")
	check(c.route_length(0) > 1400.0 and c.route_length(1) > 1400.0, "both routes are longer than 1400 px")
	check(pa[1] != pb[1], "the galleries are distinct paths")
	check(c._sample_route(0, 0.0) == pa[0] and c._sample_route(0, c.route_length(0)) == pa[pa.size() - 1], "route sampler hits both ends")
	var mid: Vector2 = c._sample_route(0, 336.0)
	check(mid.is_equal_approx(Vector2(168.0, 264.0)), "route A at 336 px is the cell (3,5) centre", str(mid))
	check(c.cell_for_position(Vector2(400, 300)) == Vector2i(8, 6), "pixel to cell conversion works")
	var buildable: int = 0
	for y in range(15):
		for x in range(20):
			if c.is_buildable(Vector2i(x, y)):
				buildable += 1
	check(buildable == 300 - c.path_cells().size() - c.blocked_cells().size(), "buildable count = 300 - path cells - blocked cells", str(buildable))
	check(c.blocked_cells().size() == 16, "16 decorative rock cells")


# ------------------------------------------------------------------ lifecycle
func _test_lifecycle() -> void:
	var c = Core.new()
	check(int(c.place_tower(Vector2i(8, 6), "lantern")) == -1 and c.last_error == "not_playing", "place_tower refused on title screen")
	c.advance(1.0)
	check(c.elapsed == 0.0, "advance does nothing on title screen")
	c.start_game()
	check(c.state == "playing" and c.phase == "prep" and near(c.prep_remaining, 10.0), "start_game enters prep with 10 s on the clock")
	check(c.gold == 260 and c.integrity == 20 and c.towers.is_empty() and c.enemies.is_empty(), "fresh run has 260 gold, 20 integrity, empty board")
	c.advance(1.0)
	check(near(c.prep_remaining, 9.0, 0.002) and near(c.elapsed, 1.0, 0.002), "advance(1) ticks prep and elapsed by 1 s")
	c.advance(9.0)
	check(c.phase == "combat" and c.wave_index == 0 and near(c.wave_time, 0.0, 0.002), "prep expiry starts wave 1 automatically")
	check(c.wave_queue.size() == 13, "wave 1 queues 13 grubs", str(c.wave_queue.size()))
	c.advance(1.0 / 30.0)
	check(c.enemies.size() == 1, "the first crawler spawns at t=0 of wave 1")
	c.advance(12.0)
	check(c.wave_queue.is_empty() and c.enemies.size() == 13, "all 13 wave-1 crawlers have spawned after 12 s", str(c.enemies.size()))
	check(int(c.call_next_wave()) == 0 and c.phase == "combat", "call_next_wave is refused during combat")
	# call next wave bonus
	var c2 = _fresh()
	c2.prep_remaining = 3.7
	var before: int = c2.gold
	check(c2.call_next_wave() and c2.phase == "combat", "call_next_wave starts the wave during prep")
	check(c2.gold == before + 3, "early-call bonus is floor(3.7) = +3 gold", str(c2.gold - before))
	check(c2.stats["early_bonus"] == 3 and c2.stats["earned"] == 3, "early-call bonus is recorded in stats")
	# pause
	var c3 = _fresh()
	c3.advance(1.0)
	check(c3.toggle_pause() == true and c3.paused, "toggle_pause pauses")
	var e0: float = c3.elapsed
	var p0: float = c3.prep_remaining
	c3.advance(5.0)
	check(c3.elapsed == e0 and c3.prep_remaining == p0, "advance is ignored while paused")
	check(c3.toggle_pause() == false and not c3.paused, "toggle_pause resumes")
	c3.advance(0.5)
	check(c3.elapsed > e0, "advance resumes after unpause")
	c3.set_paused(true)
	check(c3.paused, "set_paused(true) works")
	# events drain
	var c4 = _fresh()
	var evs: Array = c4.drain_events()
	check(evs.size() == 1 and evs[0]["type"] == "run_start", "start_game emits a run_start event")
	check(c4.drain_events().is_empty(), "drain_events clears the queue")


# ------------------------------------------------------------------ building
func _test_build_rules() -> void:
	var c = _fresh()
	var t1: int = c.place_tower(Vector2i(8, 6), "lantern")
	check(t1 == 1 and c.gold == 210, "placing a lantern costs 50 and returns id 1")
	check(c.towers.size() == 1 and c.towers[0]["level"] == 1 and c.towers[0]["kind"] == "lantern", "tower record stores kind/level")
	check(c.place_tower(Vector2i(8, 6), "lantern") == -1 and c.last_error == "occupied", "occupied cells are refused")
	check(c.place_tower(Vector2i(8, 5), "lantern") == -1 and c.last_error == "on_route", "tunnel cells are refused with on_route")
	check(c.place_tower(Vector2i(1, 1), "lantern") == -1 and c.last_error == "blocked", "rock cells are refused with blocked")
	check(c.place_tower(Vector2i(30, 2), "lantern") == -1 and c.last_error == "out_of_bounds", "outside cells are refused with out_of_bounds")
	check(c.place_tower(Vector2i(9, 6), "dragon") == -1 and c.last_error == "unknown_kind", "unknown tower kinds are refused")
	check(c.gold == 210, "failed placements never change gold")
	check(c.is_buildable(Vector2i(8, 6)) == false and c.is_buildable(Vector2i(9, 6)) == true, "is_buildable reflects occupied cells")
	check(c.tower_id_at(Vector2i(8, 6)) == 1 and c.tower_id_at(Vector2i(9, 6)) == -1, "tower_id_at finds towers")
	# gold refusal
	var c2 = _fresh()
	c2.gold = 10
	check(c2.place_tower(Vector2i(8, 6), "lantern") == -1 and c2.last_error == "gold" and c2.gold == 10, "insufficient gold refused without spending")
	# sell + refund, including invested upgrade
	var c3 = _fresh()
	var a: int = c3.place_tower(Vector2i(8, 6), "lantern")
	check(c3.upgrade_tower(a), "first upgrade succeeds")
	check(c3.gold == 260 - 50 - 45 and c3.towers[0]["level"] == 2, "upgrade deducts 45 and raises level to 2")
	var refund: int = c3.sell_tower(a)
	check(refund == 66 and c3.gold == 260 - 50 - 45 + 66, "selling a lvl-2 lantern refunds floor(95*0.7)=66", str(refund))
	check(c3.towers.is_empty() and c3.links.is_empty(), "selling removes the tower and its links")
	check(c3.sell_tower(999) == -1 and c3.last_error == "no_such_tower", "selling an unknown tower returns -1")
	check(c3.stats["sold"] == 1 and c3.stats["refunded"] == 66 and c3.stats["spent"] == 95, "sell/refund/spend are recorded in stats")
	# upgrade limits + gold gate
	var c4 = _fresh()
	var b: int = c4.place_tower(Vector2i(8, 6), "lantern")
	check(c4.upgrade_tower(b) and c4.upgrade_tower(b), "two upgrades bring a tower to max level 3")
	check(not c4.upgrade_tower(b) and c4.last_error == "max_level", "a third upgrade is refused with max_level")
	check(c4.gold == 260 - 50 - 45 - 65, "upgrade costs sum to 50+45+65=160", str(c4.gold))
	c4.gold = 0
	check(not c4.upgrade_tower(b), "upgrade with zero gold fails")
	var c5 = _fresh()
	var d: int = c5.place_tower(Vector2i(8, 6), "lantern")
	c5.gold = 0
	check(not c5.upgrade_tower(d) and c5.last_error == "gold", "upgrade with insufficient gold reports gold")
	check(c5.towers[0]["level"] == 1, "failed upgrade leaves the level untouched")
	check(c5.tower_upgrade_cost(999) == -1, "tower_upgrade_cost of unknown id is -1")


# ------------------------------------------------------------------ links (the hook)
func _test_links() -> void:
	var c = _fresh()
	var t1: int = c.place_tower(Vector2i(8, 6), "lantern")
	check(c.links.is_empty() and near(float(c.get_tower(t1)["eff"]["damage_mult"]), 1.0), "a lone tower has no links and x1.00 damage")
	var t2: int = c.place_tower(Vector2i(7, 6), "lantern")
	check(c.links.size() == 1 and c.get_tower(t1)["links"] == [t2] and c.get_tower(t2)["links"] == [t1], "two towers one cell apart link both ways")
	check(near(float(c.get_tower(t1)["eff"]["damage_mult"]), 1.15), "a single link gives x1.15 damage")
	var t3: int = c.place_tower(Vector2i(9, 6), "briar")
	check(c.links.size() == 3 and c.get_tower(t1)["links"].size() == 2, "a third tower one cell from #1 closes a fully linked triangle (3 links)", str(c.links))
	check(near(float(c.get_tower(t2)["eff"]["damage_mult"]), 1.30), "the middle tower has two links -> x1.30 damage")
	check(near(float(c.get_tower(t3)["eff"]["damage_mult"]), 1.30), "the new briar links to both lanterns -> x1.30")
	var t4: int = c.place_tower(Vector2i(8, 7), "rimecap")
	# recomputing greedily with #4 present: (1,2) e48, (1,3) e48, (1,4) e48 (skipped: #1 full),
	# then (2,4) e67.9 and (3,4) e67.9 -> (2,3) is dropped because #2/#3 are now full.
	check(c.links.size() == 4 and c.get_tower(t4)["links"] == [t2, t3], "a fourth neighbour recomputes the greedy graph to 4 links; the newest rimecap gets two partners", str(c.links))
	check(c.get_tower(t1)["links"].size() == 2 and c.get_tower(t2)["links"].size() == 2 and c.get_tower(t3)["links"].size() == 2 and c.get_tower(t4)["links"].size() == 2, "every tower in the 2x2 block is saturated at exactly 2 links")
	check(c.get_tower(t1)["links"].has(t2) and c.get_tower(t2)["links"].has(t1), "link partners are symmetric and deterministic")
	c.gold += 200  # the 2x2 block spent 235 of the 260 starting gold
	var t5: int = c.place_tower(Vector2i(14, 8), "lantern")
	check(c.links.size() == 4 and c.get_tower(t5)["links"].is_empty(), "a tower far away creates no link")
	check(near(float(c.get_tower(t5)["eff"]["damage_mult"]), 1.0), "an unlinked tower keeps x1.00 damage")
	var refund: int = c.sell_tower(t2)
	check(refund == 35, "selling a base lantern refunds 35")
	check(c.links.size() == 3 and c.get_tower(t1)["links"] == [t3, t4] and c.get_tower(t3)["links"] == [t1, t4] and c.get_tower(t4)["links"] == [t1, t3], "links are rebuilt after a sale as a new triangle (1-3, 1-4, 3-4)", str(c.links))
	var any_bad: bool = false
	for ln in c.links:
		if int(ln[0]) == t2 or int(ln[1]) == t2:
			any_bad = true
	check(not any_bad, "sold tower ids never remain in links")
	check(c.get_tower(t4)["links"].size() == 2 and near(float(c.get_tower(t1)["eff"]["damage_mult"]), 1.30) and near(float(c.get_tower(t3)["eff"]["damage_mult"]), 1.30), "after the sale each linked pair grants +15% again (two links -> x1.30)")
	# diagonal / chebyshev check (cells (6,6) and (8,7) are free soil, distance (2,1))
	var c2 = _fresh()
	var diag_a: int = c2.place_tower(Vector2i(6, 6), "lantern")
	var diag: int = c2.place_tower(Vector2i(8, 7), "lantern")
	check(diag_a >= 0 and diag >= 0 and c2.links.size() == 1, "offset (2,1) is within Chebyshev range 2 and links")
	check(c2.get_tower(diag)["links"].size() == 1, "the offset partner is linked")
	var c3 = _fresh()
	c3.place_tower(Vector2i(6, 6), "lantern")
	c3.place_tower(Vector2i(9, 6), "lantern")
	check(c3.links.is_empty(), "distance 3 does not link")
	# links survive upgrades and level-ups do not change topology
	var c4 = _fresh()
	var l1: int = c4.place_tower(Vector2i(8, 6), "lantern")
	c4.place_tower(Vector2i(8, 7), "lantern")
	c4.upgrade_tower(l1)
	check(c4.links.size() == 1 and near(float(c4.get_tower(l1)["eff"]["damage_mult"]), 1.15), "upgrading keeps the link topology and bonus")
	check(near(float(c4.get_tower(l1)["eff"]["damage"]), 13.5), "lvl-2 lantern base damage is 9*1.5=13.5")
	check(near(float(c4.get_tower(l1)["eff"]["range_px"]), 132.0) and near(float(c4.get_tower(l1)["eff"]["interval"]), 0.45), "lvl-2 lantern range 2.75 cells and interval 0.45 s")


func _test_mycore_and_upgrades() -> void:
	var c = _fresh()
	var m: int = c.place_tower(Vector2i(8, 6), "mycore")
	check(m == 1 and c.gold == 165, "Mycore costs 95")
	check(c.get_tower(m)["eff"]["role"] == "support", "Mycore eff role is support")
	var l: int = c.place_tower(Vector2i(8, 7), "lantern")
	check(c.links.size() == 1 and c.links[0].has(m) and c.links[0].has(l), "Mycore links to an adjacent lantern")
	var eff: Dictionary = c.get_tower(l)["eff"]
	check(near(float(eff["damage_mult"]), 1.35), "linked lvl-1 Mycore gives 1 + .15 + .20 = x1.35 damage", str(eff["damage_mult"]))
	check(near(float(eff["rate_mult"]), 1.08), "linked lvl-1 Mycore gives x1.08 fire rate", str(eff["rate_mult"]))
	check(near(float(c.get_tower(m)["eff"]["damage_mult"]), 1.15), "Mycore also receives the generic +15% link bonus (unused, no attack)")
	check(c.upgrade_cost("mycore", 1) == 86 and c.upgrade_tower(m), "Mycore lvl-1 -> 2 costs 86")
	eff = c.get_tower(l)["eff"]
	check(near(float(eff["damage_mult"]), 1.55) and near(float(eff["rate_mult"]), 1.16), "lvl-2 Mycore boost becomes +40% dmg / +16% rate")
	check(c.gold == 260 - 95 - 50 - 86, "gold tracks Mycore + lantern + upgrade")
	check(c.upgrade_cost("mycore", 2) == 124, "Mycore lvl-2 -> 3 costs 124")
	c.gold = 500
	check(c.upgrade_tower(m), "Mycore reaches level 3 with enough gold")
	eff = c.get_tower(l)["eff"]
	check(near(float(eff["damage_mult"]), 1.75) and near(float(eff["rate_mult"]), 1.24), "lvl-3 Mycore boost is +60% dmg / +24% rate")
	# a second mycore only helps its own linked partners
	var c2 = _fresh()
	c2.gold = 1000
	c2.place_tower(Vector2i(8, 6), "mycore")
	c2.place_tower(Vector2i(8, 7), "lantern")
	c2.place_tower(Vector2i(13, 12), "mycore")
	var far: int = c2.place_tower(Vector2i(14, 12), "lantern")
	check(c2.links.size() == 2 and c2.get_tower(far)["links"].size() == 1, "second Mycore links only within its own range")
	check(near(float(c2.get_tower(far)["eff"]["damage_mult"]), 1.35), "far lantern gets mycore boost only from its own linked Mycore")
	# rimecap upgrades
	var c3 = _fresh()
	var r: int = c3.place_tower(Vector2i(8, 6), "rimecap")
	check(near(float(c3.get_tower(r)["eff"]["slow"]), 0.30), "rimecap lvl 1 slows 30%")
	check(c3.upgrade_tower(r), "rimecap upgrades")
	check(near(float(c3.get_tower(r)["eff"]["slow"]), 0.35) and near(float(c3.get_tower(r)["eff"]["range_px"]), (2.1 + 0.25) * 48.0), "rimecap lvl 2 slows 35% with +0.25 cell range")
	check(near(float(c3.get_tower(r)["eff"]["interval"]), 0.0), "rimecap has no attack interval")


# ------------------------------------------------------------------ targeting
func _test_targeting() -> void:
	var c = _fresh()
	var tid: int = c.place_tower(Vector2i(8, 6), "lantern")
	_manual_combat(c)
	_spawn_at(c, "grub", 0, 528.0)
	_spawn_at(c, "shellback", 0, 468.0)
	var t: Dictionary = c.get_tower(tid)
	check(c._pick_target(t) == 0, "FIRST targets the crawler furthest along the route")
	check(c.set_target_mode(tid, "last"), "set_target_mode accepts last")
	check(c._pick_target(t) == 1, "LAST targets the crawler nearest the entrance")
	check(c.set_target_mode(tid, "strong"), "set_target_mode accepts strong")
	check(c._pick_target(t) == 1, "STRONG targets the highest max-HP crawler (shellback)")
	check(c.set_target_mode(tid, "nearest"), "set_target_mode accepts nearest")
	check(c._pick_target(t) == 0, "NEAREST targets the crawler closest to the tower")
	check(not c.set_target_mode(tid, "sniper") and c.last_error == "bad_mode", "invalid target mode is refused")
	check(c.set_target_mode(tid, "first") and c.cycle_target_mode(tid) == "last", "cycle_target_mode goes first -> last")
	check(c.cycle_target_mode(tid) == "strong" and c.cycle_target_mode(tid) == "nearest" and c.cycle_target_mode(tid) == "first", "cycle order last -> strong -> nearest -> first")
	check(c.cycle_target_mode(999) == "" and c.last_error == "no_such_tower", "cycle on unknown tower returns empty")
	check(c.set_target_mode(999, "first") == false, "set_target_mode on unknown tower fails")
	# strong mode really fires at the shellback and armour is applied (9 - 4 = 5)
	c.set_target_mode(tid, "strong")
	t["cooldown"] = 0.0
	c.advance(1.0 / 60.0)
	var g: Dictionary = _find_enemy(c, int(c.enemies[0]["id"]))
	var s: Dictionary = _find_enemy(c, int(c.enemies[1]["id"]))
	check(near(float(s["hp"]), 145.0, 0.01) and near(float(g["hp"]), 40.0, 0.01), "STRONG shot hits shellback for 9-4=5 and leaves the grub untouched", "shellback %s grub %s" % [str(s.get("hp")), str(g.get("hp"))])
	check(int(c.stats["shots"]) == 1 and float(c.towers[0]["cooldown"]) > 0.0, "a shot increments shots and starts the cooldown")
	check(c._pick_target(c.get_tower(tid)) >= 0, "targeting helper returns an index while enemies are in range")
	# empty field -> no target, cooldown stays zero
	var c2 = _fresh()
	var tid2: int = c2.place_tower(Vector2i(8, 6), "lantern")
	_manual_combat(c2)
	c2.advance(1.0 / 60.0)
	check(c2.stats["shots"] == 0 and float(c2.towers[0]["cooldown"]) == 0.0, "no enemies in range -> no shot and cooldown stays 0")
	check(c2._pick_target(c2.get_tower(tid2)) == -1, "no target returns -1")


# ------------------------------------------------------------------ firing, splash, armour
func _test_firing_splash_and_armor() -> void:
	# single target + link bonus
	var c = _fresh()
	c.place_tower(Vector2i(8, 6), "lantern")
	c.place_tower(Vector2i(8, 7), "lantern")
	_manual_combat(c)
	_spawn_at(c, "grub", 0, 576.0)
	c.advance(1.0 / 60.0)
	# only tower #1 covers (8,5) at 48 px; both towers are in range of pos (408,264)? tower (8,7) centre (408,360) is 96 px away < 120.
	var hp_sum: float = 0.0
	for e in c.enemies:
		hp_sum += float(e["hp"])
	# tower1 raw 9*1.15=10.35 ; tower2 raw 10.35 ; grub hp 40 - 20.7 = 19.3
	check(near(hp_sum, 40.0 - 9.0 * 1.15 * 2.0, 0.02), "both linked lanterns fire: 40 - 2*(9*1.15) = 19.3 hp left", str(hp_sum))
	# splash
	var cs = _fresh()
	var b: int = cs.place_tower(Vector2i(8, 6), "briar")
	_manual_combat(cs)
	var e1: Dictionary = _spawn_at(cs, "grub", 0, 576.0)
	var e2: Dictionary = _spawn_at(cs, "grub", 0, 556.0)
	var e3: Dictionary = _spawn_at(cs, "grub", 0, 380.0)
	cs.set_target_mode(b, "first")
	cs.advance(1.0 / 60.0)
	check(near(float(e1["hp"]), 24.0, 0.01) and near(float(e2["hp"]), 24.0, 0.01), "briar splash hits both grubs within 43.2 px for 16 damage each", "%s / %s" % [str(e1["hp"]), str(e2["hp"])])
	check(near(float(e3["hp"]), 40.0, 0.01), "a grub 196 px away is outside the 0.9-cell splash")
	check(near(float(cs.get_tower(b)["damage_dealt"]), 32.0, 0.01), "briar damage_dealt counts both splash hits")
	# armour floor
	var ca = _fresh()
	_manual_combat(ca)
	var sh: Dictionary = _spawn_at(ca, "shellback", 0, 400.0)
	ca._damage_enemy(sh, 3.0, -1)
	check(near(float(sh["hp"]), 149.0, 0.001), "flat armour 4 reduces 3 raw damage to the minimum 1")
	ca._damage_enemy(sh, 16.0, -1)
	check(near(float(sh["hp"]), 137.0, 0.001), "16 raw damage vs 4 armour deals 12")
	# no friendly-fire of skills: bypassed here; kill + bounty via _reap_dead
	var ck = _fresh()
	_manual_combat(ck)
	var sk: Dictionary = _spawn_at(ck, "skitter", 0, 300.0)
	var g0: int = ck.gold
	ck._damage_enemy(sk, 100.0, -1)
	check(bool(sk["dead"]), "lethal damage marks the crawler dead")
	ck._reap_dead()
	check(ck.enemies.is_empty() and ck.gold == g0 + 3 and ck.stats["kills"] == 1, "reaping a dead skitter pays its 3 gold bounty")
	# shots only in range: put one enemy out of range
	var cr = _fresh()
	cr.place_tower(Vector2i(8, 6), "lantern")
	_manual_combat(cr)
	_spawn_at(cr, "grub", 0, 200.0)   # far from the tower
	cr.advance(0.2)
	check(cr.stats["shots"] == 0 and near(float(cr.enemies[0]["hp"]), 40.0), "enemies outside the range circle are not shot")
	# firing cadence: 0.5 s interval -> exactly 2 shots in 1.0 s when target stays in range
	var cf = _fresh()
	cf.place_tower(Vector2i(8, 6), "lantern")
	_manual_combat(cf)
	_spawn_at(cf, "matriarch", 0, 576.0)   # 2600 hp, will survive 1 s
	cf.advance(1.0)
	var shots: int = int(cf.stats["shots"])
	check(shots == 2, "a 0.5 s lantern fires exactly twice in 1.0 s", str(shots))
	check(near(float(cf.enemies[0]["hp"]), 2600.0 - 2.0 * (9.0 - 7.0), 0.05), "each lantern shot vs matriarch armour 7 deals 2 (min raw-armour)", str(cf.enemies[0]["hp"]))


# ------------------------------------------------------------------ slow + leaks
func _test_slow_and_leaks() -> void:
	# no slow baseline
	var c0 = _fresh()
	_manual_combat(c0)
	var g0: Dictionary = _spawn_at(c0, "grub", 0, 528.0)
	c0.advance(1.0)
	check(near(float(g0["dist"]), 570.0, 0.01), "a grub walks 42 px in 1 s without slow", str(g0["dist"]))
	# rimecap slow
	var c = _fresh()
	var r: int = c.place_tower(Vector2i(8, 6), "rimecap")
	_manual_combat(c)
	var g: Dictionary = _spawn_at(c, "grub", 0, 528.0)
	check(near(c._slow_at(g["pos"]), 0.30, 0.0001), "_slow_at is 0.30 inside a lvl-1 rimecap aura")
	check(near(c._slow_at(Vector2(50, 50)), 0.0), "_slow_at is 0 outside every aura")
	c.advance(1.0)
	check(near(float(g["dist"]), 528.0 + 42.0 * 0.7, 0.02), "slowed grub advances 42*0.7=29.4 px in 1 s", str(g["dist"]))
	check(near(float(g["slow"]), 0.30, 0.0001), "enemy records its current slow fraction")
	check(int(c.stats["shots"]) == 0, "a rimecap never fires")
	c.upgrade_tower(r)
	check(near(c._slow_at(g["pos"]), 0.35, 0.0001), "lvl-2 rimecap slow becomes 0.35")
	# two rimecaps do not stack additively (take the strongest)
	var c2 = _fresh()
	c2.place_tower(Vector2i(8, 6), "rimecap")
	c2.place_tower(Vector2i(8, 7), "rimecap")
	check(near(c2._slow_at(Vector2(408.0, 264.0)), 0.30, 0.0001), "overlapping rimecap auras take the strongest slow, not the sum")
	# leaks
	var c3 = _fresh()
	_manual_combat(c3)
	var gr: Dictionary = _spawn_at(c3, "grub", 0, c3.route_length(0) - 5.0)
	c3.advance(1.0)
	check(c3.enemies.is_empty() and c3.integrity == 19 and c3.stats["leaks"] == 1, "a leaked grub costs 1 integrity and is removed")
	check(c3.stats["leaked_integrity"] == 1, "leaked integrity is tracked")
	var c4 = _fresh()
	_manual_combat(c4)
	_spawn_at(c4, "shellback", 1, c4.route_length(1) - 3.0)
	c4.advance(1.0)
	check(c4.integrity == 18, "a leaked shellback costs 2 integrity")
	var c5 = _fresh()
	_manual_combat(c5)
	_spawn_at(c5, "matriarch", 0, c5.route_length(0) - 3.0)
	c5.advance(1.0)
	check(c5.integrity == 12 and c5.state == "playing", "a leaked matriarch costs 8 integrity (20 -> 12)")
	var c6 = _fresh()
	_manual_combat(c6)
	_spawn_at(c6, "skitter", 0, c6.route_length(0) - 2.0)
	c6.advance(0.5)
	check(c6.integrity == 19, "a leaked skitter costs 1 integrity")


# ------------------------------------------------------------------ defeat + restart
func _test_defeat_and_restart() -> void:
	var c = _fresh()
	_manual_combat(c)
	c.integrity = 1
	_spawn_at(c, "shellback", 0, c.route_length(0) - 2.0)
	c.advance(1.0)
	check(c.state == "defeat" and c.phase == "ended" and c.integrity == 0, "losing the last integrity point enters defeat")
	check(c.enemies.is_empty() and c.wave_queue.is_empty(), "defeat clears the field and the spawn queue")
	var t_def: float = c.elapsed
	c.advance(5.0)
	check(c.elapsed == t_def, "advance is frozen after defeat")
	check(c.place_tower(Vector2i(8, 6), "lantern") == -1 and c.last_error == "not_playing", "no building after defeat")
	check(c.use_skill("mend") == false, "no skills after defeat")
	check(c.summary()["defeat"] == true and c.summary()["victory"] == false, "summary reports defeat")
	c.start_game()
	check(c.state == "playing" and c.phase == "prep" and c.integrity == 20 and c.gold == 260 and c.towers.is_empty() and c.enemies.is_empty(), "start_game after defeat is a clean restart")
	check(c.elapsed == 0.0 and c.wave_index == 0 and near(c.prep_remaining, 10.0) and c.stats["kills"] == 0, "restart resets clock, wave, prep timer and stats")
	check(c.burst_cd == 0.0 and c.mend_cd == 0.0 and c.paused == false, "restart resets cooldowns and unpauses")
	check(c.links.is_empty() and int(c.toggle_pause()) == 1, "pause toggles after restart")
	c.set_paused(false)
	# idle defeat (no towers, no skills)
	var idle = _fresh()
	_run_idle(idle, 1.0 / 30.0)
	check(idle.state == "defeat" and idle.integrity == 0, "an idle player loses the run")
	check(idle.stats["leaks"] == 20 and idle.stats["kills"] == 0, "idle defeat: 20 grub leaks, zero kills")
	check(idle.wave_index == 1 and idle.elapsed > 60.0 and idle.elapsed < 130.0, "idle defeat happens during wave 2", "wave_index=%d elapsed=%.1f" % [idle.wave_index, idle.elapsed])
	check(idle.gold == 260 + 12, "idle player still banks the wave-1 clear reward (272 gold)")


# ------------------------------------------------------------------ skills
func _test_skills() -> void:
	# burst refuses with no targets
	var c0 = _fresh()
	check(c0.use_skill("burst") == false and c0.last_error == "no_targets" and c0.burst_cd == 0.0, "Spore Burst needs a target and does not burn its cooldown")
	check(c0.use_skill("fireball") == false and c0.last_error == "unknown_skill", "unknown skill is refused")
	check(c0.use_skill("mend") == false and c0.last_error == "full_integrity", "Vein Mend refuses at full integrity")
	# burst damage, armour and cooldown
	var c = _fresh()
	c._spawn_enemy("grub", 0)
	c._spawn_enemy("grub", 1)
	c._spawn_enemy("skitter", 0)
	c._spawn_enemy("shellback", 1)
	var g0: int = c.gold
	check(c.use_skill("burst"), "Spore Burst fires when crawlers exist")
	check(near(float(c.enemies[0]["hp"]), 14.0, 0.001) and near(float(c.enemies[1]["hp"]), 14.0, 0.001), "grubs take 26 burst damage (40 -> 14)")
	check(near(float(c.enemies[2]["hp"]), 2.0, 0.001), "skitter takes 26 burst damage (28 -> 2)")
	check(near(float(c.enemies[3]["hp"]), 128.0, 0.001), "shellback takes 26-4=22 burst damage (150 -> 128)")
	check(near(c.burst_cd, 24.0, 0.0001) and c.stats["bursts"] == 1, "Spore Burst goes on a 24 s cooldown")
	check(c.gold == g0, "no kills -> no gold from the burst")
	check(c.use_skill("burst") == false and c.last_error == "cooldown", "second burst is refused during cooldown")
	c.advance(1.0)
	check(near(c.burst_cd, 23.0, 0.01), "burst cooldown ticks down with game time")
	# burst kills -> bounty + wave clear through _check_wave_end
	var ck = _fresh()
	_manual_combat(ck)
	ck._spawn_enemy("skitter", 0)
	var enemy_obj: Dictionary = ck.enemies[ck.enemies.size() - 1]
	enemy_obj["hp"] = 10.0
	var pre_g: int = ck.gold
	check(ck.use_skill("burst"), "burst fires against a weak skitter")
	check(ck.enemies.is_empty() and ck.stats["kills"] == 1, "burst kill removes the crawler and counts a kill")
	check(ck.phase == "prep" and ck.wave_index == 1 and ck.gold == pre_g + 3 + 12, "killing the last crawler with burst pays +3 bounty, clears the wave and pays +12 reward")
	# wave clear with an empty queue from start (manual) goes to victory only after last wave; skip full here
	# mend
	var cm = _fresh()
	cm.integrity = 15
	check(cm.use_skill("mend") and cm.integrity == 18, "Vein Mend heals +3 integrity")
	check(near(cm.mend_cd, 40.0, 0.0001) and cm.stats["mends"] == 1, "Vein Mend goes on a 40 s cooldown")
	check(cm.use_skill("mend") == false and cm.last_error == "cooldown", "Vein Mend refuses during its cooldown")
	cm.integrity = 19
	cm.mend_cd = 0.0
	check(cm.use_skill("mend") and cm.integrity == 20, "Vein Mend clamps integrity at the 20 maximum")
	cm.mend_cd = 0.0
	check(cm.use_skill("mend") == false and cm.last_error == "full_integrity", "mend at full integrity is refused without cooldown")
	# cooldowns tick during prep as well
	var cp = _fresh()
	cp.integrity = 17
	cp.use_skill("mend")
	cp.advance(2.0)
	check(near(cp.mend_cd, 38.0, 0.02), "mend cooldown ticks during prep")
	# skills unavailable when not playing
	var ct = Core.new()
	check(ct.use_skill("burst") == false and ct.use_skill("mend") == false, "skills refused on title screen")
	check(ct.phase == "idle", "title screen phase idle")


# ------------------------------------------------------------------ determinism
func _test_determinism() -> void:
	# single advance(1.0) must equal 60 advances of 1/60
	var a = _fresh()
	var b = _fresh()
	a.advance(10.0)
	for i in range(600):
		b.advance(1.0 / 60.0)
	check(a.phase == b.phase and a.wave_index == b.wave_index, "coarse and fine stepping reach the same phase/wave")
	check(a.enemies.size() == b.enemies.size(), "coarse and fine stepping spawn the same number of enemies", "%d vs %d" % [a.enemies.size(), b.enemies.size()])
	var max_dp: float = 0.0
	for i in range(mini(a.enemies.size(), b.enemies.size())):
		max_dp = maxf(max_dp, absf(float(a.enemies[i]["dist"]) - float(b.enemies[i]["dist"])))
	check(max_dp < 0.001, "enemy positions after 600 substeps agree", str(max_dp))
	check(near(a.elapsed, b.elapsed, 0.0001), "elapsed agrees")
	# two independent pilot runs with identical dt give identical summaries
	var s1: Dictionary = _pilot_run(1.0 / 30.0)
	var s2: Dictionary = _pilot_run(1.0 / 30.0)
	check(s1["victory"] == true and s2["victory"] == true, "two demo-pilot runs both win")
	check(s1["score"] == s2["score"] and s1["kills"] == s2["kills"] and s1["integrity"] == s2["integrity"] and near(float(s1["elapsed"]), float(s2["elapsed"]), 0.001), "two identical pilot runs are bit-for-bit reproducible in score/kills/integrity/elapsed")
	# score formula
	check(int(s1["score"]) == int(s1["earned"]) + int(s1["kills"]) * 10 + int(s1["integrity"]) * 100 + int(s1["waves_cleared"]) * 50 + 1000, "victory score = earned + 10*kills + 100*integrity + 50*waves + 1000")


func _pilot_run(dt: float) -> Dictionary:
	var c = Core.new()
	var p = Pilot.new()
	c.start_game()
	p.reset()
	var steps: int = 0
	while str(c.state) == "playing" and steps < 40000:
		p.step(c, dt)
		c.advance(dt)
		steps += 1
		if int(c.elapsed) > 520:
			break
	return c.summary()


# ------------------------------------------------------------------ full runs
func _test_full_runs() -> void:
	var c = Core.new()
	var p = Pilot.new()
	c.start_game()
	p.reset()
	var steps: int = 0
	var bad_integrity: bool = false
	var bad_gold: bool = false
	var bad_level: bool = false
	var max_towers: int = 0
	var max_links: int = 0
	var saw_combat_wave5: bool = false
	var saw_boss: bool = false
	while str(c.state) == "playing" and steps < 40000:
		p.step(c, 1.0 / 30.0)
		c.advance(1.0 / 30.0)
		steps += 1
		if c.integrity < 0 or c.integrity > c.max_integrity:
			bad_integrity = true
		if c.gold < 0:
			bad_gold = true
		for t in c.towers:
			if int(t["level"]) < 1 or int(t["level"]) > 3:
				bad_level = true
		max_towers = maxi(max_towers, c.towers.size())
		max_links = maxi(max_links, c.links.size())
		if int(c.wave_index) >= 4 and str(c.phase) == "combat":
			saw_combat_wave5 = true
		for e in c.enemies:
			if str(e["kind"]) == "matriarch":
				saw_boss = true
	check(c.state == "victory", "demo pilot wins the reference run (state=victory)", "state=%s wave_index=%d integrity=%d" % [str(c.state), c.wave_index, c.integrity])
	var s: Dictionary = c.summary()
	check(int(s["waves_cleared"]) == 10 and int(s["wave_index"]) == 10, "victory reports all 10 waves cleared")
	check(int(s["integrity"]) > 0 and int(s["integrity"]) <= 20, "victory ends with positive integrity <= 20", str(s["integrity"]))
	check(int(s["kills"]) + int(s["leaks"]) == 366, "kills + leaks = all 366 crawlers", "%d + %d" % [int(s["kills"]), int(s["leaks"])])
	check(int(s["leaks"]) >= 1, "the demo run is not a no-hit fantasy: at least one crawler leaks", str(s["leaks"]))
	check(int(s["built"]) == 12 and int(s["upgrades"]) == 21, "demo plan ends with 12 towers and 21 upgrades", "%d / %d" % [int(s["built"]), int(s["upgrades"])])
	check(max_towers == 12 and max_links >= 9 and max_links <= 24, "link graph grows to 9..24 links over <=12 towers", "max_links=%d" % max_links)
	check(int(s["bursts"]) >= 8 and int(s["mends"]) >= 1, "pilot uses both vein arts during the run", "bursts=%d mends=%d" % [int(s["bursts"]), int(s["mends"])])
	check(int(s["links"]) == 10, "final board has 10 mycelium links", str(s["links"]))
	check(saw_combat_wave5 and saw_boss, "the run passed through wave-5 combat and fought a Matriarch")
	check(not bad_integrity and not bad_gold and not bad_level, "invariants hold every tick: 0<=integrity<=20, gold>=0, levels 1..3")
	check(int(s["score"]) > 8000, "final score exceeds 8000", str(s["score"]))
	check(float(s["elapsed"]) > 300.0 and float(s["elapsed"]) < 450.0, "a full victory lasts about 5-7.5 minutes", "%.1f" % float(s["elapsed"]))
	# restart after victory
	c.start_game()
	check(c.state == "playing" and c.towers.is_empty() and c.wave_index == 0 and c.gold == 260 and c.integrity == 20 and c.links.is_empty(), "start_game after victory fully resets the run")
	check(c.drain_events().size() == 1, "restart emits only a run_start event")
