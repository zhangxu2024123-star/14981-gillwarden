extends SceneTree
## GILLWARDEN (order 14981) - headless scene / input-path test.
## Instantiates the real main.tscn and drives the very same handlers the OS input
## feeds (_input -> _handle_key / _handle_mouse), without rendering.
## Run:  godot --headless --path reference --script "$PWD/tests/test_scene.gd"

var passed: int = 0
var failed: int = 0


func check(cond: bool, name: String, detail: String = "") -> void:
	if cond:
		passed += 1
		print("ok %d - %s" % [passed + failed, name])
	else:
		failed += 1
		print("not ok %d - %s%s" % [passed + failed, name, (" [" + detail + "]") if detail != "" else ""])


func _key(code: int, pressed: bool) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	return ev


func _cell_pos(col: int, row: int) -> Vector2:
	return Vector2((float(col) + 0.5) * 48.0, (float(row) + 0.5) * 48.0)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var packed: PackedScene = load("res://main.tscn")
	check(packed != null, "main.tscn loads")
	var scene = packed.instantiate()
	root.add_child(scene)
	await process_frame
	check(scene.size.is_equal_approx(Vector2(1280, 720)), "root Control is laid out at 1280x720", str(scene.size))
	check(str(scene.core.state) == "title" and str(scene.core.phase) == "idle", "scene boots on the title screen")
	check(scene.core.waves.size() == 10 and scene.core.tower_order.size() == 4, "core content is loaded into the scene")
	check(scene.sfx_players.size() == 11 and scene.music_player != null, "11 sfx players + music player created from WAVs", str(scene.sfx_players.size()))
	check(scene.audio_ok == 12, "12 procedural WAV files were loaded via AudioStreamWAV.load_from_file", str(scene.audio_ok))
	check(scene.shop_rects.size() == 4 and scene.skill_rects.size() == 2, "sidebar hit rectangles are built")
	check(scene.autopilot_on == false, "human play starts without the demo pilot")
	check(scene.selected_kind == "" and scene.selected_tower == -1 and scene.speed_level == 0, "no build kind, no tower and x1 speed at boot")

	# ---- title -> run
	scene._input(_key(KEY_ENTER, true))
	check(str(scene.core.state) == "playing" and str(scene.core.phase) == "prep", "ENTER on title starts a run in prep")
	check(scene.core.gold == 260 and scene.core.integrity == 20, "fresh run economy is 260 gold / 20 integrity")

	# ---- shop click -> build -> inspect (mouse path)
	scene._handle_mouse((scene.shop_rects[1] as Rect2).get_center(), MOUSE_BUTTON_LEFT)
	check(scene.selected_kind == "briar" and scene.selected_tower == -1, "clicking shop card 2 selects the Briar Spitter")
	scene._handle_mouse(_cell_pos(8, 6), MOUSE_BUTTON_LEFT)
	check(scene.core.towers.size() == 1 and str(scene.core.towers[0]["kind"]) == "briar", "clicking a free soil cell plants the selected kind")
	check(scene.core.gold == 185 and scene.selected_tower == 1, "planting costs 75 gold and selects the new tower")
	scene._handle_mouse(_cell_pos(8, 5), MOUSE_BUTTON_LEFT)
	check(scene.core.towers.size() == 1, "clicking a tunnel cell does not place a tower (toast instead)")
	check(scene.toast_text != "", "an invalid placement sets a toast message")
	scene._handle_mouse((scene.shop_rects[0] as Rect2).get_center(), MOUSE_BUTTON_LEFT)
	check(scene.selected_kind == "lantern" and scene.selected_tower == -1, "clicking shop card 1 selects the Lantern Gill")
	scene._handle_mouse(_cell_pos(8, 6), MOUSE_BUTTON_LEFT)
	check(scene.selected_tower == 1 and scene.selected_kind == "", "clicking an existing tower selects it and clears the build kind")
	scene._handle_mouse(Vector2(600, 500), MOUSE_BUTTON_RIGHT)
	check(scene.selected_tower == -1 and scene.selected_kind == "", "right click clears the selection")

	# ---- inspect / upgrade / target / sell through the keyboard
	scene._handle_mouse((scene.shop_rects[0] as Rect2).get_center(), MOUSE_BUTTON_LEFT)
	scene._handle_mouse(_cell_pos(7, 6), MOUSE_BUTTON_LEFT)
	check(scene.core.towers.size() == 2 and scene.core.links.size() == 1, "second lantern at (7,6) links with the briar (1 link)")
	scene._handle_mouse(_cell_pos(7, 6), MOUSE_BUTTON_LEFT)
	check(scene.selected_tower == 2 and scene.selected_kind == "", "clicking the new lantern selects tower #2")
	scene._handle_key(KEY_U)
	check(int(scene.core.towers[1]["level"]) == 2 and scene.core.gold == 185 - 50 - 45, "U upgrades the selected lantern (level 2, -45 gold)", str(scene.core.gold))
	check(scene.core.links.size() == 1, "upgrading keeps the link")
	scene._handle_key(KEY_T)
	check(str(scene.core.towers[1]["target_mode"]) == "last" and scene.toast_text.find("LAST") >= 0, "T cycles the target mode to LAST and reports it")
	scene._handle_key(KEY_T)
	check(str(scene.core.towers[1]["target_mode"]) == "strong", "T cycles on to STRONG")
	scene._handle_key(KEY_T)
	check(str(scene.core.towers[1]["target_mode"]) == "nearest", "T cycles on to NEAREST")
	scene._handle_key(KEY_T)
	check(str(scene.core.towers[1]["target_mode"]) == "first", "T wraps back to FIRST")
	# click upgrade button via mouse
	scene._handle_mouse((scene.up_rect as Rect2).get_center(), MOUSE_BUTTON_LEFT)
	check(int(scene.core.towers[1]["level"]) == 3, "clicking the UPGRADE button raises the tower to level 3")
	check(scene.core.gold == 185 - 50 - 45 - 65, "three upgrade-enabled levels cost 45 + 65", str(scene.core.gold))
	scene._handle_mouse((scene.up_rect as Rect2).get_center(), MOUSE_BUTTON_LEFT)
	check(int(scene.core.towers[1]["level"]) == 3 and scene.toast_text.find("maximum") >= 0, "UPGRADE at max level only toasts")
	scene._handle_key(KEY_X)
	check(scene.core.towers.size() == 1 and scene.selected_tower == -1, "X sells the selected tower")
	# invested = 50 + 45 + 65 = 160 -> refund floor(112) = 112
	check(scene.core.gold == 185 - 50 - 45 - 65 + 112, "selling refunds 70% of everything invested (112 of 160)", str(scene.core.gold))
	check(scene.core.links.is_empty(), "selling the linked tower clears the link graph")

	# ---- pause / speed / call wave / skills (no enemies yet)
	scene._handle_key(KEY_SPACE)
	check(scene.core.paused == true, "SPACE pauses the run")
	scene._handle_key(KEY_SPACE)
	check(scene.core.paused == false, "SPACE resumes the run")
	scene._handle_key(KEY_TAB)
	check(scene.speed_level == 1, "TAB cycles speed to x2")
	scene._handle_key(KEY_TAB)
	check(scene.speed_level == 2, "TAB cycles speed to x3")
	scene._handle_key(KEY_TAB)
	check(scene.speed_level == 0, "TAB wraps speed back to x1")
	var gold_before: int = scene.core.gold
	scene._handle_key(KEY_N)
	check(str(scene.core.phase) == "combat" and scene.core.wave_index == 0, "N calls wave 1 during prep")
	check(scene.core.gold > gold_before, "calling the wave early pays a gold bonus", "%d -> %d" % [gold_before, scene.core.gold])
	scene._handle_key(KEY_N)
	check(str(scene.core.phase) == "combat", "N during combat is refused")
	check(scene.core.burst_cd == 0.0, "burst is ready before any skill use")
	scene._handle_key(KEY_Q)
	check(scene.core.burst_cd == 0.0 and scene.core.stats["bursts"] == 0, "Q with no enemies is refused and burns no cooldown")
	check(scene.toast_text.find("target") >= 0, "Q with no enemies explains why")
	var integ_before: int = scene.core.integrity
	scene._handle_key(KEY_E)
	check(scene.core.integrity == integ_before and scene.core.mend_cd == 0.0, "E at full integrity is refused and burns no cooldown")
	# let the game run so crawlers appear, then use both vein arts through the key path
	scene.core.advance(1.0)
	check(scene.core.enemies.size() >= 1 and scene.core.phase == "combat", "wave-1 crawlers spawn once the clock advances")
	scene._handle_key(KEY_Q)
	check(scene.core.burst_cd > 0.0 and scene.core.stats["bursts"] == 1, "Q fires Spore Burst when enemies are present")
	check(scene.core.enemies.size() >= 0, "burst resolves without errors")
	scene.core.integrity = 15
	scene._handle_key(KEY_E)
	check(scene.core.integrity == 18 and scene.core.mend_cd > 0.0, "E heals +3 integrity and starts the 40 s cooldown")
	scene._handle_key(KEY_E)
	check(scene.core.integrity == 18, "E during cooldown is refused")
	check(scene.toast_text.find("recharging") >= 0, "cooldown refusal is explained in a toast")

	# ---- help / demo pilot toggles
	scene._handle_key(KEY_H)
	check(scene.show_help == true, "H opens the field notes")
	scene._handle_key(KEY_ESCAPE)
	check(scene.show_help == false, "ESC closes the field notes first")
	scene._handle_key(KEY_F2)
	check(scene.autopilot_on == true, "F2 turns the demo pilot on")
	scene._handle_key(KEY_F2)
	check(scene.autopilot_on == false, "F2 turns the demo pilot off")

	# ---- restart while playing
	var towers_before: int = scene.core.towers.size()
	check(towers_before >= 1, "there is something to reset before pressing R")
	scene._handle_key(KEY_R)
	check(str(scene.core.state) == "playing" and str(scene.core.phase) == "prep", "R restarts a run in progress")
	check(scene.core.towers.is_empty() and scene.core.enemies.is_empty() and scene.core.links.is_empty(), "R clears towers, enemies and links")
	check(scene.core.gold == 260 and scene.core.integrity == 20 and scene.core.wave_index == 0, "R resets gold, integrity and wave counter")
	check(scene.selected_kind == "" and scene.selected_tower == -1 and scene.speed_level == 0, "R resets selection and speed")
	check(scene.core.burst_cd == 0.0 and scene.core.mend_cd == 0.0, "R resets vein-art cooldowns")

	# ---- result screens: R retries, ENTER / click returns to title
	scene.core.state = "victory"
	scene.core.phase = "ended"
	scene._handle_key(KEY_R)
	check(str(scene.core.state) == "playing" and scene.core.gold == 260, "R on the victory screen starts a fresh run")
	scene.core.state = "defeat"
	scene.core.phase = "ended"
	scene._handle_key(KEY_R)
	check(str(scene.core.state) == "playing" and scene.core.integrity == 20, "R on the defeat screen starts a fresh run")
	scene.core.state = "defeat"
	scene.core.phase = "ended"
	scene._handle_key(KEY_ENTER)
	check(str(scene.core.state) == "title", "ENTER on a result screen returns to title")
	check(scene._to_title != null, "title route exists")
	scene._handle_mouse(Vector2(640, 360), MOUSE_BUTTON_LEFT)
	check(str(scene.core.state) == "playing", "a left click on the title screen starts a run")
	scene.core.state = "victory"
	scene.core.phase = "ended"
	scene._handle_mouse(Vector2(640, 360), MOUSE_BUTTON_LEFT)
	check(str(scene.core.state) == "title", "a left click on a result screen returns to title")

	# ---- the real event object path (InputEventKey -> _input -> _handle_key)
	scene._input(_key(KEY_ENTER, true))
	check(str(scene.core.state) == "playing", "InputEventKey ENTER goes through _input on the title screen")
	scene._input(_key(KEY_1, true))
	check(scene.selected_kind == "lantern", "InputEventKey 1 selects the lantern via _input")
	scene._input(_key(KEY_ESCAPE, true))
	check(scene.selected_kind == "", "ESC clears the selected shop card")
	scene._input(_key(KEY_R, true))
	check(str(scene.core.state) == "playing" and scene.core.gold == 260, "InputEventKey R restarts through _input")
	var released: InputEventKey = _key(KEY_R, false)
	scene._input(released)
	check(str(scene.core.state) == "playing" and scene.core.gold == 260, "key-release events are ignored")

	print("# pass %d / # fail %d" % [passed, failed])
	quit(1 if failed > 0 else 0)
