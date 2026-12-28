extends RefCounted
## GILLWARDEN demonstration pilot (original, deterministic, uses only the public core API).
##
## It is an *assist* for acceptance evidence, not part of the rules layer:
##   * it reads the documented public fields (state / gold / phase / wave_index / enemies ...)
##   * it acts through place_tower / upgrade_tower / call_next_wave / use_skill
##   * it never writes simulation state directly.
## The independent verifier ships its OWN pilot; this one exists so the headless tests and
## the Xvfb capture scenario can play the reference game to victory.

var plan: Array = [
	{"do": "place", "kind": "lantern", "cell": Vector2i(8, 6), "after": 0},
	{"do": "place", "kind": "lantern", "cell": Vector2i(7, 6), "after": 0},
	{"do": "place", "kind": "briar", "cell": Vector2i(9, 6), "after": 0},
	{"do": "place", "kind": "rimecap", "cell": Vector2i(8, 7), "after": 0},
	{"do": "place", "kind": "mycore", "cell": Vector2i(9, 7), "after": 1},
	{"do": "upgrade", "cell": Vector2i(8, 6), "after": 1},
	{"do": "place", "kind": "lantern", "cell": Vector2i(7, 7), "after": 2},
	{"do": "upgrade", "cell": Vector2i(9, 6), "after": 2},
	{"do": "upgrade", "cell": Vector2i(8, 6), "after": 3},
	{"do": "place", "kind": "rimecap", "cell": Vector2i(9, 10), "after": 3},
	{"do": "place", "kind": "briar", "cell": Vector2i(11, 10), "after": 3},
	{"do": "upgrade", "cell": Vector2i(8, 7), "after": 3},
	{"do": "upgrade", "cell": Vector2i(7, 6), "after": 4},
	{"do": "place", "kind": "lantern", "cell": Vector2i(10, 10), "after": 4},
	{"do": "upgrade", "cell": Vector2i(9, 7), "after": 4},
	{"do": "upgrade", "cell": Vector2i(9, 6), "after": 5},
	{"do": "place", "kind": "lantern", "cell": Vector2i(13, 8), "after": 5},
	{"do": "upgrade", "cell": Vector2i(7, 7), "after": 5},
	{"do": "upgrade", "cell": Vector2i(8, 7), "after": 6},
	{"do": "place", "kind": "briar", "cell": Vector2i(11, 6), "after": 6},
	{"do": "upgrade", "cell": Vector2i(10, 10), "after": 6},
	{"do": "upgrade", "cell": Vector2i(11, 10), "after": 6},
	{"do": "upgrade", "cell": Vector2i(13, 8), "after": 7},
	{"do": "upgrade", "cell": Vector2i(7, 7), "after": 7},
	{"do": "place", "kind": "lantern", "cell": Vector2i(6, 6), "after": 7},
	{"do": "upgrade", "cell": Vector2i(9, 7), "after": 7},
	{"do": "upgrade", "cell": Vector2i(11, 10), "after": 8},
	{"do": "upgrade", "cell": Vector2i(10, 10), "after": 8},
	{"do": "upgrade", "cell": Vector2i(11, 6), "after": 8},
	{"do": "upgrade", "cell": Vector2i(13, 8), "after": 8},
	{"do": "upgrade", "cell": Vector2i(6, 6), "after": 9},
	{"do": "upgrade", "cell": Vector2i(9, 7), "after": 9},
	{"do": "upgrade", "cell": Vector2i(7, 6), "after": 9},
	{"do": "upgrade", "cell": Vector2i(11, 6), "after": 9},
]

var next_idx: int = 0

func reset() -> void:
	next_idx = 0


func _item_cost(core: RefCounted, it: Dictionary) -> int:
	var op: String = str(it.get("do", ""))
	if op == "place":
		if not core.tower_defs.has(str(it.get("kind", ""))):
			return -1
		return int(core.tower_defs[str(it["kind"])].get("cost", 0))
	if op == "upgrade":
		var tid: int = core.tower_id_at(it["cell"])
		if tid < 0:
			return -1
		return int(core.tower_upgrade_cost(tid))
	return 0


func step(core: RefCounted, _dt: float) -> void:
	if str(core.state) != "playing":
		return
	_react(core)
	var loops: int = 0
	while next_idx < plan.size() and loops < 12:
		loops += 1
		var it: Dictionary = plan[next_idx]
		if int(core.wave_index) < int(it.get("after", 0)):
			break
		var op: String = str(it.get("do", ""))
		if op == "place":
			if core.is_buildable(it["cell"]) == false:
				# A cell that is already occupied by our own plan is fine to skip only when
				# it is occupied; path/blocked cells indicate a broken plan.
				if core.tower_id_at(it["cell"]) >= 0:
					next_idx += 1
					continue
				break
			var cost: int = _item_cost(core, it)
			if cost < 0 or int(core.gold) < cost:
				break
			var tid_new: int = core.place_tower(it["cell"], str(it["kind"]))
			if tid_new < 0:
				break
			next_idx += 1
		elif op == "upgrade":
			var tid: int = core.tower_id_at(it["cell"])
			if tid < 0:
				next_idx += 1
				continue
			var ucost: int = core.tower_upgrade_cost(tid)
			if ucost < 0:
				next_idx += 1
				continue
			if int(core.gold) < ucost:
				break
			if not core.upgrade_tower(tid):
				break
			next_idx += 1
		else:
			next_idx += 1
	# Call the next wave early whenever the plan cannot spend gold right now.
	if str(core.phase) == "prep" and int(core.wave_index) < core.waves.size():
		var stall: bool = true
		if next_idx < plan.size():
			var nxt: Dictionary = plan[next_idx]
			if int(nxt.get("after", 0)) <= int(core.wave_index):
				var c: int = _item_cost(core, nxt)
				stall = c < 0 or int(core.gold) < c
		if stall:
			core.call_next_wave()


func _react(core: RefCounted) -> void:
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
		var threshold: int = 9
		if int(core.wave_index) >= 4:
			threshold = 6
		if boss:
			threshold = 1
		if n >= threshold:
			core.use_skill("burst")
