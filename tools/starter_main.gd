extends Control
## GILLWARDEN STARTER - prototype presentation shell (order 14981).
## This workspace RUNS, but the game is deliberately incomplete: see README.md for the
## planted defects.  The shell only draws the map, lets you plant cheap lanterns, ticks
## the core clock and shows the outcome.  There is no shop, HUD, inspector, link overlay,
## target control, skills, audio, result screen or evidence capture yet.

const Core = preload("res://scripts/core.gd")
const BOARD_W := 960.0
const CELL := 48.0

var core: RefCounted
var font: Font
var anim: float = 0.0
var last_bug: String = ""


func _ready() -> void:
	font = ThemeDB.fallback_font
	core = Core.new()
	print("STARTER_READY godot=%s waves=%d towers=%d enemies=%d state=%s" % [
			str(Engine.get_version_info().get("string", "?")), core.waves.size(),
			core.tower_defs.size(), core.enemy_defs.size(), str(core.state)])
	queue_redraw()


func _process(delta: float) -> void:
	anim += delta
	if str(core.state) == "playing":
		core.advance(delta)
	queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke: InputEventKey = event
		if not ke.pressed or ke.echo:
			return
		if str(core.state) == "title":
			if ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER or ke.keycode == KEY_SPACE:
				core.start_game()
		elif ke.keycode == KEY_R:
			core.start_game()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if str(core.state) == "title" or str(core.state) == "victory" or str(core.state) == "defeat":
			core.start_game()
		elif str(core.state) == "playing":
			var cellc: Vector2i = Vector2i(int(mb.position.x / CELL), int(mb.position.y / CELL))
			var tid: int = int(core.place_tower(cellc, "lantern"))
			if tid < 0:
				last_bug = "place_tower: " + str(core.last_error)
			else:
				last_bug = "planted lantern #%d (50g)" % tid


func _draw() -> void:
	if font == null:
		return
	if str(core.state) == "title":
		_draw_title()
		return
	_draw_board()
	_draw_hud()


func _draw_title() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), Color("#07090d"))
	for k in range(10):
		draw_circle(Vector2(640, 250), 360.0 - float(k) * 30.0, Color(0.32, 0.22, 0.5, 0.03))
	# one big flat mushroom as the placeholder emblem
	draw_circle(Vector2(640, 250), 92.0, Color("#e8a94a"))
	draw_rect(Rect2(624, 250, 32, 70), Color("#b9ad96"))
	draw_circle(Vector2(640, 236), 12.0, Color(1.0, 0.9, 0.6, 0.8))
	_tx("GILLWARDEN", 640, 430, 92, Color("#ece5d3"), 1)
	_tx("L A N T E R N S   O F   T H E   H O L L O W   V E I N", 640, 468, 16, Color("#73e0c0"), 1)
	_tx("S T A R T E R   B U I L D", 640, 532, 34, Color("#e8585a"), 1)
	_tx("This workspace runs, but it is NOT a finished game. Nothing here can win a wave.", 640, 566, 16, Color("#ece5d3"), 1)
	_tx("Missing: mycelium links · upgrades · target modes · tower fire · splash/armour · rimecap slow", 640, 592, 12, Color("#8f8c82"), 1)
	_tx("Missing: both vein skills · early-call bonus · full restart · shop/inspector/audio/result screens", 640, 610, 12, Color("#8f8c82"), 1)
	_tx("Press ENTER or click  ->  prototype board (click soil to plant a lantern for 50g, R restarts)", 640, 656, 16, Color("#f2c14e"), 1)
	_tx("Read starter/README.md for the planted defects and the acceptance contract in PROBLEM.md.", 640, 686, 12, Color("#8f8c82"), 1)


func _draw_board() -> void:
	draw_rect(Rect2(0, 0, BOARD_W, 720), Color("#0f1117"))
	for gx in range(1, 20):
		draw_line(Vector2(float(gx) * CELL, 0), Vector2(float(gx) * CELL, 720), Color(1, 1, 1, 0.025), 1.0)
	for gy in range(1, 15):
		draw_line(Vector2(0, float(gy) * CELL), Vector2(BOARD_W, float(gy) * CELL), Color(1, 1, 1, 0.025), 1.0)
	for ri in range(2):
		var pts: PackedVector2Array = core.route_points(ri)
		if pts.size() < 2:
			continue
		draw_polyline(pts, Color("#33291d"), 34.0, true)
		for p in pts:
			draw_circle(p, 17.0, Color("#33291d"))
	for key in core.blocked_cells().keys():
		draw_circle(Vector2((float(key.x) + 0.5) * CELL, (float(key.y) + 0.5) * CELL), 14.0, Color("#232a35"))
	for t in core.towers:
		var tp: Vector2 = t["pos"]
		draw_circle(tp, 16.0, Color("#1a222d"))
		draw_circle(tp, 12.0, Color("#e8a94a"))
		draw_line(tp + Vector2(0, 2), tp + Vector2(0, 12), Color("#d8c8a0"), 4.0)
	for e in core.enemies:
		var ep: Vector2 = e["pos"]
		var col: Color = Color("#9ed36a")
		if str(e["kind"]) == "skitter":
			col = Color("#efcf62")
		elif str(e["kind"]) == "shellback":
			col = Color("#b88262")
		elif str(e["kind"]) == "matriarch":
			col = Color("#d65f9e")
		draw_circle(ep, float(core.enemy_defs[str(e["kind"])].get("radius", 9.0)), col)
		var frac: float = clampf(float(e["hp"]) / float(e["max_hp"]), 0.0, 1.0)
		draw_rect(Rect2(ep.x - 12, ep.y - 20, 24, 4), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(ep.x - 12, ep.y - 20, 24.0 * frac, 4), Color("#7bd26b"))
	# sidebar placeholder
	draw_rect(Rect2(960, 0, 320, 720), Color("#10141c"))
	draw_line(Vector2(960, 0), Vector2(960, 720), Color("#2a3342"), 1.0)
	_tx("STARTER", 976, 36, 26, Color("#e8585a"))
	_tx("prototype build - not acceptable", 976, 54, 10, Color("#8f8c82"))
	_tx("GOLD  %d" % core.gold, 976, 100, 18, Color("#f2c14e"))
	_tx("VEIN  %d/%d" % [core.integrity, core.max_integrity], 976, 128, 18, Color("#73e0c0"))
	_tx("WAVE  %d/%d" % [mini(core.wave_index + 1, core.waves.size()), core.waves.size()], 976, 156, 18, Color("#ece5d3"))
	_tx("PHASE  %s" % str(core.phase).to_upper(), 976, 184, 13, Color("#8f8c82"))
	_tx("ENEMIES  %d" % core.enemies.size(), 976, 206, 13, Color("#8f8c82"))
	var lines: Array = [
		"", "KNOWN DEFECTS (see README):", "- towers never fire (no target pick, no cooldown)",
		"- no link graph: links always []", "- upgrades / target modes disabled",
		"- Spore Burst & Vein Mend disabled", "- flat armour ignored; rimecap slow = 0",
		"- early-call bonus always 0", "- sell refunds 50% instead of 70%",
		"- restart does not reset everything", "- click soil = plant a lantern (only action)",
	]
	for i in range(lines.size()):
		_tx(str(lines[i]), 976, 250 + i * 20, 11, Color("#8f8c82"))
	if last_bug != "":
		_tx(last_bug.substr(0, 40), 976, 520, 11, Color("#f2c14e"))
	_tx("R  restart", 976, 690, 12, Color("#ece5d3"))


func _draw_hud() -> void:
	var st: String = str(core.state)
	if st == "defeat" or st == "victory":
		draw_rect(Rect2(0, 0, 1280, 720), Color(0.02, 0.02, 0.04, 0.72))
		var title: String = "THE HEART GOES DARK" if st == "defeat" else "THE VEIN HOLDS"
		_tx(title, 640, 330, 52, Color("#e8585a") if st == "defeat" else Color("#f2c14e"), 1)
		_tx("wave %d / %d  ·  kills %d  ·  leaks %d  ·  press R or click to restart" % [
				core.wave_index, core.waves.size(), int(core.stats.get("kills", 0)), int(core.stats.get("leaks", 0))], 640, 380, 16, Color("#ece5d3"), 1)
	# wave banner
	if str(core.phase) == "combat" and float(core.wave_time) < 2.4 and core.waves.size() > 0:
		var wave: Dictionary = core.waves[mini(core.wave_index, core.waves.size() - 1)]
		_tx("WAVE %d — %s" % [core.wave_index + 1, str(wave.get("label", "")).to_upper()], 480, 60, 24, Color("#f2c14e"), 1)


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
