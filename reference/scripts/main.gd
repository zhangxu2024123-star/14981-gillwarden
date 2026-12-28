extends Control
## GILLWARDEN - Lanterns of the Hollow Vein (order 14981)
## Presentation layer: procedurally drawn 1280x720 UI, input, audio, evidence capture.
## Every pixel is drawn with CanvasItem primitives - there are no image assets.
##
## Normal play:      godot --path reference
## Evidence capture: godot --path reference -- --capture-dir=<dir> --scenario=full
## Optional flag:    --autopilot   (start the demo pilot immediately, also F2 in game)

const Core = preload("res://scripts/core.gd")
const Pilot = preload("res://scripts/autopilot.gd")

const VW := 1280.0
const VH := 720.0
const BOARD_W := 960.0
const CELL := 48.0
const SB_X := 960.0
const SB_W := 320.0
const SB_L := 976.0
const SB_R := 1264.0
const SB_WD := 288.0
const HEART_POS := Vector2(946.0, 360.0)

const SFX_NAMES: Array = ["sfx_place", "sfx_upgrade", "sfx_sell", "sfx_kill", "sfx_leak",
		"sfx_wave", "sfx_burst", "sfx_mend", "sfx_click", "sfx_victory", "sfx_defeat"]

# ------------------------------------------------------------------ palette
var c_bg: Color = Color("#07090d")
var c_board: Color = Color("#0f1117")
var c_panel: Color = Color("#10141c")
var c_panel2: Color = Color("#161c27")
var c_panel3: Color = Color("#1c2431")
var c_line: Color = Color("#2a3342")
var c_text: Color = Color("#ece5d3")
var c_muted: Color = Color("#8f8c82")
var c_dim: Color = Color("#5a606b")
var c_gold: Color = Color("#f2c14e")
var c_teal: Color = Color("#73e0c0")
var c_violet: Color = Color("#b08cf0")
var c_red: Color = Color("#e8585a")
var c_green: Color = Color("#9ed36a")
var c_path: Color = Color("#3a2e22")
var c_path_hi: Color = Color("#6b5638")

# ------------------------------------------------------------------ state
var core: RefCounted
var pilot: RefCounted
var font: Font
var anim: float = 0.0
var hover_cell: Vector2i = Vector2i(-1, -1)
var selected_kind: String = ""
var selected_tower: int = -1
var speed_level: int = 0
var speeds: Array = [1.0, 2.0, 3.0]
var autopilot_on: bool = false
var toast_text: String = ""
var toast_t: float = 0.0
var banner: String = ""
var banner_t: float = 0.0
var hit_flash: float = 0.0
var show_help: bool = false
var result_at: float = -100.0
var _last_kill_ms: int = 0

var _soil: Array = []
var _motes: Array = []
var _effects: Array = []
var _particles: Array = []
var _floaters: Array = []

var shop_rects: Array = []
var skill_rects: Array = []
var up_rect: Rect2 = Rect2()
var sell_rect: Rect2 = Rect2()
var target_rect: Rect2 = Rect2()
var speed_rect: Rect2 = Rect2()
var pause_rect: Rect2 = Rect2()
var restart_rect: Rect2 = Rect2()

# evidence capture
var cap_dir: String = ""
var scenario: String = ""
var capture_mode: bool = false
var cap_shots: int = 0
var cli_autopilot: bool = false
var audio_ok: int = 0
var audio_cache: Dictionary = {}
var sfx_players: Dictionary = {}
var music_player: AudioStreamPlayer = null


func _ready() -> void:
	font = ThemeDB.fallback_font
	core = Core.new()
	pilot = Pilot.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 14981
	_init_soil(rng)
	_init_motes(rng)
	_build_ui_rects()
	_load_audio()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			cap_dir = arg.substr(14)
		elif arg.begins_with("--scenario="):
			scenario = arg.substr(11)
		elif arg == "--autopilot":
			cli_autopilot = true
	if cap_dir != "":
		capture_mode = true
	if scenario == "":
		scenario = "full"
	if cli_autopilot:
		autopilot_on = true
	print("GILLWARDEN_READY godot=%s audio_loaded=%d waves=%d enemies=%d towers=%d capture=%s" % [
			str(Engine.get_version_info().get("string", "?")), audio_ok, core.waves.size(),
			core.enemy_defs.size(), core.tower_defs.size(), str(capture_mode)])
	if capture_mode:
		call_deferred("_run_capture")
	queue_redraw()


func _init_soil(rng: RandomNumberGenerator) -> void:
	for i in range(430):
		var tealish: bool = rng.randf() < 0.28
		_soil.append({"pos": Vector2(rng.randf() * BOARD_W, rng.randf() * VH),
				"r": rng.randf_range(0.6, 2.3), "a": rng.randf_range(0.025, 0.11),
				"ph": rng.randf() * TAU,
				"col": Color(0.45, 0.72, 0.78) if tealish else Color(0.62, 0.54, 0.42)})


func _init_motes(rng: RandomNumberGenerator) -> void:
	for i in range(84):
		var pick: float = rng.randf()
		var col: Color = c_teal
		if pick > 0.62:
			col = c_gold
		if pick > 0.86:
			col = c_violet
		_motes.append({"pos": Vector2(rng.randf() * VW, rng.randf() * VH),
				"vel": Vector2(rng.randf_range(-7.0, 7.0), rng.randf_range(-17.0, -4.0)),
				"rx": rng.randf_range(0.7, 2.5), "ph": rng.randf() * TAU,
				"sp": rng.randf_range(0.6, 2.0), "col": col})


func _build_ui_rects() -> void:
	shop_rects.clear()
	for i in range(4):
		shop_rects.append(Rect2(SB_L, 162.0 + float(i) * 58.0, SB_WD, 54.0))
	skill_rects.clear()
	skill_rects.append(Rect2(SB_L, 602.0, 141.0, 42.0))
	skill_rects.append(Rect2(SB_L + 146.0, 602.0, 142.0, 42.0))
	up_rect = Rect2(SB_L, 512.0, 158.0, 26.0)
	sell_rect = Rect2(SB_L + 164.0, 512.0, 124.0, 26.0)
	target_rect = Rect2(SB_L, 542.0, SB_WD, 24.0)
	speed_rect = Rect2(SB_L, 654.0, 88.0, 28.0)
	pause_rect = Rect2(SB_L + 94.0, 654.0, 92.0, 28.0)
	restart_rect = Rect2(SB_L + 192.0, 654.0, 96.0, 28.0)


# ================================================================= AUDIO
func _load_audio() -> void:
	for nm in SFX_NAMES:
		var path: String = ProjectSettings.globalize_path("res://audio/%s.wav" % str(nm))
		if not FileAccess.file_exists(path):
			continue
		var st: AudioStreamWAV = AudioStreamWAV.load_from_file(path)
		if st == null:
			continue
		audio_cache[nm] = st
		var pl := AudioStreamPlayer.new()
		pl.stream = st
		pl.volume_db = -10.0 if nm in ["sfx_kill", "sfx_click"] else -5.0
		add_child(pl)
		sfx_players[nm] = pl
		audio_ok += 1
	var mpath: String = ProjectSettings.globalize_path("res://audio/music_loop.wav")
	if FileAccess.file_exists(mpath):
		var mst: AudioStreamWAV = AudioStreamWAV.load_from_file(mpath)
		if mst != null:
			mst.loop_mode = AudioStreamWAV.LOOP_FORWARD
			mst.loop_begin = 0
			mst.loop_end = int(mst.get_length() * float(mst.mix_rate))
			music_player = AudioStreamPlayer.new()
			music_player.stream = mst
			music_player.volume_db = -17.0
			add_child(music_player)
			music_player.play()
			audio_ok += 1


func _play(nm: String) -> void:
	if sfx_players.has(nm):
		var pl: AudioStreamPlayer = sfx_players[nm]
		pl.play()


# ================================================================= FRAME LOOP
func _process(delta: float) -> void:
	anim += delta
	_update_ambient(delta)
	if toast_t > 0.0:
		toast_t -= delta
	if banner_t > 0.0:
		banner_t -= delta
	if hit_flash > 0.0:
		hit_flash = maxf(0.0, hit_flash - delta)
	var st: String = str(core.state)
	if st == "playing":
		if autopilot_on:
			pilot.step(core, delta)
		if not bool(core.paused):
			core.advance(delta * float(speeds[speed_level]))
		if not capture_mode:
			var mp: Vector2 = get_local_mouse_position()
			if mp.x >= 0.0 and mp.x < BOARD_W and mp.y >= 0.0 and mp.y < VH:
				hover_cell = Vector2i(int(mp.x / CELL), int(mp.y / CELL))
			else:
				hover_cell = Vector2i(-1, -1)
	else:
		hover_cell = Vector2i(-1, -1)
	_consume_events()
	_update_effects(delta)
	queue_redraw()


func _update_ambient(delta: float) -> void:
	for m in _motes:
		var p: Vector2 = m["pos"]
		var v: Vector2 = m["vel"]
		p += v * delta
		p.x += sin(anim * 0.6 + float(m["ph"])) * 5.0 * delta
		if p.y < -8.0:
			p.y = VH + 8.0
			p.x = fposmod(p.x + 211.0, VW)
		if p.x < -8.0:
			p.x = VW + 8.0
		elif p.x > VW + 8.0:
			p.x = -8.0
		m["pos"] = p


func _consume_events() -> void:
	var evs: Array = core.drain_events()
	for ev in evs:
		var typ: String = str(ev.get("type", ""))
		match typ:
			"run_start":
				selected_tower = -1
				result_at = -100.0
			"wave_start":
				var w: int = int(ev.get("wave", 1))
				banner = "WAVE %d  —  %s" % [w, str(ev.get("label", "")).to_upper()]
				banner_t = 2.6
				_play("sfx_wave")
			"shot":
				_effects.append({"type": "shot", "from": ev.get("from", Vector2.ZERO),
						"to": ev.get("to", Vector2.ZERO), "kind": str(ev.get("kind", "lantern")),
						"splash": float(ev.get("splash", 0.0)), "t": 0.0, "life": 0.17})
			"kill":
				var kp: Vector2 = ev.get("pos", Vector2.ZERO)
				_effects.append({"type": "kill", "pos": kp, "t": 0.0, "life": 0.42})
				_add_particles(kp, 5, [c_green, c_teal, c_gold], 70.0, 0.45)
				if _floaters.size() < 28:
					var bounty: int = int(ev.get("bounty", 0))
					_floaters.append({"text": "+%dg" % bounty, "pos": kp + Vector2(0, -12),
							"t": 0.0, "life": 0.8, "col": c_gold, "size": 12})
				var now_ms: int = Time.get_ticks_msec()
				if now_ms - _last_kill_ms > 55:
					_last_kill_ms = now_ms
					_play("sfx_kill")
			"leak":
				hit_flash = 0.5
				_effects.append({"type": "leak", "pos": HEART_POS, "t": 0.0, "life": 0.6})
				_add_particles(HEART_POS, 8, [c_red, Color("#ff9a6a")], 110.0, 0.55)
				_floaters.append({"text": "-%d VEIN" % int(ev.get("amount", 1)),
						"pos": HEART_POS + Vector2(-70, -26), "t": 0.0, "life": 1.1,
						"col": c_red, "size": 16})
				_play("sfx_leak")
			"build":
				var tp: Vector2 = _cc(ev.get("cell", Vector2i.ZERO))
				_effects.append({"type": "ring", "pos": tp, "t": 0.0, "life": 0.35,
						"col": c_teal, "r0": 16.0, "r1": 30.0})
				_play("sfx_place")
			"upgrade":
				var ut: Dictionary = core.get_tower(int(ev.get("id", -1)))
				if not ut.is_empty():
					_effects.append({"type": "ring", "pos": ut["pos"], "t": 0.0, "life": 0.45,
							"col": c_gold, "r0": 14.0, "r1": 38.0})
				_play("sfx_upgrade")
			"sell":
				var refund: int = int(ev.get("refund", 0))
				_toast("Tower sold  +%dg" % refund)
				_play("sfx_sell")
			"burst":
				_effects.append({"type": "burst", "t": 0.0, "life": 0.85})
				_play("sfx_burst")
			"mend":
				_effects.append({"type": "mend", "pos": HEART_POS, "t": 0.0, "life": 0.9})
				_add_particles(HEART_POS + Vector2(-30, 10), 12, [c_green, c_teal], 55.0, 0.9)
				_toast("Vein Mend  +%d integrity" % int(ev.get("amount", 0)))
				_play("sfx_mend")
			"wave_clear":
				_floaters.append({"text": "WAVE CLEAR  +%dg" % int(ev.get("reward", 0)),
						"pos": Vector2(480, 150), "t": 0.0, "life": 1.3, "col": c_gold, "size": 20})
			"call":
				_toast("Wave called early  +%dg" % int(ev.get("bonus", 0)))
			"victory":
				result_at = anim
				selected_kind = ""
				selected_tower = -1
				_play("sfx_victory")
				for i in range(50):
					var rng2: Vector2 = Vector2(360.0 + float(_hash01(float(i) * 4.3 + 2.0)) * 560.0, 80.0)
					_add_particles(rng2, 2, [c_gold, c_teal, c_violet, c_text], 130.0, 2.2, Vector2(0, 160.0))
			"defeat":
				result_at = anim
				selected_kind = ""
				selected_tower = -1
				_play("sfx_defeat")
				_add_particles(HEART_POS, 22, [c_red, Color("#7a2e3e"), Color("#c0a0a0")], 140.0, 1.4, Vector2(0, 60.0))


func _add_particles(pos: Vector2, count: int, cols: Array, speed: float, life: float, grav: Vector2 = Vector2(0, 0)) -> void:
	for i in range(count):
		var ang: float = _hash01(float(_particles.size()) * 3.17 + float(i) * 1.71) * TAU
		var sp: float = speed * (0.35 + 0.65 * _hash01(float(_particles.size()) * 1.37 + float(i) * 2.9))
		var ci: int = int(_hash01(float(i) * 5.3 + float(_particles.size()) * 2.1) * float(cols.size()))
		var col: Color = cols[ci % cols.size()]
		_particles.append({"pos": pos + Vector2(cos(ang), sin(ang)) * 6.0,
				"vel": Vector2(cos(ang), sin(ang)) * sp + grav,
				"t": 0.0, "life": life * (0.6 + 0.4 * _hash01(float(i) * 7.7)),
				"col": col, "r": 1.5 + 2.2 * _hash01(float(i) * 3.3 + float(_particles.size()))})
	if _particles.size() > 500:
		_particles = _particles.slice(_particles.size() - 400)


func _update_effects(delta: float) -> void:
	var i: int = _effects.size() - 1
	while i >= 0:
		_effects[i]["t"] = float(_effects[i]["t"]) + delta
		if float(_effects[i]["t"]) >= float(_effects[i]["life"]):
			_effects.remove_at(i)
		i -= 1
	i = _particles.size() - 1
	while i >= 0:
		var p: Dictionary = _particles[i]
		p["t"] = float(p["t"]) + delta
		if float(p["t"]) >= float(p["life"]):
			_particles.remove_at(i)
		else:
			var v: Vector2 = p["vel"]
			v.y += 60.0 * delta
			v *= (1.0 - 1.6 * delta)
			p["vel"] = v
			p["pos"] = p["pos"] + v * delta
		i -= 1
	i = _floaters.size() - 1
	while i >= 0:
		_floaters[i]["t"] = float(_floaters[i]["t"]) + delta
		if float(_floaters[i]["t"]) >= float(_floaters[i]["life"]):
			_floaters.remove_at(i)
		i -= 1


func _toast(msg: String) -> void:
	toast_text = msg
	toast_t = 2.0


# ================================================================= INPUT
func _input(event: InputEvent) -> void:
	if capture_mode:
		return
	if event is InputEventKey:
		var ke: InputEventKey = event
		if ke.pressed and not ke.echo:
			_handle_key(ke.keycode)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.pressed:
			_handle_mouse(mb.position, mb.button_index)


func _begin_run() -> void:
	core.start_game()
	pilot.reset()
	selected_kind = ""
	selected_tower = -1
	speed_level = 0
	show_help = false
	_effects.clear()
	_particles.clear()
	_floaters.clear()
	hit_flash = 0.0
	_play("sfx_click")


func _to_title() -> void:
	core = Core.new()
	pilot.reset()
	selected_kind = ""
	selected_tower = -1
	speed_level = 0
	autopilot_on = false
	show_help = false
	_effects.clear()
	_particles.clear()
	_floaters.clear()
	_play("sfx_click")


func _select_kind(kind: String) -> void:
	if not core.tower_defs.has(kind):
		return
	selected_kind = kind
	selected_tower = -1
	_play("sfx_click")


func _try_skill(name: String) -> void:
	if str(core.state) != "playing":
		return
	if core.use_skill(name):
		return
	var sk: Dictionary = core.skills_cfg.get(name, {})
	var label: String = str(sk.get("name", name))
	match str(core.last_error):
		"cooldown":
			_toast("%s is recharging (%.0fs)" % [label, float(core.skill_cooldown(name))])
		"no_targets":
			_toast("%s needs a target" % label)
		"full_integrity":
			_toast("The Vein Heart is already whole")
		_:
			_toast("%s unavailable" % label)


func _do_upgrade() -> void:
	if selected_tower < 0:
		return
	var cost: int = int(core.tower_upgrade_cost(selected_tower))
	if cost < 0:
		_toast("Already at maximum level")
		return
	if int(core.gold) < cost:
		_toast("Not enough gold for that upgrade (%dg)" % cost)
		return
	if not core.upgrade_tower(selected_tower):
		_toast("Upgrade failed: %s" % str(core.last_error))


func _do_sell() -> void:
	if selected_tower < 0:
		return
	var refund: int = int(core.sell_tower(selected_tower))
	if refund >= 0:
		selected_tower = -1


func _do_target() -> void:
	if selected_tower < 0:
		return
	if core.get_tower(selected_tower).is_empty():
		selected_tower = -1
		return
	var mode: String = str(core.cycle_target_mode(selected_tower))
	if mode != "":
		_toast("Targeting: %s" % str(core.TARGET_LABELS.get(mode, mode)))
		_play("sfx_click")


func _handle_key(key: int) -> void:
	var st: String = str(core.state)
	if st == "title":
		if key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
			_begin_run()
		elif key == KEY_F2:
			autopilot_on = not autopilot_on
		return
	if st == "victory" or st == "defeat":
		if key == KEY_R:
			_begin_run()
		elif key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_ESCAPE:
			_to_title()
		return
	# ---- playing
	if key >= KEY_1 and key <= KEY_4:
		var idx: int = key - KEY_1
		if idx < core.tower_order.size():
			_select_kind(str(core.tower_order[idx]))
		return
	match key:
		KEY_Q:
			_try_skill("burst")
		KEY_E:
			_try_skill("mend")
		KEY_N:
			if not core.call_next_wave():
				_toast("No wave to call right now")
		KEY_SPACE:
			core.toggle_pause()
			_play("sfx_click")
		KEY_TAB:
			speed_level = (speed_level + 1) % speeds.size()
			_play("sfx_click")
		KEY_U:
			_do_upgrade()
		KEY_X, KEY_DELETE:
			_do_sell()
		KEY_T:
			_do_target()
		KEY_R:
			_begin_run()
		KEY_H:
			show_help = not show_help
		KEY_ESCAPE:
			if selected_kind != "" or selected_tower >= 0 or show_help:
				selected_kind = ""
				selected_tower = -1
				show_help = false
			else:
				core.toggle_pause()
				_play("sfx_click")
		KEY_F2:
			autopilot_on = not autopilot_on
			pilot.reset()
			_toast("Demo pilot %s" % ("ON" if autopilot_on else "OFF"))


func _handle_mouse(pos: Vector2, button: int) -> void:
	var st: String = str(core.state)
	if st == "title":
		if button == MOUSE_BUTTON_LEFT:
			_begin_run()
		return
	if st == "victory" or st == "defeat":
		if button == MOUSE_BUTTON_LEFT:
			_to_title()
		return
	# playing
	if pos.x < BOARD_W:
		if button == MOUSE_BUTTON_RIGHT:
			selected_kind = ""
			selected_tower = -1
			return
		if button != MOUSE_BUTTON_LEFT:
			return
		var cellc: Vector2i = Vector2i(int(pos.x / CELL), int(pos.y / CELL))
		var tid: int = int(core.tower_id_at(cellc))
		if tid >= 0:
			selected_tower = tid
			selected_kind = ""
			_play("sfx_click")
			return
		if selected_kind != "":
			var nid: int = int(core.place_tower(cellc, selected_kind))
			if nid >= 0:
				selected_tower = nid
			else:
				match str(core.last_error):
					"gold":
						_toast("Not enough gold for %s" % str(core.tower_defs[selected_kind].get("name", selected_kind)))
					"on_route":
						_toast("Towers cannot stand on the tunnel")
					"blocked":
						_toast("That rock is in the way")
					"occupied":
						_toast("That cell is already taken")
					_:
						_toast("Cannot build there")
			return
		selected_tower = -1
		return
	# ---- sidebar clicks
	if button != MOUSE_BUTTON_LEFT:
		return
	for i in range(shop_rects.size()):
		if (shop_rects[i] as Rect2).has_point(pos):
			_select_kind(str(core.tower_order[i]))
			return
	if (skill_rects[0] as Rect2).has_point(pos):
		_try_skill("burst")
		return
	if (skill_rects[1] as Rect2).has_point(pos):
		_try_skill("mend")
		return
	if up_rect.has_point(pos):
		_do_upgrade()
		return
	if sell_rect.has_point(pos):
		_do_sell()
		return
	if target_rect.has_point(pos):
		_do_target()
		return
	if speed_rect.has_point(pos):
		speed_level = (speed_level + 1) % speeds.size()
		_play("sfx_click")
		return
	if pause_rect.has_point(pos):
		core.toggle_pause()
		_play("sfx_click")
		return
	if restart_rect.has_point(pos):
		_begin_run()
		return


# ================================================================= EVIDENCE CAPTURE
func _wait_secs(sec: float) -> void:
	var t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await get_tree().process_frame


func _shoot(fname: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	if img == null:
		print("CAPTURE_FAIL %s (no image)" % fname)
		return
	var err: int = int(img.save_png(cap_dir.path_join(fname)))
	cap_shots += 1
	var m_playing: bool = false
	var m_pos: float = -1.0
	if music_player != null:
		m_playing = music_player.playing
		m_pos = music_player.get_playback_position()
	print("CAPTURE %s %dx%d err=%d shots=%d sim=%.2f state=%s phase=%s wave=%d integrity=%d gold=%d towers=%d links=%d enemies=%d music_playing=%s music_pos=%.2f audio_loaded=%d speed=x%d" % [
			fname, img.get_width(), img.get_height(), err, cap_shots, core.elapsed, str(core.state),
			str(core.phase), core.wave_index, core.integrity, core.gold, core.towers.size(),
			core.links.size(), core.enemies.size(), str(m_playing), m_pos, audio_ok, int(speeds[speed_level])])


func _count_kind(kind: String) -> int:
	var n: int = 0
	for e in core.enemies:
		if not bool(e.get("dead", false)) and str(e.get("kind", "")) == kind:
			n += 1
	return n


func _run_capture() -> void:
	DirAccess.make_dir_recursive_absolute(cap_dir)
	# 01 — title (anim needs a moment to settle)
	await _wait_secs(1.2)
	await _shoot("01_title.png")
	# 02 — defensive planning screen: shop card selected + ghost + range ring on the board
	_begin_run()
	selected_kind = "lantern"
	hover_cell = Vector2i(8, 6)
	var t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 500:
		await get_tree().process_frame
	await _shoot("02_build_plan.png")
	# switch to the demo pilot at x3 game speed (the HUD speed toggle has 3 stops)
	selected_kind = ""
	hover_cell = Vector2i(-1, -1)
	speed_level = 2
	autopilot_on = true
	# 03 — first real combat: wait for wave 1 and at least 5 crawlers alive
	t0 = Time.get_ticks_msec()
	while not (str(core.state) == "playing" and str(core.phase) == "combat" and core.enemies.size() >= 5) and Time.get_ticks_msec() - t0 < 40000:
		await get_tree().process_frame
	await _shoot("03_combat_early.png")
	# 04 — mid game: after four waves are cleared, any combat with at least 6 enemies
	t0 = Time.get_ticks_msec()
	while not (str(core.state) == "playing" and int(core.wave_index) >= 4 and str(core.phase) == "combat" and core.enemies.size() >= 6) and Time.get_ticks_msec() - t0 < 180000:
		await get_tree().process_frame
	await _wait_secs(0.4)
	await _shoot("04_combat_mid.png")
	# 05 — a Matriarch on screen in the late game
	t0 = Time.get_ticks_msec()
	while not (str(core.state) == "playing" and int(core.wave_index) >= 7 and _count_kind("matriarch") > 0) and Time.get_ticks_msec() - t0 < 220000:
		await get_tree().process_frame
	await _wait_secs(0.5)
	await _shoot("05_matriarch.png")
	# 06 — victory overlay
	t0 = Time.get_ticks_msec()
	while str(core.state) != "victory" and Time.get_ticks_msec() - t0 < 260000:
		await get_tree().process_frame
	await _wait_secs(1.1)
	print("RESULT victory=" + str(core.state == "victory") + " " + JSON.stringify(core.summary()))
	await _shoot("06_victory.png")
	# 07 — restart from victory, now idle (no towers, no pilot)
	autopilot_on = false
	_begin_run()
	await _wait_secs(1.1)
	print("RESTART_AFTER_VICTORY state=%s phase=%s wave=%d integrity=%d gold=%d towers=%d" % [
			str(core.state), str(core.phase), core.wave_index, core.integrity, core.gold, core.towers.size()])
	await _shoot("07_restart_after_victory.png")
	# speed up the idle run and let it lose
	speed_level = 2
	t0 = Time.get_ticks_msec()
	while str(core.state) == "playing" and Time.get_ticks_msec() - t0 < 120000:
		await get_tree().process_frame
	await _wait_secs(1.1)
	print("RESULT defeat=" + str(core.state == "defeat") + " " + JSON.stringify(core.summary()))
	await _shoot("08_defeat.png")
	# 09 — restart from defeat
	_begin_run()
	await _wait_secs(1.1)
	print("RESTART_AFTER_DEFEAT state=%s phase=%s wave=%d integrity=%d gold=%d towers=%d" % [
			str(core.state), str(core.phase), core.wave_index, core.integrity, core.gold, core.towers.size()])
	await _shoot("09_restart_after_defeat.png")
	await _wait_secs(0.4)
	print("CAPTURE_DONE shots=%d" % cap_shots)
	get_tree().quit(0 if cap_shots >= 9 else 1)


# ================================================================= DRAW HELPERS
func _tx(text: String, x: float, y: float, size: int, col: Color, align: int = 0) -> void:
	if font == null:
		return
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var px: float = x
	if align == 1:
		px = x - w * 0.5
	elif align == 2:
		px = x - w
	draw_string(font, Vector2(round(px), round(y)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _tw(text: String, size: int) -> float:
	if font == null:
		return 0.0
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


func _fmt(n: int) -> String:
	var s: String = str(n)
	var out: String = ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out


func _hash01(n: float) -> float:
	var v: float = sin(n * 12.9898 + 4.1414) * 43758.5453
	return absf(fmod(v, 1.0))


func _cc(c: Vector2i) -> Vector2:
	return Vector2((float(c.x) + 0.5) * CELL, (float(c.y) + 0.5) * CELL)


func _semi(center: Vector2, rx: float, ry: float, a0: float, a1: float, n: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i in range(n + 1):
		var ang: float = lerp(a0, a1, float(i) / float(n))
		pts.append(center + Vector2(cos(ang) * rx, sin(ang) * ry))
	return pts


func _qbez(a: Vector2, ctrl: Vector2, b: Vector2, t: float) -> Vector2:
	var u: float = 1.0 - t
	return a * (u * u) + ctrl * (2.0 * u * t) + b * (t * t)


func _wrap(text: String, size: int, max_w: float) -> Array:
	var words: Array = text.split(" ")
	var lines: Array = []
	var cur: String = ""
	for w in words:
		var trial: String = str(w) if cur == "" else cur + " " + str(w)
		if _tw(trial, size) <= max_w:
			cur = trial
		else:
			if cur != "":
				lines.append(cur)
			cur = str(w)
	if cur != "":
		lines.append(cur)
	return lines


func _kind_color(kind: String) -> Color:
	match kind:
		"lantern":
			return c_gold
		"briar":
			return Color(0.87, 0.48, 0.62)
		"rimecap":
			return Color(0.6, 0.86, 0.96)
		"mycore":
			return c_violet
	return c_text


# ================================================================= MAIN DRAW
func _draw() -> void:
	if font == null:
		return
	var st: String = str(core.state)
	if st == "title":
		_draw_title()
		_draw_toast()
		return
	_draw_board()
	_draw_sidebar()
	if st == "victory" or st == "defeat":
		_draw_result_overlay()
	elif bool(core.paused):
		_draw_pause_overlay()
	if show_help:
		_draw_help_overlay()
	_draw_toast()


# ================================================================= BOARD
func _draw_board() -> void:
	draw_rect(Rect2(0, 0, BOARD_W, VH), c_board)
	for k in range(6):
		draw_circle(Vector2(430, 330), 440.0 - float(k) * 62.0, Color(0.16, 0.12, 0.26, 0.024))
	for s in _soil:
		var tw: float = 0.72 + 0.28 * sin(anim * 0.6 + float(s["ph"]))
		var scol: Color = s["col"]
		draw_circle(s["pos"], float(s["r"]), Color(scol.r, scol.g, scol.b, float(s["a"]) * tw))
	for gx in range(1, 20):
		draw_line(Vector2(float(gx) * CELL, 0), Vector2(float(gx) * CELL, VH), Color(1, 1, 1, 0.022), 1.0)
	for gy in range(1, 15):
		draw_line(Vector2(0, float(gy) * CELL), Vector2(BOARD_W, float(gy) * CELL), Color(1, 1, 1, 0.022), 1.0)
	_draw_paths()
	_draw_blocked()
	_draw_links()
	_draw_ranges()
	_draw_towers()
	_draw_enemies()
	_draw_particles()
	_draw_effects()
	_draw_floaters()
	_draw_boss_and_banner()
	if hit_flash > 0.0:
		var a: float = clampf(hit_flash / 0.5, 0.0, 1.0) * 0.16
		draw_rect(Rect2(0, 0, BOARD_W, VH), Color(0.9, 0.2, 0.25, a))
		draw_rect(Rect2(0, 0, BOARD_W, 14), Color(0.9, 0.2, 0.25, a * 2.0))


func _draw_paths() -> void:
	for ri in range(2):
		var pts: PackedVector2Array = core.route_points(ri)
		if pts.size() < 2:
			continue
		var lane_col: Color = c_gold if ri == 0 else c_teal
		draw_polyline(pts, Color(0.035, 0.03, 0.025, 0.95), 44.0, true)
		for p in pts:
			draw_circle(p, 22.0, Color(0.035, 0.03, 0.025, 0.95))
		draw_polyline(pts, c_path, 34.0, true)
		for p in pts:
			draw_circle(p, 17.0, c_path)
		draw_polyline(pts, Color("#4a3a27"), 27.0, true)
		for p in pts:
			draw_circle(p, 13.5, Color("#4a3a27"))
		for si in range(pts.size() - 1):
			draw_dashed_line(pts[si], pts[si + 1], Color(lane_col.r, lane_col.g, lane_col.b, 0.2), 2.0, 10.0)
		# entry portal on the left edge
		var entry: Vector2 = Vector2(0.0, pts[0].y)
		for k in range(4):
			draw_arc(entry, 27.0 - float(k) * 5.5, 0, TAU, 28, Color(lane_col.r, lane_col.g, lane_col.b, 0.09 + float(k) * 0.045), 2.2, true)
		draw_circle(entry, 4.0, lane_col)
		_tx("A" if ri == 0 else "B", 10, pts[0].y - 20, 13, Color(lane_col.r, lane_col.g, lane_col.b, 0.9))
		_tx("ENTRY", 10, pts[0].y - 9, 8, Color(lane_col.r, lane_col.g, lane_col.b, 0.55))
		# chevrons along the tunnel
		var total: float = core.route_length(ri)
		var dd: float = 46.0
		while dd < total - 34.0:
			var a: Vector2 = core._sample_route(ri, dd)
			var b: Vector2 = core._sample_route(ri, dd + 8.0)
			var dirv: Vector2 = (b - a).normalized()
			var nrm: Vector2 = Vector2(-dirv.y, dirv.x)
			var tip: Vector2 = a + dirv * 5.0
			draw_polyline(PackedVector2Array([a - dirv * 2.0 + nrm * 4.5, tip, a - dirv * 2.0 - nrm * 4.5]), Color(lane_col.r, lane_col.g, lane_col.b, 0.24), 1.5, true)
			dd += 58.0
	# vein heart at the right board edge
	var pulse: float = 0.5 + 0.5 * sin(anim * 2.2)
	for k in range(5):
		draw_circle(HEART_POS, 22.0 + float(k) * 9.0 + pulse * 4.0, Color(0.69, 0.55, 0.94, 0.026))
	var s: float = 1.0 + 0.05 * pulse
	draw_circle(HEART_POS + Vector2(-9, -8) * s, 11.0 * s, c_violet)
	draw_circle(HEART_POS + Vector2(9, -8) * s, 11.0 * s, c_violet)
	draw_colored_polygon(PackedVector2Array([HEART_POS + Vector2(-19.5, -2.5) * s, HEART_POS + Vector2(19.5, -2.5) * s, HEART_POS + Vector2(0, 21) * s]), c_violet)
	draw_circle(HEART_POS + Vector2(-11, -12) * s, 3.0, Color(1, 0.92, 1.0, 0.7))
	_tx("VEIN", HEART_POS.x, HEART_POS.y - 42, 10, Color(0.78, 0.68, 0.98, 0.75), 1)
	_tx("HEART", HEART_POS.x, HEART_POS.y - 30, 10, Color(0.78, 0.68, 0.98, 0.75), 1)


func _draw_blocked() -> void:
	for key in core.blocked_cells().keys():
		var c: Vector2i = key
		var ctr: Vector2 = _cc(c)
		var h: float = _hash01(float(c.x * 7 + c.y * 13))
		draw_circle(ctr + Vector2(0, 9), 15.0, Color(0, 0, 0, 0.32))
		var pts: Array = []
		for i in range(6):
			var ang: float = TAU * float(i) / 6.0 + h * 2.0
			var rad: float = 12.0 + 4.0 * _hash01(float(c.x * 3 + c.y * 5 + i))
			pts.append(ctr + Vector2(cos(ang), sin(ang) * 0.8) * rad)
		draw_colored_polygon(PackedVector2Array(pts), Color("#232a35"))
		var pts2: Array = []
		for i in range(5):
			var ang2: float = TAU * float(i) / 5.0 + h * 1.3
			pts2.append(ctr + Vector2(-2, -3) + Vector2(cos(ang2), sin(ang2) * 0.7) * 8.0)
		draw_colored_polygon(PackedVector2Array(pts2), Color("#313b4a"))
		if h > 0.42:
			draw_circle(ctr + Vector2(5, -5), 2.2, Color(c_violet.r, c_violet.g, c_violet.b, 0.8))
			draw_circle(ctr + Vector2(-6, 3), 1.5, Color(c_teal.r, c_teal.g, c_teal.b, 0.7))
		else:
			draw_circle(ctr + Vector2(3, -6), 1.6, Color(c_gold.r, c_gold.g, c_gold.b, 0.55))


func _draw_links() -> void:
	for ln in core.links:
		var a: int = int(ln[0])
		var b: int = int(ln[1])
		var ta: Dictionary = core.get_tower(a)
		var tb: Dictionary = core.get_tower(b)
		if ta.is_empty() or tb.is_empty():
			continue
		var pa: Vector2 = ta["pos"]
		var pb: Vector2 = tb["pos"]
		var mid: Vector2 = (pa + pb) * 0.5
		var dv: Vector2 = pb - pa
		var nrm: Vector2 = Vector2(-dv.y, dv.x)
		if nrm.length() > 0.001:
			nrm = nrm.normalized()
		var bend: float = 13.0 if ((a + b) % 2 == 0) else -13.0
		var ctrl: Vector2 = mid + nrm * bend
		var prev: Vector2 = pa
		for k in range(1, 17):
			var f: float = float(k) / 16.0
			var q: Vector2 = _qbez(pa, ctrl, pb, f)
			draw_line(prev, q, Color(c_teal.r, c_teal.g, c_teal.b, 0.32), 2.2, true)
			prev = q
		var tt: float = fposmod(anim * 0.3 + float((a * 7 + b) % 10) * 0.1, 1.0)
		var dot: Vector2 = _qbez(pa, ctrl, pb, tt)
		draw_circle(dot, 6.5, Color(c_teal.r, c_teal.g, c_teal.b, 0.16))
		draw_circle(dot, 3.0, Color(c_teal.r, c_teal.g, c_teal.b, 0.92))


func _draw_range_circle(ctr: Vector2, rad: float, col: Color, fill_a: float) -> void:
	draw_circle(ctr, rad, Color(col.r, col.g, col.b, fill_a * 0.32))
	draw_arc(ctr, rad, 0, TAU, 72, Color(col.r, col.g, col.b, 0.62), 1.6, true)
	draw_arc(ctr, rad - 4.0, 0, TAU, 72, Color(col.r, col.g, col.b, 0.18), 1.0, true)


func _draw_link_zone(center_cell: Vector2i) -> void:
	var x0: float = float(center_cell.x - 2) * CELL
	var y0: float = float(center_cell.y - 2) * CELL
	var rect: Rect2 = Rect2(x0, y0, CELL * 5.0, CELL * 5.0)
	draw_rect(rect, Color(c_teal.r, c_teal.g, c_teal.b, 0.055))
	draw_rect(rect, Color(c_teal.r, c_teal.g, c_teal.b, 0.3), false, 1.2)
	_tx("LINK RANGE 2", rect.position.x + 6.0, rect.position.y + 14.0, 10, Color(c_teal.r, c_teal.g, c_teal.b, 0.7))


func _draw_ranges() -> void:
	if selected_kind != "" and core.is_buildable(hover_cell):
		var def: Dictionary = core.tower_defs[selected_kind]
		var rad: float = float(def.get("range", 0.0)) * CELL
		if rad > 0.0:
			_draw_range_circle(_cc(hover_cell), rad, _kind_color(selected_kind), 0.17)
		if selected_kind == "mycore":
			_draw_link_zone(hover_cell)
	if selected_tower >= 0:
		var t: Dictionary = core.get_tower(selected_tower)
		if not t.is_empty():
			var eff: Dictionary = t["eff"]
			var rad2: float = float(eff["range_px"])
			if rad2 > 0.0:
				_draw_range_circle(t["pos"], rad2, _kind_color(str(t["kind"])), 0.22)
			_draw_link_zone(t["cell"])
	# ghost tower preview
	if selected_kind != "" and core.is_buildable(hover_cell) and not bool(core.paused):
		var gp: Vector2 = _cc(hover_cell)
		draw_circle(gp, 20.0, Color(0.45, 0.88, 0.75, 0.13))
		_draw_tower_body(selected_kind, gp, 1, 0.62)
		draw_arc(gp, 21.0, 0, TAU, 32, Color(0.45, 0.88, 0.75, 0.7), 1.6, true)


func _draw_towers() -> void:
	for t in core.towers:
		var pos: Vector2 = t["pos"]
		_draw_tower_body(str(t["kind"]), pos, int(t["level"]), 1.0)
		var lvl: int = int(t["level"])
		for i in range(3):
			var px: float = pos.x - 8.0 + float(i) * 8.0
			var pip: Color = c_gold if i < lvl else Color(1, 1, 1, 0.13)
			draw_circle(Vector2(px, pos.y + 22.0), 2.1, pip)
		if int(t["id"]) == selected_tower:
			draw_arc(pos, 21.5, 0, TAU, 32, Color(c_gold.r, c_gold.g, c_gold.b, 0.85 + 0.1 * sin(anim * 4.0)), 2.0, true)
		elif int(t["id"]) == int(core.tower_id_at(hover_cell)):
			draw_arc(pos, 21.5, 0, TAU, 32, Color(c_text.r, c_text.g, c_text.b, 0.45), 1.4, true)


func _draw_tower_body(kind: String, pos: Vector2, level: int, alpha: float) -> void:
	draw_circle(pos + Vector2(0, 5), 16.0, Color(0, 0, 0, 0.32 * alpha))
	draw_circle(pos, 16.0, Color(0.07, 0.09, 0.12, 0.92 * alpha))
	draw_arc(pos, 16.0, 0, TAU, 32, Color(0.23, 0.28, 0.36, alpha), 1.5, true)
	match kind:
		"lantern":
			var glow: float = 0.8 + 0.2 * sin(anim * 3.0 + pos.x * 0.05)
			draw_circle(pos + Vector2(0, -5), 11.0 + 2.0 * glow, Color(1.0, 0.78, 0.36, 0.1 * alpha))
			draw_line(pos + Vector2(0, 10), pos + Vector2(0, 0), Color(0.78, 0.72, 0.58, alpha), 4.0, true)
			draw_colored_polygon(_semi(pos + Vector2(0, -2), 13.0, 10.0, PI, TAU, 16), Color(0.9, 0.6, 0.22, alpha))
			draw_colored_polygon(_semi(pos + Vector2(-1.5, -3.5), 8.6, 5.6, PI + 0.25, TAU - 0.5, 12), Color(1.0, 0.82, 0.48, 0.8 * alpha))
			draw_line(pos + Vector2(-10.5, -2), pos + Vector2(10.5, -2), Color(0.46, 0.28, 0.12, alpha), 2.0, true)
			draw_circle(pos + Vector2(0, 3), 3.0, Color(1.0, 0.9, 0.6, 0.9 * alpha))
		"briar":
			for i in range(8):
				var ang: float = TAU * float(i) / 8.0 + 0.3 + 0.1 * sin(anim * 1.7 + float(i))
				var tip: Vector2 = pos + Vector2(cos(ang), sin(ang)) * 15.0
				var side: Vector2 = pos + Vector2(cos(ang + 1.2), sin(ang + 1.2)) * 6.0
				var side2: Vector2 = pos + Vector2(cos(ang - 1.2), sin(ang - 1.2)) * 6.0
				draw_colored_polygon(PackedVector2Array([side, tip, side2]), Color(0.72, 0.28, 0.46, 0.9 * alpha))
			draw_circle(pos, 6.5, Color(0.16, 0.22, 0.16, 0.95 * alpha))
			draw_circle(pos, 3.4, Color(0.66, 0.9, 0.38, alpha))
			draw_circle(pos + Vector2(-3, -4), 1.4, Color(0.85, 0.98, 0.42, alpha))
		"rimecap":
			draw_circle(pos, 15.5, Color(0.35, 0.68, 0.8, 0.12 * alpha))
			draw_line(pos + Vector2(0, 10), pos + Vector2(0, 0), Color(0.62, 0.75, 0.82, alpha), 4.0, true)
			draw_colored_polygon(_semi(pos + Vector2(0, -2), 12.0, 10.0, PI, TAU, 16), Color(0.55, 0.82, 0.93, alpha))
			draw_colored_polygon(_semi(pos + Vector2(-1, -3), 8.0, 5.2, PI + 0.3, TAU - 0.4, 12), Color(0.82, 0.95, 1.0, 0.85 * alpha))
			draw_circle(pos + Vector2(-4, -6), 1.8, Color(1, 1, 1, 0.8 * alpha))
			draw_circle(pos + Vector2(4, -4), 1.4, Color(1, 1, 1, 0.7 * alpha))
			draw_circle(pos + Vector2(0, -9), 1.2, Color(1, 1, 1, 0.7 * alpha))
			for i in range(3):
				var ang2: float = anim * 0.8 + TAU * float(i) / 3.0
				draw_circle(pos + Vector2(cos(ang2), sin(ang2) * 0.5) * 17.5, 1.8, Color(0.8, 0.96, 1.0, 0.8 * alpha))
		"mycore":
			var pulse: float = 0.5 + 0.5 * sin(anim * 2.6 + pos.x * 0.03)
			for k in range(3):
				draw_arc(pos, 6.0 + float(k) * 4.5 + pulse * 1.5, 0, TAU, 28, Color(0.72, 0.46, 0.94, (0.75 - float(k) * 0.2) * alpha), 2.0, true)
			draw_circle(pos, 5.0 + pulse, Color(0.95, 0.65, 1.0, alpha))
			draw_circle(pos, 2.2, Color(1, 0.96, 1, alpha))
			for i in range(3):
				var ang3: float = -anim * 1.4 + TAU * float(i) / 3.0
				draw_circle(pos + Vector2(cos(ang3), sin(ang3)) * 14.5, 2.2, Color(0.86, 0.66, 1.0, 0.9 * alpha))


func _draw_enemies() -> void:
	for e in core.enemies:
		if bool(e.get("dead", false)):
			continue
		_draw_enemy(e)


func _draw_enemy(e: Dictionary) -> void:
	var p: Vector2 = e["pos"]
	var kind: String = str(e["kind"])
	var def: Dictionary = core.enemy_defs[kind]
	var rad: float = float(def.get("radius", 9.0))
	var lane_col: Color = c_gold if int(e["route"]) == 0 else c_teal
	var dd: float = float(e["dist"])
	var pprev: Vector2 = core._sample_route(int(e["route"]), maxf(0.0, dd - 6.0))
	var dirv: Vector2 = p - pprev
	if dirv.length() < 0.001:
		dirv = Vector2.RIGHT
	dirv = dirv.normalized()
	var nrm: Vector2 = Vector2(-dirv.y, dirv.x)
	# lane chevron
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, rad + 8.0) + Vector2(-3.5, 0), p + Vector2(0, rad + 8.0) + Vector2(0, 3.5), p + Vector2(0, rad + 8.0) + Vector2(3.5, 0)]), Color(lane_col.r, lane_col.g, lane_col.b, 0.55))
	draw_circle(p + Vector2(0, rad * 0.55), rad * 0.85, Color(0, 0, 0, 0.32))
	match kind:
		"grub":
			draw_circle(p - dirv * 6.0, 6.8, Color(0.5, 0.66, 0.32))
			draw_circle(p, 6.6, Color(0.62, 0.82, 0.42))
			draw_circle(p + dirv * 5.5, 5.4, Color(0.74, 0.9, 0.5))
			draw_circle(p + dirv * 5.5 + nrm * 2.4 + dirv * 1.5, 1.25, Color(0.1, 0.13, 0.08))
			draw_circle(p + dirv * 5.5 - nrm * 2.4 + dirv * 1.5, 1.25, Color(0.1, 0.13, 0.08))
		"skitter":
			var facing: Vector2 = p + dirv * 4.0
			draw_circle(p - dirv * 9.0, 1.6, Color(0.95, 0.83, 0.4, 0.4))
			draw_circle(p - dirv * 13.0, 1.2, Color(0.95, 0.83, 0.4, 0.22))
			draw_colored_polygon(PackedVector2Array([facing + dirv * 7.5, facing + nrm * 5.5, facing - dirv * 9.5, facing - nrm * 5.5]), Color(0.94, 0.82, 0.4))
			draw_colored_polygon(PackedVector2Array([facing + dirv * 4.0, facing + nrm * 2.6, facing - dirv * 5.0, facing - nrm * 2.6]), Color(1.0, 0.93, 0.62))
			draw_circle(facing + dirv * 3.2 + nrm * 2.2, 1.2, Color(0.16, 0.1, 0.05))
			draw_circle(facing + dirv * 3.2 - nrm * 2.2, 1.2, Color(0.16, 0.1, 0.05))
		"shellback":
			var ang0: float = atan2(dirv.y, dirv.x)
			var hexp: PackedVector2Array = PackedVector2Array()
			for i in range(6):
				var a: float = ang0 + TAU * float(i) / 6.0
				hexp.append(p + Vector2(cos(a), sin(a)) * 12.5)
			draw_colored_polygon(hexp, Color(0.7, 0.46, 0.35))
			var hexp2: PackedVector2Array = PackedVector2Array()
			for i in range(6):
				var a2: float = ang0 + 0.35 + TAU * float(i) / 6.0
				hexp2.append(p + Vector2(cos(a2), sin(a2)) * 7.6)
			draw_colored_polygon(hexp2, Color(0.82, 0.62, 0.45))
			draw_line(p - nrm * 9.0 + dirv * 2.0, p + nrm * 9.0 + dirv * 2.0, Color(0.42, 0.24, 0.18, 0.8), 1.6, true)
			draw_circle(p + dirv * 11.5, 3.6, Color(0.86, 0.7, 0.52))
			draw_circle(p + dirv * 12.5 + nrm * 1.6, 1.1, Color(0.15, 0.08, 0.06))
			draw_circle(p + dirv * 12.5 - nrm * 1.6, 1.1, Color(0.15, 0.08, 0.06))
		"matriarch":
			var pulse: float = 0.5 + 0.5 * sin(anim * 3.2)
			draw_circle(p, 27.0 + pulse * 4.0, Color(0.8, 0.3, 0.55, 0.12))
			for i in range(6):
				var ta: float = atan2(-dirv.y, -dirv.x) + float(i - 2) * 0.34
				var endp: Vector2 = p + Vector2(cos(ta), sin(ta)) * (24.0 + 4.0 * sin(anim * 2.0 + float(i)))
				draw_line(p, endp, Color(0.62, 0.28, 0.5, 0.7), 3.0, true)
			var crown: PackedVector2Array = PackedVector2Array()
			for i in range(24):
				var a3: float = TAU * float(i) / 24.0
				var rr: float = 22.0 if i % 2 == 0 else 15.5
				crown.append(p + Vector2(cos(a3), sin(a3)) * rr)
			draw_colored_polygon(crown, Color(0.78, 0.3, 0.56))
			draw_circle(p, 13.5, Color(0.45, 0.16, 0.33))
			draw_circle(p, 8.5, Color(0.9, 0.36, 0.62))
			draw_circle(p + dirv * 3.0, 4.2, Color(1.0, 0.84, 0.45))
			draw_circle(p + dirv * 4.2, 1.8, Color(0.2, 0.05, 0.1))
	# chill aura tint
	if float(e.get("slow", 0.0)) > 0.01:
		var sa: float = 0.3 + 0.45 * float(e["slow"])
		draw_arc(p, rad + 6.0, 0, TAU, 26, Color(0.65, 0.9, 1.0, sa), 2.0, true)
		draw_circle(p + Vector2(-rad, rad * 0.6), 1.8, Color(0.8, 0.95, 1.0, 0.75))
		draw_circle(p + Vector2(rad, -rad * 0.4), 1.4, Color(0.8, 0.95, 1.0, 0.65))
	# hp bar
	var maxhp: float = float(e["max_hp"])
	var hp: float = float(e["hp"])
	if hp < maxhp - 0.01 or kind == "shellback" or kind == "matriarch":
		var bw: float = 44.0 if kind == "matriarch" else (27.0 if kind == "shellback" else 20.0)
		var bx: float = p.x - bw * 0.5
		var by: float = p.y - rad - 11.0
		draw_rect(Rect2(bx - 1.0, by - 1.0, bw + 2.0, 5.0), Color(0, 0, 0, 0.72))
		var frac: float = clampf(hp / maxhp, 0.0, 1.0)
		var hcol: Color = Color(0.46, 0.83, 0.42)
		if frac <= 0.25:
			hcol = Color(0.9, 0.36, 0.36)
		elif frac <= 0.5:
			hcol = Color(0.95, 0.75, 0.3)
		draw_rect(Rect2(bx, by, bw * frac, 3.0), hcol)


func _draw_particles() -> void:
	for pa in _particles:
		var k: float = clampf(float(pa["t"]) / float(pa["life"]), 0.0, 1.0)
		var col: Color = pa["col"]
		draw_circle(pa["pos"], float(pa["r"]) * (1.0 - 0.4 * k), Color(col.r, col.g, col.b, (1.0 - k) * 0.85))


func _draw_effects() -> void:
	for fx in _effects:
		var k: float = clampf(float(fx["t"]) / float(fx["life"]), 0.0, 1.0)
		var a: float = 1.0 - k
		match str(fx["type"]):
			"shot":
				var from: Vector2 = fx["from"]
				var to: Vector2 = fx["to"]
				var col: Color = Color(1.0, 0.82, 0.45) if str(fx["kind"]) == "lantern" else Color(0.74, 0.95, 0.5)
				draw_line(from, to, Color(col.r, col.g, col.b, 0.75 * a), 2.4, true)
				draw_circle(to, 2.0 + 4.0 * k, Color(col.r, col.g, col.b, 0.6 * a))
				var splash: float = float(fx["splash"])
				if splash > 0.0:
					draw_arc(to, splash * (0.45 + 0.55 * k), 0, TAU, 28, Color(col.r, col.g, col.b, 0.5 * a), 1.6, true)
			"kill":
				draw_arc(fx["pos"], 8.0 + 26.0 * k, 0, TAU, 24, Color(0.85, 0.95, 0.65, 0.55 * a), 2.0, true)
			"leak":
				draw_arc(fx["pos"], 22.0 + 60.0 * k, 0, TAU, 32, Color(0.95, 0.3, 0.35, 0.75 * a), 3.0, true)
			"ring":
				var rc: Color = fx["col"]
				draw_arc(fx["pos"], lerpf(float(fx["r0"]), float(fx["r1"]), k), 0, TAU, 28, Color(rc.r, rc.g, rc.b, 0.8 * a), 2.2, true)
			"burst":
				var ctr: Vector2 = Vector2(470, 360)
				draw_arc(ctr, 40.0 + 560.0 * k, 0, TAU, 64, Color(0.55, 0.95, 0.72, 0.55 * a), 6.0 * (1.0 - 0.5 * k), true)
				draw_arc(ctr, 20.0 + 420.0 * k, 0, TAU, 64, Color(0.85, 1.0, 0.72, 0.35 * a), 2.5, true)
				draw_rect(Rect2(0, 0, BOARD_W, VH), Color(0.5, 0.85, 0.55, 0.07 * a))
			"mend":
				for i in range(6):
					var ang: float = -PI * 0.5 + (float(i) - 2.5) * 0.3
					var rp: Vector2 = Vector2(fx["pos"]) + Vector2(cos(ang), sin(ang)) * (20.0 + 46.0 * k)
					draw_arc(rp, 7.0 + 6.0 * k, 0, TAU, 16, Color(0.62, 0.92, 0.55, 0.7 * a), 2.0, true)


func _draw_floaters() -> void:
	for fl in _floaters:
		var k: float = clampf(float(fl["t"]) / float(fl["life"]), 0.0, 1.0)
		var col: Color = fl["col"]
		var p2: Vector2 = fl["pos"] + Vector2(0, -30.0 * k)
		_tx(str(fl["text"]), p2.x, p2.y, int(fl["size"]), Color(col.r, col.g, col.b, (1.0 - k * k) * 0.95), 1)


func _draw_boss_and_banner() -> void:
	for e in core.enemies:
		if bool(e.get("dead", false)):
			continue
		if str(e["kind"]) == "matriarch":
			var frac: float = clampf(float(e["hp"]) / float(e["max_hp"]), 0.0, 1.0)
			draw_rect(Rect2(298, 8, 364, 32), Color(0.05, 0.04, 0.08, 0.88))
			draw_rect(Rect2(298, 8, 364, 32), Color(0.9, 0.42, 0.68, 0.7), false, 1.5)
			draw_rect(Rect2(303, 26, 354.0 * frac, 8), Color(0.9, 0.42, 0.68, 0.95))
			_tx("BLIGHT MATRIARCH", 480, 22, 11, Color(1.0, 0.86, 0.92, 0.95), 1)
			break
	if banner_t > 0.0:
		var a: float = clampf(banner_t / 0.5, 0.0, 1.0)
		var yb: float = 98.0 if _boss_alive() else 66.0
		var w: float = _tw(banner, 25)
		draw_rect(Rect2(480.0 - w * 0.5 - 24.0, yb - 28.0, w + 48.0, 40.0), Color(0.03, 0.035, 0.05, 0.74 * a))
		draw_line(Vector2(480.0 - w * 0.5 - 24.0, yb - 28.0), Vector2(480.0 + w * 0.5 + 24.0, yb - 28.0), Color(c_gold.r, c_gold.g, c_gold.b, 0.65 * a), 1.6, true)
		_tx(banner, 480, yb, 25, Color(c_gold.r, c_gold.g, c_gold.b, a), 1)


func _boss_alive() -> bool:
	for e in core.enemies:
		if not bool(e.get("dead", false)) and str(e["kind"]) == "matriarch":
			return true
	return false


func _draw_toast() -> void:
	if toast_t <= 0.0 or toast_text == "":
		return
	var a: float = clampf(toast_t / 0.35, 0.0, 1.0)
	var w: float = _tw(toast_text, 15)
	var x: float = 480.0
	var y: float = 698.0
	draw_rect(Rect2(x - w * 0.5 - 18.0, y - 21.0, w + 36.0, 30.0), Color(0.03, 0.04, 0.055, 0.86 * a))
	draw_rect(Rect2(x - w * 0.5 - 18.0, y - 21.0, w + 36.0, 30.0), Color(c_gold.r, c_gold.g, c_gold.b, 0.35 * a), false, 1.0)
	_tx(toast_text, x, y - 1.0, 15, Color(c_text.r, c_text.g, c_text.b, a), 1)


func _draw_pause_overlay() -> void:
	draw_rect(Rect2(0, 0, VW, VH), Color(0.02, 0.02, 0.04, 0.62))
	_tx("P A U S E D", 640, 330, 58, c_gold, 1)
	_tx("SPACE  —  resume        R  —  restart", 640, 380, 17, c_text, 1)
	_tx("The mycelium waits.", 640, 414, 14, c_muted, 1)


# ================================================================= SIDEBAR
func _draw_sidebar() -> void:
	draw_rect(Rect2(SB_X, 0, SB_W, VH), c_panel)
	for i in range(14):
		var f: float = float(i) / 13.0
		draw_rect(Rect2(SB_X, float(i) * 26.0, 3.0, 27.0), Color(0.45, 0.36, 0.62, 0.25 * (1.0 - f)))
	draw_line(Vector2(SB_X, 0), Vector2(SB_X, VH), c_line, 1.0)
	# header
	_tx("GILLWARDEN", SB_L, 36, 27, c_text)
	_tx("LANTERNS OF THE HOLLOW VEIN", SB_L + 1, 50, 9, c_muted)
	_tx("v1.0", SB_R, 30, 10, c_dim, 2)
	# --- resource chips
	_chip(Rect2(SB_L, 60, 90, 38), "GOLD", _fmt(int(core.gold)), c_gold)
	_chip(Rect2(SB_L + 95, 60, 90, 38), "VEIN", "%d/%d" % [core.integrity, core.max_integrity],
			c_red if core.integrity <= core.max_integrity / 3 else c_teal)
	var wn: int = mini(core.wave_index + 1, core.waves.size())
	_chip(Rect2(SB_L + 190, 60, 98, 38), "WAVE", "%d/%d" % [wn, core.waves.size()], c_text)
	# --- phase strip
	var ptxt: String = ""
	var pcol: Color = c_teal
	if str(core.phase) == "prep":
		ptxt = "PREP  %.1fs   ·   N calls the wave (+%dg)" % [core.prep_remaining, int(floor(core.prep_remaining))]
		pcol = c_gold
	elif str(core.phase) == "combat":
		var alive: int = 0
		for e in core.enemies:
			if not bool(e.get("dead", false)):
				alive += 1
		ptxt = "COMBAT   ·   %d worms in the mine   ·   %d queued" % [alive, core.wave_queue.size()]
		pcol = c_teal
	else:
		ptxt = "THE VEIN IS STILL"
	_tx(ptxt, SB_L, 119, 11, pcol)
	draw_rect(Rect2(SB_L, 126, SB_WD, 3), Color(1, 1, 1, 0.07))
	if str(core.phase) == "prep":
		var total_prep: float = float(core.economy_cfg.get("prep_time", 10.0))
		var prog: float = clampf(1.0 - core.prep_remaining / maxf(0.01, total_prep), 0.0, 1.0)
		draw_rect(Rect2(SB_L, 126, SB_WD * prog, 3), c_gold)
	elif str(core.phase) == "combat":
		var wave_def: Dictionary = core.waves[mini(core.wave_index, core.waves.size() - 1)] if core.waves.size() > 0 else {}
		var tot: int = 0
		for g in wave_def.get("groups", []):
			tot += int(g.get("count", 0))
		var remain: int = core.wave_queue.size() + 0  # queued + alive counted loosely
		var prog2: float = clampf(1.0 - float(remain) / float(maxi(1, tot)), 0.0, 1.0)
		draw_rect(Rect2(SB_L, 126, SB_WD * prog2, 3), c_teal)
	draw_line(Vector2(SB_L, 138), Vector2(SB_R, 138), c_line, 1.0)
	# --- shop
	_tx("MYCELIUM SHOP", SB_L, 154, 10, c_gold)
	_tx("1 – 4", SB_R, 154, 9, c_dim, 2)
	for i in range(core.tower_order.size()):
		_draw_shop_button(i, str(core.tower_order[i]))
	draw_line(Vector2(SB_L, 400), Vector2(SB_R, 400), c_line, 1.0)
	# --- inspector
	_tx("INSPECTOR", SB_L, 418, 10, c_gold)
	var tt: Dictionary = core.get_tower(selected_tower) if selected_tower >= 0 else {}
	if tt.is_empty():
		_draw_next_wave_box()
	else:
		_draw_inspector(tt)
	draw_line(Vector2(SB_L, 584), Vector2(SB_R, 584), c_line, 1.0)
	# --- skills
	_tx("VEIN ARTS", SB_L, 599, 10, c_gold)
	_tx("Q  /  E", SB_R, 599, 9, c_dim, 2)
	_draw_skill_button(0, "burst", str(core.skills_cfg.get("burst", {}).get("name", "Spore Burst")), "Q", core.burst_cd)
	_draw_skill_button(1, "mend", str(core.skills_cfg.get("mend", {}).get("name", "Vein Mend")), "E", core.mend_cd)
	# --- bottom buttons
	_small_button(speed_rect, "SPEED ×%d" % int(speeds[speed_level]), c_text, false)
	_small_button(pause_rect, "RESUME" if bool(core.paused) else "PAUSE", c_text, bool(core.paused))
	_small_button(restart_rect, "RESTART", c_text, false)
	# --- hints
	_tx("1-4 shop · U upgrade · X sell · T target · Q/E arts", SB_L, 699, 8, c_dim)
	_tx("N call wave · TAB speed · SPACE pause · R restart · F2 demo", SB_L, 712, 8, c_dim)
	_tx("H  field notes", SB_R, 712, 8, c_dim, 2)


func _chip(rect: Rect2, label: String, value: String, value_col: Color) -> void:
	draw_rect(rect, c_panel2)
	draw_rect(rect, c_line, false, 1.0)
	_tx(label, rect.position.x + 8, rect.position.y + 13, 8, c_dim)
	_tx(value, rect.position.x + 8, rect.position.y + 32, 18, value_col)


func _draw_shop_button(i: int, kind: String) -> void:
	var rect: Rect2 = shop_rects[i]
	var def: Dictionary = core.tower_defs[kind]
	var cost: int = int(def.get("cost", 0))
	var afford: bool = int(core.gold) >= cost
	var selected: bool = selected_kind == kind
	var hover: bool = rect.has_point(get_local_mouse_position())
	var bg: Color = c_panel2
	if selected:
		bg = Color("#222c3b")
	elif hover:
		bg = Color("#1a2230")
	draw_rect(rect, bg)
	draw_rect(rect, c_gold if selected else (Color(0.45, 0.5, 0.58, 0.55) if hover else c_line), false, 2.0 if selected else 1.0)
	# hotkey badge
	draw_rect(Rect2(rect.position.x + 7, rect.position.y + 7, 18, 18), Color(1, 1, 1, 0.06))
	draw_rect(Rect2(rect.position.x + 7, rect.position.y + 7, 18, 18), Color(1, 1, 1, 0.16), false, 1.0)
	_tx(str(i + 1), rect.position.x + 16, rect.position.y + 21, 11, c_text, 1)
	# mini tower glyph
	var kc: Color = _kind_color(kind)
	draw_circle(Vector2(rect.position.x + 48, rect.position.y + 30), 16.0, Color(kc.r, kc.g, kc.b, 0.09))
	_draw_shop_glyph(kind, Vector2(rect.position.x + 48, rect.position.y + 30), kc)
	var name_col: Color = c_text if afford else c_dim
	_tx(str(def.get("name", kind)), rect.position.x + 70, rect.position.y + 24, 13, name_col)
	_tx("%dg" % cost, rect.end.x - 9, rect.position.y + 24, 14, c_gold if afford else c_red, 2)
	var stat: String = ""
	match kind:
		"lantern":
			stat = "DMG %d · RNG %.1f · %.2fs" % [int(def.get("damage", 0)), float(def.get("range", 0)), float(def.get("interval", 0))]
		"briar":
			stat = "DMG %d · RNG %.1f · SPLASH %.1f" % [int(def.get("damage", 0)), float(def.get("range", 0)), float(def.get("splash", 0))]
		"rimecap":
			stat = "SLOW %d%% · RNG %.1f · AURA" % [int(round(float(def.get("slow", 0)) * 100.0)), float(def.get("range", 0))]
		"mycore":
			stat = "SUPPORT · NO ATTACK · LINK BOOST"
	_tx(stat, rect.position.x + 70, rect.position.y + 42, 9, c_muted)
	if selected:
		_tx("▶", rect.end.x - 8, rect.position.y + 43, 10, c_gold, 2)


func _draw_shop_glyph(kind: String, pos: Vector2, kc: Color) -> void:
	match kind:
		"lantern":
			draw_line(pos + Vector2(0, 9), pos + Vector2(0, 1), Color(0.78, 0.72, 0.58, 0.85), 3.0, true)
			draw_colored_polygon(_semi(pos + Vector2(0, 0), 11.0, 9.0, PI, TAU, 12), kc)
			draw_circle(pos + Vector2(0, 3), 2.4, Color(1.0, 0.92, 0.65))
		"briar":
			for i in range(6):
				var ang: float = TAU * float(i) / 6.0
				draw_line(pos, pos + Vector2(cos(ang), sin(ang)) * 12.0, kc, 3.0, true)
			draw_circle(pos, 3.2, Color(0.85, 0.95, 0.5))
		"rimecap":
			draw_line(pos + Vector2(0, 9), pos + Vector2(0, 1), Color(0.62, 0.75, 0.82, 0.85), 3.0, true)
			draw_colored_polygon(_semi(pos + Vector2(0, 0), 10.5, 9.0, PI, TAU, 12), kc)
			draw_circle(pos + Vector2(-3, -4), 1.4, Color(1, 1, 1, 0.85))
			draw_circle(pos + Vector2(3, -2), 1.2, Color(1, 1, 1, 0.8))
		"mycore":
			draw_arc(pos, 11.0, 0, TAU, 20, kc, 2.0, true)
			draw_arc(pos, 7.0, 0, TAU, 20, Color(kc.r, kc.g, kc.b, 0.65), 2.0, true)
			draw_circle(pos, 3.4, Color(1.0, 0.9, 1.0, 0.95))


func _draw_next_wave_box() -> void:
	var x: float = SB_L
	var y: float = 428.0
	draw_rect(Rect2(x, y, SB_WD, 146.0), c_panel2)
	draw_rect(Rect2(x, y, SB_WD, 146.0), c_line, false, 1.0)
	if core.waves.size() == 0:
		return
	var wi: int = mini(core.wave_index, core.waves.size() - 1)
	var wave: Dictionary = core.waves[wi]
	var in_combat: bool = str(core.phase) == "combat"
	_tx(("WAVE %d — " % (wi + 1)) + str(wave.get("label", "")).to_upper(), x + 10, y + 20, 12, c_gold)
	_tx("+%dg" % int(wave.get("reward", 0)), x + SB_WD - 10, y + 20, 10, c_teal, 2)
	var counts: Dictionary = {}
	for g in wave.get("groups", []):
		var k: String = str(g.get("kind", "grub"))
		counts[k] = int(counts.get(k, 0)) + int(g.get("count", 0))
	var order: Array = core.enemy_order
	var body: String = ""
	for ek in order:
		if counts.has(ek):
			var ed: Dictionary = core.enemy_defs[ek]
			body += "%s ×%d   " % [str(ed.get("name", ek)), int(counts[ek])]
	# compact composition wrapped over up to 2 lines
	var lines: Array = _wrap(body.strip_edges(), 10, SB_WD - 20.0)
	for li in range(mini(2, lines.size())):
		_tx(str(lines[li]), x + 10, y + 40 + float(li) * 14.0, 10, c_text)
	var hint0: String = "Click a shop card, then a free cell." if not in_combat else "Click a tower to inspect or upgrade it."
	_tx(hint0, x + 10, y + 76.0, 9, c_muted)
	_tx("Links: up to 2 per tower, within 2 cells (Chebyshev).", x + 10, y + 90.0, 9, c_muted)
	_tx("+15% dmg per link. A linked Mycore adds boost.", x + 10, y + 104.0, 9, c_muted)
	_tx("Early call bonus: +1 gold per prep second left.", x + 10, y + 118.0, 9, c_muted)


func _draw_inspector(t: Dictionary) -> void:
	var x: float = SB_L
	var y: float = 428.0
	var kind: String = str(t["kind"])
	var def: Dictionary = core.tower_defs[kind]
	var eff: Dictionary = t["eff"]
	var kc: Color = _kind_color(kind)
	draw_rect(Rect2(x, y, SB_WD, 146.0), c_panel2)
	draw_rect(Rect2(x, y, SB_WD, 146.0), Color(kc.r, kc.g, kc.b, 0.5), false, 1.0)
	_tx(str(def.get("name", kind)), x + 10, y + 21, 15, c_text)
	_tx("LV %d" % int(t["level"]), x + SB_WD - 10, y + 21, 12, c_gold, 2)
	var role: String = str(eff.get("role", "attack"))
	var line1: String = ""
	if role == "attack":
		line1 = "DMG %.1f  ×%.2f   every %.2fs   RNG %.1f" % [float(eff["damage"]), float(eff["damage_mult"]), float(eff["interval"]) / maxf(0.01, float(eff["rate_mult"])), float(eff["range_px"]) / CELL]
	elif role == "slow":
		line1 = "AURA SLOW %d%%   RNG %.1f cells" % [int(round(float(eff["slow"]) * 100.0)), float(eff["range_px"]) / CELL]
	else:
		line1 = "SUPPORT — linked towers only. No attack."
	_tx(line1, x + 10, y + 40, 10, c_text)
	var lcount: int = t["links"].size()
	var lnames: String = ""
	for lid in t["links"]:
		var ot: Dictionary = core.get_tower(int(lid))
		if not ot.is_empty():
			if lnames != "":
				lnames += ", "
			lnames += "%s #%d" % [str(core.tower_defs[str(ot["kind"])].get("name", "?")), int(ot["id"])]
	if lnames == "":
		lnames = "none — place it within 2 cells of another tower"
	_tx("LINKS %d/2:  %s" % [lcount, lnames], x + 10, y + 56, 9, c_teal if lcount > 0 else c_muted)
	var extras: String = "Kills %d   ·   dealt %s" % [int(t["kills"]), _fmt(int(round(float(t["damage_dealt"]))))]
	if role == "support":
		extras = "Boost to each linked neighbour: +%d%% dmg, +%d%% rate" % [int(round(float(core.link_cfg.get("mycore_damage_per_level", 0.2)) * 100.0 * float(t["level"]))), int(round(float(core.link_cfg.get("mycore_rate_per_level", 0.08)) * 100.0 * float(t["level"])))]
	_tx(extras, x + 10, y + 72, 9, c_muted)
	# upgrade button
	var ucost: int = int(core.tower_upgrade_cost(int(t["id"])))
	var u_label: String = "MAX LEVEL" if ucost < 0 else "UPGRADE  %dg  [U]" % ucost
	var u_enabled: bool = ucost >= 0 and int(core.gold) >= ucost
	_button(up_rect, u_label, c_gold if u_enabled else c_dim, u_enabled)
	var refund: int = int(floor(float(t["invested"]) * float(core.economy_cfg.get("sell_refund", 0.7)) + 0.0001))
	_button(sell_rect, "SELL  +%dg [X]" % refund, c_text, true)
	_button(target_rect, "TARGET  %s   [T]" % str(core.TARGET_LABELS.get(str(t["target_mode"]), "FIRST")), c_teal if role == "attack" else c_dim, role == "attack")


func _button(rect: Rect2, label: String, col: Color, enabled: bool) -> void:
	var hover: bool = rect.has_point(get_local_mouse_position())
	draw_rect(rect, Color(1, 1, 1, 0.09 if hover else 0.045))
	draw_rect(rect, Color(col.r, col.g, col.b, 0.55 if enabled else 0.16), false, 1.2)
	var size: int = 10 if rect.size.y <= 26.0 else 11
	_tx(label, rect.position.x + rect.size.x * 0.5, rect.position.y + rect.size.y * 0.5 + 4.0, size, col if enabled else c_dim, 1)


func _small_button(rect: Rect2, label: String, col: Color, active: bool) -> void:
	var hover: bool = rect.has_point(get_local_mouse_position())
	draw_rect(rect, Color(1, 1, 1, 0.1 if (hover or active) else 0.045))
	draw_rect(rect, Color(col.r, col.g, col.b, (0.7 if active else 0.3)), false, 1.2)
	_tx(label, rect.position.x + rect.size.x * 0.5, rect.position.y + 18.0, 10, col, 1)


func _draw_skill_button(i: int, skey: String, title: String, keyname: String, cd: float) -> void:
	var rect: Rect2 = skill_rects[i]
	var sk: Dictionary = core.skills_cfg.get(skey, {})
	var max_cd: float = float(sk.get("cooldown", 1.0))
	var ready: bool = cd <= 0.0
	var hover: bool = rect.has_point(get_local_mouse_position())
	var col: Color = c_teal if skey == "mend" else c_violet
	draw_rect(rect, Color(1, 1, 1, 0.09 if hover else 0.045))
	draw_rect(rect, Color(col.r, col.g, col.b, 0.55 if ready else 0.2), false, 1.2)
	if not ready:
		var frac: float = clampf(cd / maxi(1.0, max_cd), 0.0, 1.0)
		draw_rect(Rect2(rect.position.x, rect.position.y + rect.size.y * (1.0 - frac), rect.size.x, rect.size.y * frac), Color(0, 0, 0, 0.42))
	# key badge
	draw_rect(Rect2(rect.position.x + 6, rect.position.y + 6, 18, 18), Color(1, 1, 1, 0.08))
	draw_rect(Rect2(rect.position.x + 6, rect.position.y + 6, 18, 18), Color(col.r, col.g, col.b, 0.45), false, 1.0)
	_tx(keyname, rect.position.x + 15, rect.position.y + 20, 11, c_text, 1)
	_tx(title, rect.position.x + 30, rect.position.y + 19, 11, c_text if ready else c_muted)
	var sub: String = ""
	var subcol: Color = c_teal
	if skey == "burst":
		sub = "26 dmg · whole mine" if ready else "%.0fs" % ceilf(cd)
	else:
		sub = "+%d Vein Heart" % int(sk.get("heal", 3)) if ready else "%.0fs" % ceilf(cd)
		subcol = c_green
	if not ready:
		subcol = c_dim
	_tx(sub, rect.position.x + 30, rect.position.y + 34, 9, subcol)
	if ready:
		_tx("READY", rect.end.x - 8, rect.position.y + 19, 9, col, 2)


func _draw_help_overlay() -> void:
	draw_rect(Rect2(0, 0, VW, VH), Color(0.015, 0.02, 0.03, 0.84))
	var r: Rect2 = Rect2(170, 78, 940, 566)
	draw_rect(r, Color("#0e131c"))
	draw_rect(r, Color(c_gold.r, c_gold.g, c_gold.b, 0.65), false, 1.5)
	_tx("FIELD NOTES — HOW TO HOLD THE VEIN", 210, 122, 25, c_gold)
	var lines: Array = [
		"TWO GALLERIES  ·  Crawlers enter from gallery A (amber) and gallery B (teal), then merge into the",
		"same exit tunnel. They follow the tunnel to the Vein Heart at the right edge of the board.",
		"",
		"GOAL  ·  Survive all 10 waves with integrity > 0. Every crawler that reaches the Heart costs",
		"integrity (1 Grub/Skitter, 2 Shellback, 8 Matriarch). At 0 integrity the run is lost.",
		"",
		"BUILD  ·  1-4 pick a card, click any free soil cell to plant it. Right-click / ESC cancels.",
		"U upgrade (max level 3)  ·  X sell (70% refund)  ·  T cycles FIRST / LAST / STRONG / NEAREST.",
		"",
		"MYCELIUM LINKS (the hook)  ·  Each tower links to at most 2 neighbours within 2 cells",
		"(Chebyshev). Every link gives +15% damage. A linked Mycore also adds +20% damage and",
		"+8% fire rate per level to its linked partners. Links are recomputed deterministically by",
		"nearest pairs. Rimecap never shoots: its aura slows every crawler in range (30% at Lv1).",
		"Armoured crawlers subtract flat armour from each hit, so slow Briar pods hurt them less.",
		"",
		"ECONOMY  ·  Kills, wave rewards and calling a wave early add gold. Unspent gold is score.",
		"N calls the pending wave immediately: bonus = floor(remaining prep seconds) gold.",
		"Q — Spore Burst (26 damage to every crawler; 24 s cooldown)   E — Vein Mend (+3 integrity; 40 s).",
		"",
		"SPACE pause  ·  TAB speed ×1/×2/×3  ·  R restart any time  ·  F2 demo pilot  ·  H / ESC close notes",
	]
	for i in range(lines.size()):
		_tx(str(lines[i]), 210, 166 + i * 23, 13, c_text if not str(lines[i]).begins_with("FIELD") else c_muted)
	_tx("Order 14981  ·  GILLWARDEN v1.0  ·  all art is procedural, all audio is synthesised in-repo", 210, 626, 10, c_dim)


# ================================================================= RESULT OVERLAY
func _draw_result_overlay() -> void:
	var win: bool = str(core.state) == "victory"
	var k: float = clampf((anim - result_at) / 0.7, 0.0, 1.0)
	draw_rect(Rect2(0, 0, VW, VH), Color(0.015, 0.018, 0.028, 0.78 * k))
	var w: float = 800.0
	var h: float = 474.0
	var r: Rect2 = Rect2(640.0 - w * 0.5, 140.0 + (1.0 - k) * 14.0, w, h)
	draw_rect(r, Color(0.05, 0.06, 0.09, 0.97 * k))
	draw_rect(r, Color(c_gold.r, c_gold.g, c_gold.b, 0.8 * k), false, 2.0)
	var dim: Color = c_dim
	draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 4), Color(c_gold.r, c_gold.g, c_gold.b, 0.85 * k))
	# decorative corners
	for sx in [0, 1]:
		for sy in [0, 1]:
			var cx: float = r.position.x + (18.0 if sx == 0 else r.size.x - 18.0)
			var cy: float = r.position.y + (20.0 if sy == 0 else r.size.y - 20.0)
			draw_circle(Vector2(cx, cy), 3.0, Color(c_gold.r, c_gold.g, c_gold.b, 0.6 * k))
	var title: String = "THE VEIN HOLDS" if win else "THE HEART GOES DARK"
	var tcol: Color = c_gold if win else c_red
	_tx(title, 640, r.position.y + 78, 54, Color(tcol.r, tcol.g, tcol.b, k), 1)
	var sub: String = "ALL TEN WAVES REPELLED  ·  THE LANTERNS BURN ON" if win else "THE BLIGHT REACHES THE HEART  ·  WAVE %d OF %d" % [mini(core.wave_index + 1, core.waves.size()), core.waves.size()]
	_tx(sub, 640, r.position.y + 110, 13, Color(c_muted.r, c_muted.g, c_muted.b, k), 1)
	draw_line(Vector2(r.position.x + 70, r.position.y + 128), Vector2(r.end.x - 70, r.position.y + 128), Color(1, 1, 1, 0.13 * k), 1.0)
	var s: Dictionary = core.summary()
	var rows: Array = [
		["INTEGRITY", "%d / %d" % [int(s["integrity"]), int(s["max_integrity"])]],
		["WAVES CLEARED", "%d / %d" % [int(s["waves_cleared"]), int(s["wave_total"])]],
		["CRAWLERS SLAIN", str(int(s["kills"]))],
		["LEAKS", str(int(s["leaks"]))],
		["TOWERS / LINKS", "%d / %d" % [int(s["towers"]), int(s["links"])]],
		["GOLD EARNED", _fmt(int(s["earned"]))],
		["GOLD LEFT", _fmt(int(s["gold"]))],
		["TIME IN THE VEIN", "%d:%02d" % [int(float(s["elapsed"]) / 60.0), int(fmod(float(s["elapsed"]), 60.0))]],
	]
	for i in range(rows.size()):
		var colx: float = r.position.x + 80.0 + float(i % 2) * 370.0
		var rowy: float = r.position.y + 168.0 + float(i >> 1) * 50.0
		_tx(str(rows[i][0]), colx, rowy, 10, Color(c_dim.r, c_dim.g, c_dim.b, k))
		_tx(str(rows[i][1]), colx, rowy + 25.0, 22, Color(c_text.r, c_text.g, c_text.b, k))
	draw_line(Vector2(r.position.x + 70, r.position.y + 370), Vector2(r.end.x - 70, r.position.y + 370), Color(1, 1, 1, 0.13 * k), 1.0)
	_tx("SCORE", 640, r.position.y + 398, 11, Color(c_muted.r, c_muted.g, c_muted.b, k), 1)
	_tx(_fmt(int(s["score"])), 640, r.position.y + 440, 40, Color(c_gold.r, c_gold.g, c_gold.b, k), 1)
	_tx("R  —  descend again          ENTER  —  title", 640, r.end.y + 30.0, 15, Color(c_text.r, c_text.g, c_text.b, k), 1)


# ================================================================= TITLE SCREEN
func _draw_title() -> void:
	# vertical gradient rays
	for i in range(48):
		var f: float = float(i) / 47.0
		var col: Color = Color("#05070c").lerp(Color("#0d111c"), f)
		draw_rect(Rect2(0, VH * f, VW, VH / 47.0 + 1.0), col)
	# halo behind the emblem
	for k in range(14):
		draw_circle(Vector2(640, 262), 380.0 - float(k) * 24.0, Color(0.28, 0.22, 0.42, 0.026))
	draw_circle(Vector2(640, 262), 168.0, Color(0.40, 0.3, 0.56, 0.06))
	# background hyphae
	_draw_title_hyphae()
	# motes (all screen)
	for m in _motes:
		var col2: Color = m["col"]
		var tw: float = 0.35 + 0.65 * (0.5 + 0.5 * sin(anim * float(m["sp"]) + float(m["ph"])))
		draw_circle(m["pos"], float(m["rx"]), Color(col2.r, col2.g, col2.b, 0.34 * tw))
		if float(m["rx"]) > 2.0:
			draw_circle(m["pos"], float(m["rx"]) * 2.6, Color(col2.r, col2.g, col2.b, 0.05 * tw))
	# cave silhouettes
	_draw_cave()
	# emblem
	var pulse: float = 0.5 + 0.5 * sin(anim * 1.5)
	_draw_title_mushroom(Vector2(520, 316), 66.0, Color("#4fc3ad"), Color("#1c2a2c"), 1.0)
	_draw_title_mushroom(Vector2(754, 322), 72.0, Color("#9a7be0"), Color("#221c33"), 1.0)
	_draw_title_mushroom(Vector2(640, 268), 132.0, Color("#e8a94a"), Color("#2a2318"), 1.0 + 0.12 * pulse)
	_draw_title_mushroom(Vector2(430, 372), 40.0, Color("#5fb6a0"), Color("#182426"), 0.9)
	_draw_title_mushroom(Vector2(850, 368), 44.0, Color("#c99a48"), Color("#262018"), 0.9)
	# hyphae tying the mushroom bases together
	_draw_title_link(Vector2(520, 362), Vector2(640, 384), Vector2(574, 402), 0.34)
	_draw_title_link(Vector2(754, 369), Vector2(640, 384), Vector2(706, 404), 0.34)
	_draw_title_link(Vector2(430, 388), Vector2(520, 362), Vector2(470, 402), 0.25)
	_draw_title_link(Vector2(850, 387), Vector2(754, 369), Vector2(810, 406), 0.25)
	# floating light motes from the caps
	for i in range(9):
		var ph: float = anim * 0.55 + float(i) * 0.7
		var mx: float = 640.0 + sin(ph * 0.8 + float(i)) * (44.0 + float(i) * 9.0)
		var my: float = 214.0 - fposmod(anim * (13.0 + float(i) * 1.6) + float(i) * 21.0, 150.0)
		draw_circle(Vector2(mx, my), 1.6 + 0.8 * sin(ph), Color(c_gold.r, c_gold.g, c_gold.b, 0.5))
	# title
	var t1: String = "GILL"
	var t2: String = "WARDEN"
	var w1: float = _tw(t1, 100)
	var w2: float = _tw(t2, 100)
	var x0: float = 640.0 - (w1 + w2) * 0.5
	_tx(t1, x0 + 3.0, 478.0 + 5.0, 100, Color(0, 0, 0, 0.75))
	_tx(t2, x0 + w1 + 3.0, 478.0 + 5.0, 100, Color(0, 0, 0, 0.75))
	_tx(t1, x0, 478.0, 100, c_gold)
	_tx(t2, x0 + w1, 478.0, 100, c_text)
	draw_line(Vector2(640 - 214, 498), Vector2(640 - 18, 498), Color(c_gold.r, c_gold.g, c_gold.b, 0.5), 1.5, true)
	draw_line(Vector2(640 + 18, 498), Vector2(640 + 214, 498), Color(c_gold.r, c_gold.g, c_gold.b, 0.5), 1.5, true)
	draw_colored_polygon(PackedVector2Array([Vector2(640, 490), Vector2(648, 498), Vector2(640, 506), Vector2(632, 498)]), c_gold)
	_tx("L A N T E R N S   O F   T H E   H O L L O W   V E I N", 640, 532, 16, c_teal, 1)
	_tx("The lanterns are lit. The Vein is waking. Hold the dark for ten waves.", 640, 562, 14, c_muted, 1)
	# prompt
	var pa: float = 0.64 + 0.36 * sin(anim * 2.3)
	_tx("PRESS  ENTER  —  OR  CLICK  —  TO  DESCEND", 640, 622, 22, Color(c_gold.r, c_gold.g, c_gold.b, pa), 1)
	# footer
	_tx("1-4 choose a lantern  ·  click a cell to plant  ·  U upgrade  ·  X sell  ·  T target", 640, 672, 12, c_muted, 1)
	_tx("Q / E vein arts  ·  N call next wave  ·  SPACE pause  ·  TAB speed  ·  F2 demo pilot  ·  H field notes", 640, 694, 12, c_muted, 1)
	_tx("v1.0  ·  procedural art  ·  synthesised audio  ·  order 14981", 18, 712, 9, c_dim)
	_tx("G O D O T   4 . 8   ·   1 2 8 0 × 7 2 0", VW - 18, 712, 9, c_dim, 2)


func _draw_title_hyphae() -> void:
	var chords: Array = [
		[Vector2(0, 190), Vector2(240, 80), Vector2(420, 250)],
		[Vector2(1280, 210), Vector2(1060, 80), Vector2(880, 260)],
		[Vector2(0, 420), Vector2(180, 470), Vector2(380, 420)],
		[Vector2(1280, 430), Vector2(1090, 490), Vector2(900, 430)],
		[Vector2(80, 80), Vector2(380, 20), Vector2(560, 150)],
		[Vector2(1200, 80), Vector2(920, 20), Vector2(720, 150)],
	]
	for ch in chords:
		var a: Vector2 = ch[0]
		var ctrl: Vector2 = ch[1]
		var b: Vector2 = ch[2]
		var prev: Vector2 = a
		for i in range(1, 21):
			var q: Vector2 = _qbez(a, ctrl, b, float(i) / 20.0)
			draw_line(prev, q, Color(0.45, 0.88, 0.75, 0.08), 1.6, true)
			prev = q
		for j in range(3):
			var tt: float = 0.3 + float(j) * 0.22
			draw_circle(_qbez(a, ctrl, b, tt), 2.4, Color(0.45, 0.88, 0.75, 0.16))


func _draw_title_link(a: Vector2, b: Vector2, ctrl: Vector2, alpha: float) -> void:
	var prev: Vector2 = a
	for i in range(1, 15):
		var q: Vector2 = _qbez(a, ctrl, b, float(i) / 14.0)
		draw_line(prev, q, Color(0.45, 0.88, 0.75, alpha), 2.0, true)
		prev = q
	var tt: float = fposmod(anim * 0.22 + a.x * 0.0013, 1.0)
	draw_circle(_qbez(a, ctrl, b, tt), 3.2, Color(0.62, 1.0, 0.86, 0.85))


func _draw_cave() -> void:
	# floor
	var floor_pts: PackedVector2Array = PackedVector2Array()
	floor_pts.append(Vector2(0, VH))
	floor_pts.append(Vector2(0, 650))
	for i in range(1, 17):
		var x: float = VW * float(i) / 16.0
		var y: float = 648.0 - 26.0 * _hash01(float(i) * 3.7) + 9.0 * sin(float(i) * 1.3)
		floor_pts.append(Vector2(x, y))
	floor_pts.append(Vector2(VW, VH))
	draw_colored_polygon(floor_pts, Color("#05070c"))
	# ceiling
	var ceil_pts: PackedVector2Array = PackedVector2Array()
	ceil_pts.append(Vector2(0, 0))
	ceil_pts.append(Vector2(VW, 0))
	ceil_pts.append(Vector2(VW, 44))
	for i in range(15, -1, -1):
		var x2: float = VW * float(i) / 16.0
		ceil_pts.append(Vector2(x2, 40.0 - 22.0 * _hash01(float(i) * 5.1 + 1.7)))
	draw_colored_polygon(ceil_pts, Color("#05070c"))
	# stalactites
	for i in range(9):
		var sx: float = 70.0 + float(i) * 142.0 + 24.0 * _hash01(float(i) * 2.9)
		var sh: float = 24.0 + 44.0 * _hash01(float(i) * 4.4 + 3.0)
		draw_colored_polygon(PackedVector2Array([Vector2(sx - 12, 26), Vector2(sx, 26 + sh), Vector2(sx + 13, 26)]), Color("#0a0d15"))
	# stalagmites behind the footer
	for i in range(11):
		var gx: float = 40.0 + float(i) * 118.0 + 30.0 * _hash01(float(i) * 6.1 + 0.4)
		var gh: float = 22.0 + 34.0 * _hash01(float(i) * 1.9 + 2.0)
		draw_colored_polygon(PackedVector2Array([Vector2(gx - 10, 648), Vector2(gx, 648 - gh), Vector2(gx + 11, 648)]), Color("#0a0d15"))
	# tiny crystals
	for i in range(16):
		var cx: float = 30.0 + 1210.0 * _hash01(float(i) * 3.3 + 0.9)
		var cy: float = 632.0 + 24.0 * _hash01(float(i) * 7.1 + 0.2)
		var cc: Color = c_teal if i % 2 == 0 else c_violet
		var tw: float = 0.3 + 0.5 * (0.5 + 0.5 * sin(anim * 0.9 + float(i)))
		draw_colored_polygon(PackedVector2Array([Vector2(cx - 4, cy), Vector2(cx, cy - 11), Vector2(cx + 4, cy)]), Color(cc.r, cc.g, cc.b, 0.3 * tw))


func _draw_title_mushroom(center: Vector2, size: float, cap: Color, stalk: Color, glow_mul: float) -> void:
	var glow: float = 0.75 + 0.25 * sin(anim * 1.7 + center.x * 0.01)
	draw_circle(center + Vector2(0, -size * 0.26), size * 1.55, Color(cap.r, cap.g, cap.b, 0.045 * glow * glow_mul))
	draw_circle(center + Vector2(0, -size * 0.26), size * 0.95, Color(cap.r, cap.g, cap.b, 0.06 * glow * glow_mul))
	# stalk
	var stalk_top: Vector2 = center + Vector2(0, -size * 0.12)
	var stalk_bot: Vector2 = center + Vector2(0, size * 0.62)
	draw_colored_polygon(PackedVector2Array([stalk_top + Vector2(-size * 0.085, 0), stalk_top + Vector2(size * 0.085, 0), stalk_bot + Vector2(size * 0.13, 0), stalk_bot + Vector2(-size * 0.13, 0)]), Color("#b9ad96") * stalk)
	draw_line(stalk_top + Vector2(-size * 0.04, size * 0.08), stalk_bot + Vector2(-size * 0.07, 0), Color(1, 1, 1, 0.08), size * 0.04, true)
	# gills
	draw_line(center + Vector2(-size * 0.54, -size * 0.1), center + Vector2(size * 0.54, -size * 0.1), Color(0.15, 0.12, 0.1, 0.75), size * 0.045, true)
	# cap (upper half ellipse) + highlight
	draw_colored_polygon(_semi(center + Vector2(0, -size * 0.1), size * 0.64, size * 0.5, PI, TAU, 24), cap)
	draw_colored_polygon(_semi(center + Vector2(-size * 0.06, -size * 0.19), size * 0.43, size * 0.3, PI + 0.18, TAU - 0.3, 18), Color(minf(1.0, cap.r * 1.22 + 0.04), minf(1.0, cap.g * 1.2 + 0.04), minf(1.0, cap.b * 1.1 + 0.03), 0.55))
	# cap spots
	draw_circle(center + Vector2(-size * 0.26, -size * 0.32), size * 0.05, Color(1, 0.95, 0.82, 0.6))
	draw_circle(center + Vector2(size * 0.18, -size * 0.4), size * 0.035, Color(1, 0.95, 0.82, 0.5))
	draw_circle(center + Vector2(size * 0.34, -size * 0.22), size * 0.028, Color(1, 0.95, 0.82, 0.42))
	# belly lantern glow
	draw_circle(center + Vector2(0, size * 0.04), size * 0.08, Color(1.0, 0.9, 0.6, 0.75))
	draw_circle(center + Vector2(0, size * 0.04), size * 0.14, Color(1.0, 0.8, 0.45, 0.18))
	# ground glow
	draw_circle(stalk_bot, size * 0.38, Color(cap.r, cap.g, cap.b, 0.035))
