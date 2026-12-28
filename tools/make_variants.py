#!/usr/bin/env python3
"""GILLWARDEN (order 14981) - build deliberately regressed copies of the reference.

These are NEGATIVE CONTROLS for the independent verifier: each one is the finished game
with exactly one rule broken, so `verify.py --skip-render` must REJECT it on the matching
checks.  They are generated on demand and are NOT part of the delivered zip.

Usage (from the order dir):   python tools/make_variants.py
Then:  python3 verifier/verify.py --candidate variants/no_link_bonus --skip-render ...
"""
import os
import shutil

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, ".."))
REF = os.path.join(ROOT, "reference")
OUT = os.path.join(ROOT, "variants")

VARIANTS = {
    "no_link_bonus": (
        'var dmg_mult: float = 1.0 + base_link * float(t["links"].size())',
        'var dmg_mult: float = 1.0  # REGRESSION: link damage bonus removed',
        "the +15% per-link damage bonus is silently dropped (links are still drawn)",
    ),
    "paper_armor": (
        "var dmg: float = maxf(1.0, raw - armor)",
        "var dmg: float = maxf(1.0, raw)  # REGRESSION: flat armour ignored",
        "flat armour is ignored (shellback / matriarch take full damage)",
    ),
    "leaky_restart": (
        "\t_reset_to_title()\n\tstate = \"playing\"\n\tphase = \"prep\"\n\tprep_remaining = float(economy_cfg.get(\"prep_time\", 10.0))\n\t_emit({\"type\": \"run_start\"})",
        "\t# REGRESSION: restart keeps elapsed/stats/links/cooldowns from the previous run\n\tstate = \"playing\"\n\tphase = \"prep\"\n\tprep_remaining = float(economy_cfg.get(\"prep_time\", 10.0))\n\tgold = int(economy_cfg.get(\"starting_gold\", 260))\n\tintegrity = int(economy_cfg.get(\"starting_integrity\", 20))\n\twave_index = 0\n\ttowers = []\n\tenemies = []\n\twave_queue = []\n\t_next_tower_id = 1\n\t_next_enemy_id = 1\n\t_emit({\"type\": \"run_start\"})",
        "start_game() no longer resets elapsed, stats, links, cooldown and pause state",
    ),
}


def main():
    if os.path.isdir(OUT):
        shutil.rmtree(OUT)
    os.makedirs(OUT)
    for name, (old, new, why) in VARIANTS.items():
        dst = os.path.join(OUT, name)
        shutil.copytree(REF, dst, ignore=shutil.ignore_patterns(".godot", "__pycache__", "*.uid"))
        core = os.path.join(dst, "scripts", "core.gd")
        src = open(core, encoding="utf-8").read()
        if src.count(old) != 1:
            raise SystemExit("variant %s: anchor occurs %d times (expected 1)" % (name, src.count(old)))
        open(core, "w", encoding="utf-8", newline="\n").write(src.replace(old, new))
        print("variant %-14s -> %s  (%s)" % (name, os.path.relpath(dst, ROOT), why))


if __name__ == "__main__":
    main()
