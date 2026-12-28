extends SceneTree
## Headless tuning harness: runs the demo pilot through the candidate core's public API.
## Usage (from the project dir):  godot --headless --path reference --script ../tools/sim.gd

func _init() -> void:
	var Core = load("res://scripts/core.gd")
	var Pilot = load("res://scripts/autopilot.gd")
	if Core == null or Pilot == null:
		print("SIM_LOAD_FAIL")
		quit(2)
		return
	var dt: float = 1.0 / 30.0
	# --- run 1: demo pilot ------------------------------------------------
	var core = Core.new()
	var pilot = Pilot.new()
	core.start_game()
	pilot.reset()
	var steps: int = 0
	var last_wave: int = -1
	var last_phase: String = ""
	while str(core.state) == "playing" and steps < 30 * 60 * 30:
		pilot.step(core, dt)
		core.advance(dt)
		steps += 1
		if core.wave_index != last_wave or str(core.phase) != last_phase:
			print("t=%.1f wave_index=%d phase=%s gold=%d integrity=%d towers=%d links=%d kills=%d" % [core.elapsed, core.wave_index, core.phase, core.gold, core.integrity, core.towers.size(), core.links.size(), core.stats.kills])
			last_wave = core.wave_index
			last_phase = str(core.phase)
	print("SUMMARY " + JSON.stringify(core.summary()))
	for i in range(core.towers.size()):
		var t: Dictionary = core.towers[i]
		print("TOWER id=%d kind=%s cell=%s lvl=%d links=%s kills=%d dmg=%.1f invested=%d" % [t.id, t.kind, str(t.cell), t.level, str(t.links), t.kills, t.damage_dealt, t.invested])
	print("Pilot next_idx=%d / %d" % [pilot.next_idx, pilot.plan.size()])
	# --- run 2: idle (human AFK) -----------------------------------------
	var idle = Core.new()
	idle.start_game()
	var isteps: int = 0
	while str(idle.state) == "playing" and isteps < 30 * 60 * 30:
		idle.advance(dt)
		isteps += 1
	print("IDLE_SUMMARY " + JSON.stringify(idle.summary()))
	quit(0)
