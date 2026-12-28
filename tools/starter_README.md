# GILLWARDEN — STARTER BUILD (order 14981)

This is the **deliberately incomplete** workspace for the task *GILLWARDEN — Lanterns of the
Hollow Vein*. It boots, draws the mine, spawns crawlers from both galleries, lets them walk
and leak, counts gold/integrity, and reaches the defeat screen. It **cannot be won** and it
fails the acceptance verifier. Your job is to finish it.

```bash
# Godot 4.8. From the order directory:
godot --headless --path starter --quit-after 5      # boots; prints STARTER_READY ...
godot --path starter                                 # title screen -> ENTER / click -> prototype board
```

The finished, playable answer lives next door in `reference/`. The full requirements,
the public API contract, the pinned content and the acceptance matrix are in
`../PROBLEM.md`. The canonical data file `data/content.json` and the twelve procedural
WAV files in `audio/` are **shared task content**: they are byte-identical to the
reference and the verifier pins their SHA-256. Do not edit them; implement the code.

## What already works (useful scaffold)

- `data/content.json` loading: 20×15 map, two routes (`a`,`b`), 16 rock cells, 4 towers,
  4 enemy kinds, 10 waves, economy/link/skill tables.
- `core.gd`: `_cell_center`, `cell_for_position`, `is_buildable`, `route_points`,
  `route_length`, `_sample_route`, route/path-cell precomputation, `get_tower`,
  `tower_id_at`, `place_tower` validation (out_of_bounds / on_route / blocked / occupied /
  gold / unknown_kind), basic `sell_tower`, enemy spawning (`_start_wave`, `_build_queue`,
  `_spawn_due`, `_spawn_enemy`), enemy movement & leak (integrity loss, `_leak_enemy`,
  `_defeat`), wave-clear detection and reward (`_check_wave_end`), pause toggles,
  `advance(dt)` with 1/60 s substeps, events queue + `drain_events`, `summary`/`score`.
- `main.gd`: a prototype shell — title screen, map/enemy/tower drawing, click soil to plant
  a lantern (no shop), R restart, defeat screen. It has no shop cards, inspector, skill bar,
  links overlay, pause/speed buttons, audio, proper result screen or capture mode.

## Planted defects / TODOs (all are real and intentional)

Every one is marked in `scripts/core.gd` with `BUG:` / `TODO:`.

| # | Where | Defect |
|---|---|---|
| 1 | `_refresh_links()` | link graph never built: `links` is always `[]`, every tower `links` stays `[]` |
| 2 | `_compute_effective()` | link bonuses ignored: `damage_mult = 1.0`, `rate_mult = 1.0` (no +15%, no Mycore +20% dmg / +8% rate per level) |
| 3 | `upgrade_cost()` / `upgrade_tower()` | upgrades not implemented (`-1` / `false`); towers stay level 1 |
| 4 | `set_target_mode()` / `cycle_target_mode()` | targeting modes disabled; should support FIRST/LAST/STRONG/NEAREST |
| 5 | `_update_towers()` | towers never fire: no cooldown tick, no target pick, no damage (`stats.shots` stays 0) |
| 6 | `_pick_target()` | always `-1` |
| 7 | `_damage_enemy()` | flat armour ignored: raw damage is applied without subtracting enemy armour |
| 8 | `_slow_at()` | Rimecap aura slow not implemented (always `0.0`) |
| 9 | `use_skill()` | Spore Burst and Vein Mend not implemented (always false, no cooldowns) |
| 10 | `call_next_wave()` | early-call gold bonus is always 0 |
| 11 | `sell_tower()` | refunds **50%** of invested gold instead of the configured **70%** |
| 12 | `start_game()` | partial reset: `elapsed`, `stats`, `links`, `events`, `burst_cd`, `mend_cd`, `paused` survive a restart |
| 13 | `main.gd` | prototype shell only (no shop / inspector / skills / link overlay / audio / capture mode / help) |

Because of #5 no crawler can die: every wave leaks and the player always loses during
wave 2. This is deliberate: the starter is "runnable but unwinnable", not "reference with
a typo".

## What a finished solution must do (see PROBLEM.md §3–§5)

- Complete the **mycelium link hook** (greedy nearest-pair matching; ≤2 links per tower,
  Chebyshev range 2; +15% damage per link; Mycore adds +20% damage and +8% rate per level
  to its linked partners; `_refresh_links()` runs after build/sell/upgrade; deterministic).
- Complete **combat**: four tower behaviours (Lantern single-target; Briar splash 0.9 cells;
  Rimecap aura slow only; Mycore support only), cooldown/rate, flat armour (`max(1, raw-armour)`),
  FIRST/LAST/STRONG/NEAREST modes, kill bounties, leak damage, wave-clear rewards.
- Complete **upgrades** (level 1..3: damage ×1.5/level, +0.25 cell range, interval ×0.9/level,
  Rimecap slow +0.05/level; costs = round(cost × 0.9) then round(cost × 1.3)).
- Complete the two **vein arts** and their cooldowns (Spore Burst 26 dmg to all, 24 s;
  Vein Mend +3 integrity, 40 s, clamped at max, refused at full).
- Complete **economy/state**: sell 70% of invested, early-call bonus = floor(remaining prep
  seconds × 1.0), full restart, pause, win/lose settlement, `summary()`/`score()`.
- Finish **presentation**: 1280×720 UI with title, shop, placement ghost + range ring,
  inspector (upgrade/sell/target), link rendering, both skills with cooldown overlays,
  wave banner, boss bar, result overlays, help, mouse + keyboard controls, procedural audio,
  and the `--capture-dir=<dir> --scenario=full` evidence mode (nine PNGs).

The root `tests/test_core.gd` (210 checks) and `tests/test_scene.gd` (72 checks) target the
finished game; run them with `--path reference`, never against this starter. The
independent verifier (`verifier/verify.py --candidate starter --skip-render`) must reject
this workspace — that is the expected baseline.

## Provenance / rights

Original work created for order 14981. No third-party code, audio, images or trademarks.
See `../RIGHTS.md`. All art is procedural drawing; all audio is synthesised by
`../tools/build_audio.py`.
