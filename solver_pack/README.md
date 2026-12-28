# solver_pack — start here if you are solving the task from the starter

You are asked to turn `starter/` into a finished game that is equivalent to (not necessarily byte-identical
to) `reference/` in behaviour. The graded contract is `../PROBLEM.md` — especially §2 (rules), §4 (technical
contract) and §5 (acceptance matrix). The executable judge is `../verifier/verify.py`; it never reads your
tests or autopilot.

## 60-second start

```bash
cd 14981
godot --path starter                     # it boots: title -> click -> prototype board (plants lanterns only)
python3 verifier/verify.py --candidate starter --skip-render   # expected REJECT 68/126
python3 verifier/verify.py --candidate reference --skip-render # the finished bar: ACCEPT 126/126
python3 verifier/verify.py --candidate reference               # full bar incl. RENDER: 145/145 (Linux+Xvfb)
```

Read `../starter/README.md` for the 13 planted defects, then `../PROBLEM.md` §4.3 for the core API and
§4.4 for the deterministic tie-breaks (links! targets!). Those tie-breaks are pinned by exact harness
checks — get them right before tuning anything.

## Suggested order of work

1. **Links + Mycore boost** (`_refresh_links`, `_compute_effective`) — the hook; pinned by `links.*` and
   `combat.linked_damage`.
2. **Combat** (`_update_towers`, `_pick_target`, `_damage_enemy`) — cooldown, target modes, flat armour,
   splash, kill bounties. Pinned by `target.*`, `combat.*`, `pilot.*`.
3. **Slow aura** (`_slow_at`), **skills** (`use_skill`), **upgrades** (`upgrade_cost`, `upgrade_tower`).
4. **Economy fixes**: sell refund 70 %, early-call bonus, **full reset** in `start_game()`.
5. **Presentation** (`main.gd`): shop cards, ghost/range ring + link-zone overlay, link curves, inspector,
   skill buttons with cooldown fills, wave banner, boss bar, pause/help/result overlays, toasts, audio via
   `AudioStreamWAV.load_from_file`, speed/pause/restart keys, and the capture-mode evidence protocol
   (`PROBLEM.md` §4.6) with nine PNGs and the exact `CAPTURE / RESULT / RESTART_AFTER_* / CAPTURE_DONE` lines.
6. Re-run `tests/test_core.gd` (222 checks), `tests/test_scene.gd` (72), `tests/run_all.sh`, then the verifier.

## Don't

* Don't edit `data/content.json` or the 12 WAVs — their SHA-256 are pinned by the verifier (and they are the
  shared task content).
* Don't rename or drop the documented functions or probe hooks (`_spawn_enemy`, `_pick_target`, `_slow_at`,
  `_damage_enemy`, `_reap_dead`, `_sample_route`, `_refresh_links`, `_compute_effective`).
* Don't add network calls, shell execution or external image/font files (STATIC checks reject them); art is
  procedural, audio is the pinned WAVs.
* Don't tune the content to make the verifier's pilot win more easily — the verifier has its own pilot and
  pins the numbers that matter (costs, link rules, upgrade formula, enemy stats, wave totals, rewards…).
* Don't trust the candidate's own tests: the verifier injects `__verify_harness.gd` and loads only
  `res://scripts/core.gd` (+ the real `main.tscn` for RENDER).

## Time / difficulty hints

A full reference exists in `../reference/` (rules core ≈ 800 lines, UI ≈ 1,700 lines). The core is the graded
part that can be finished quickly; the RENDER group additionally needs a deterministic winning plan inside
capture mode so that the victory overlay can be photographed. If you only have time for the logic groups, an
ACCEPT on STATIC+HARNESS (126/126, `--skip-render`) is a meaningful intermediate state; the full bar is
145/145.
