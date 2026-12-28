#!/usr/bin/env python3
"""GILLWARDEN (order 14981) - build the deliberately incomplete starter workspace.

Copies reference/ to starter/ and applies a documented set of sabotages to
scripts/core.gd (the rules engine) so the starter boots, shows the map, spawns
crawlers and lets them leak, but cannot be won and fails the acceptance harness.
The primary data file data/content.json and the procedural WAVs are copied
byte-for-byte (they are shared task content, not part of the answer).

Run from the order directory:  python tools/make_starter.py
"""
import os
import re
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, ".."))
REF = os.path.join(ROOT, "reference")
STARTER = os.path.join(ROOT, "starter")


def replace_func(src, name, new_text):
    """Replace a top-level GDScript function (up to the next top-level func/section)."""
    pat = re.compile(r"^func " + re.escape(name) + r"\(.*?(?=^func |^# =====|\Z)", re.S | re.M)
    m = pat.search(src)
    if not m:
        raise SystemExit("starter: function not found: " + name)
    if len(pat.findall(src)) != 1:
        raise SystemExit("starter: ambiguous function: " + name)
    return src[: m.start()] + new_text.rstrip("\n") + "\n\n\n" + src[m.end():].lstrip("\n")


START_GAME = '''func start_game() -> void:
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
'''

REFRESH_LINKS = '''func _refresh_links() -> void:
	# TODO: the mycelium link graph is not implemented in the starter.
	links = []
	for t in towers:
		t["links"] = []
	_refresh_all_effective()
'''

COMPUTE_EFFECTIVE = '''func _compute_effective(t: Dictionary) -> Dictionary:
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
'''

UPGRADE_COST = '''func upgrade_cost(kind: String, level: int) -> int:
	# TODO: upgrades are not implemented in the starter.
	return -1
'''

UPGRADE_TOWER = '''func upgrade_tower(id: int) -> bool:
	# TODO: upgrades are not implemented in the starter.
	last_error = "not_implemented"
	return false
'''

SET_TARGET = '''func set_target_mode(id: int, mode: String) -> bool:
	# TODO: target selection is not implemented in the starter.
	last_error = "not_implemented"
	return false
'''

CYCLE_TARGET = '''func cycle_target_mode(id: int) -> String:
	# TODO: target selection is not implemented in the starter.
	last_error = "not_implemented"
	return ""
'''

SLOW_AT = '''func _slow_at(p: Vector2) -> float:
	# TODO: rimecap aura slows are not implemented in the starter.
	return 0.0
'''

UPDATE_TOWERS = '''func _update_towers(dt: float) -> void:
	# TODO: towers never fire in the starter. There is no cooldown, no targeting,
	# no projectile/spore damage and no kill handling at all.
	pass
'''

PICK_TARGET = '''func _pick_target(t: Dictionary) -> int:
	# TODO: four target modes (first/last/strong/nearest) are not implemented.
	return -1
'''

DAMAGE_ENEMY = '''func _damage_enemy(e: Dictionary, raw: float, by_tower: int) -> float:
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
'''

USE_SKILL = '''func use_skill(name: String) -> bool:
	# TODO: Spore Burst and Vein Mend are not implemented in the starter.
	last_error = "not_implemented"
	return false
'''

CALL_NEXT_WAVE = '''func call_next_wave() -> bool:
	# Starts the pending wave. BUG: the early-call gold bonus is always 0
	# (the field prep_remaining * call_bonus_per_second is never paid).
	if state != "playing" or phase != "prep":
		return false
	_emit({"type": "call", "bonus": 0, "wave": wave_index + 1})
	_start_wave()
	return true
'''

SELL_REFUND_OLD = 'int(floor(float(t["invested"]) * float(economy_cfg.get("sell_refund", 0.7)) + 0.0001))'
SELL_REFUND_NEW = 'int(floor(float(t["invested"]) * 0.5))  # BUG: pays 50% instead of 70%'


def main():
    if not os.path.isdir(REF):
        raise SystemExit("reference/ not found")
    # start from a clean copy of the reference (keeps data/ and audio/ identical)
    if os.path.isdir(STARTER):
        # never delete outside the order dir
        if os.path.abspath(STARTER) != STARTER or not STARTER.startswith(ROOT):
            raise SystemExit("refusing to remove starter outside the order dir")
        shutil.rmtree(STARTER)
    shutil.copytree(REF, STARTER, ignore=shutil.ignore_patterns(".godot", "__pycache__", "*.import"))
    for junk in ("scripts/autopilot.gd",):
        p = os.path.join(STARTER, junk)
        if os.path.exists(p):
            os.remove(p)

    core_path = os.path.join(STARTER, "scripts", "core.gd")
    src = open(core_path, encoding="utf-8").read()
    for name, new in [
        ("start_game", START_GAME),
        ("_refresh_links", REFRESH_LINKS),
        ("_compute_effective", COMPUTE_EFFECTIVE),
        ("upgrade_cost", UPGRADE_COST),
        ("upgrade_tower", UPGRADE_TOWER),
        ("set_target_mode", SET_TARGET),
        ("cycle_target_mode", CYCLE_TARGET),
        ("_slow_at", SLOW_AT),
        ("_update_towers", UPDATE_TOWERS),
        ("_pick_target", PICK_TARGET),
        ("_damage_enemy", DAMAGE_ENEMY),
        ("use_skill", USE_SKILL),
        ("call_next_wave", CALL_NEXT_WAVE),
    ]:
        src = replace_func(src, name, new)
    if SELL_REFUND_OLD not in src:
        raise SystemExit("starter: sell refund line not found")
    src = src.replace(SELL_REFUND_OLD, SELL_REFUND_NEW)
    header_add = ("## STARTER BUILD (order 14981) - DELIBERATELY INCOMPLETE.\n"
                  "## The header comment below describes the finished rules; this file is the task skeleton.\n"
                  "## See starter/README.md for the list of planted defects and TODOs.\n")
    src = src.replace("extends RefCounted\n", "extends RefCounted\n" + header_add, 1)
    open(core_path, "w", encoding="utf-8", newline="\n").write(src)

    # tiny project-name tweak so the two projects cannot be confused
    proj = os.path.join(STARTER, "project.godot")
    pj = open(proj, encoding="utf-8").read()
    pj = pj.replace('config/name="GILLWARDEN - Lanterns of the Hollow Vein"', 'config/name="GILLWARDEN - STARTER (incomplete)"')
    pj = pj.replace("; GILLWARDEN - Lanterns of the Hollow Vein (order 14981), Godot 4.8.",
                    "; GILLWARDEN STARTER (order 14981) - deliberately incomplete workspace, Godot 4.8.")
    open(proj, "w", encoding="utf-8", newline="\n").write(pj)

    # replace the presentation layer with the small prototype shell
    template = open(os.path.join(HERE, "starter_main.gd"), encoding="utf-8").read()
    open(os.path.join(STARTER, "scripts", "main.gd"), "w", encoding="utf-8", newline="\n").write(template)
    template = open(os.path.join(HERE, "starter_README.md"), encoding="utf-8").read()
    open(os.path.join(STARTER, "README.md"), "w", encoding="utf-8", newline="\n").write(template)
    print("starter rebuilt from reference ->", STARTER)


if __name__ == "__main__":
    main()
