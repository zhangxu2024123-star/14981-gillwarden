# tests — GILLWARDEN (order 14981)

Headless Godot 4.8 tests for the finished reference (`--path reference`). They need no display, no sound
card, no Python and no assets beyond the project itself. Everything is deterministic.

```bash
cd 14981
G=/home/ops/tools/godot48/Godot_v4.8-stable_linux.x86_64
"$G" --headless --path reference --script "$PWD/tests/test_core.gd"   # TAP: 222 ok / 0 fail, exit 0
"$G" --headless --path reference --script "$PWD/tests/test_scene.gd"  # 72 ok / 0 fail, exit 0
bash tests/run_all.sh        # both + starter smoke + SCRIPT ERROR scan (logs/run_all_console.log)
bash tests/capture.sh        # Xvfb + llvmpipe evidence → renders/*.png + logs/capture_vm.log
```

`GODOT_BIN` overrides the engine path used by the two `.sh` files. `run_all.sh` writes `logs/test_core.log`,
`logs/test_scene.log`, `logs/starter_smoke.log`; `capture.sh` writes `logs/capture_vm.log` and nine PNGs.

## `test_core.gd` — 222 checks, pure rules (`res://scripts/core.gd`)

TAP lines `ok N - …` / `not ok N - …`; final `# pass X / # fail Y`; `quit(1)` on any failure. Loads the core
directly (`preload("res://scripts/core.gd")`) and drives it with public API + the documented probe hooks
(same hooks the verifier uses). Test groups (see `_init`):

| Group | What is pinned |
|---|---|
| content | ten waves / 366 crawlers, 4 towers, 4 enemies, pinned numbers (260, 20, 10 s, 0.7, link 2/2/.15/.2/.08, level ×1.5/×0.9/+0.25, burst 26/24 s, mend +3/40 s), upgrade costs incl. rounding (68, 86, 124), wave names |
| map | 20×15×48, buildable (8,6), tunnel (8,5)/(3,4), rock (1,1), out-of-bounds, both routes' 8 waypoints, entry y 120/552, shared exit, lengths > 1400, sampler ends/mid, 16 rocks, buildable count identity |
| lifecycle | title blocks build/clock, start prep 10 s, advance(1)→prep 9, auto wave start at 10 s (13 queued), first spawn, 13 spawned after 12 s, call refused in combat, call bonus floor(3.7)=3 + stats, pause freezes/resumes, set_paused, run_start event, drain clears |
| build | place id/gold, all six validation errors + last_error, failed placements free, no-gold, upgrade costs 45/65/-1, upgrade flow 165→100 gold, effects dmg 20.25 / range 144 / interval 0.405, max-level refusal, zero-gold refusal, `sell_unknown`, invested refund 112 of 160, sell stats, base refund 35 |
| links | lone ×1.00, pair ×1.15 mutual, triangle 3 links ×1.30 all, fourth re-wires to 4 links (t4 ↔ t2,t3), far no link, sale → triangle 1-3,1-4,3-4, offset (2,1) links, distance 3 doesn't, upgrades keep links (lvl-2 lantern 13.5 dmg / 132 px / 0.45 s) |
| mycore/upgrades | mycore 95, role support, base ×1.35 / ×1.08, L2 ×1.55 / ×1.16, L3 ×1.75 / ×1.24, second mycore only its own partners, rimecap slow 30→35 % and range 2.35 cells, no attack interval |
| targeting | FIRST/LAST/STRONG/NEAREST picks on a controlled grub+shellback pair, invalid mode, cycle order (4×), unknown tower, STRONG fires at shellback: 150→145 (9−4), shots=1, no-target → no shot, out-of-range → no shot |
| combat | linked lanterns 40−2×(9×1.15)=19.3, 0.5 s cadence → 2 shots in 1 s vs matriarch (2 dmg each: 2600→2596), briar splash 16 to two of three grubs (196 px apart is safe), armour floor 3→1, 16→12, kill bounty +3 & kills stat, slow 0.30 inside / 0 outside, slowed grub 29.4 px vs 42 px, lvl-2 slow 0.35, two rimecaps don't add |
| leaks/defeat | grub −1, shellback −2, matriarch −8 (20→12), skitter −1, last integrity → defeat state/phase/cleared field, frozen after defeat, refuse actions, full clean restart (elapsed/stats/cooldowns/pause), idle run loses in wave 2 with 20 leaks, 0 kills, 272 gold |
| skills | refusals (no target / full integrity / unknown / no cooldown burn), burst 40→14, 28→2, 150→128, 24 s cooldown + tick, burst kill pays bounty + closes wave + reward 12 + prep 10, mend 15→18→clamp 20, 40 s cooldown, prep ticks, title refusal |
| determinism | advance(10) equals 600×advance(1/60) (positions < 0.001 px), two pilot runs identical, victory score formula |
| full runs | demo pilot: victory, 10/10 waves, integrity 1..20, kills+leaks=366, ≥1 leak, 12 towers / 21 upgrades, 9..24 links, both arts, invariants (gold ≥0, integrity 0..20, levels 1..3), score > 8000, elapsed 300..450 s, clean restart, single event |

Run time ≈ 30–40 s (two full pilot runs at dt = 1/30 plus the idle run and all probes).

**`test_scene.gd` — 72 checks, real `main.tscn` input paths.** Instantiates `res://main.tscn`, asserts the
1280×720 layout and that 12 WAVs loaded, then drives the very same handlers `_input` calls:
`_handle_key` / `_handle_mouse` / `InputEventKey`. Covers: title ENTER → playing; click shop card 2 → kind
briar; click soil → plant (gold 185); tunnel click refused + toast; card 1; click tower selects; right-click
clears; two linked lanterns; `U` (level 2 −45), `T` cycles LAST→STRONG→NEAREST→FIRST with toasts; UPGRADE
button to level 3 (−65); UPGRADE at max only toasts; `X` sell refunds 112 of invested 160 and clears links;
SPACE pause/resume; TAB ×2/×3/×1; `N` calls wave (+bonus), second `N` refused; `Q` no-enemy refusal with no
cooldown; `E` full-integrity refusal; advance until spawns, `Q` fires burst, `E` heals +3 then refused with
"recharging"; `H` help → `ESC` closes; `F2` demo toggle twice; `R` restarts mid-run (gold 260, towers/
enemies/links empty, wave 0, selection/speed reset, cooldowns 0); victory `R` → fresh run; defeat `R` →
fresh run; result ENTER / click → title; title click → run; real `InputEventKey` path (ENTER, `1`, ESC, R)
and key-release ignored. Uses headless rendering — it checks logic and hit-handling, not pixels.

## `capture.sh`

Runs the real game for the evidence: Xvfb 1280×720×24 + `LIBGL_ALWAYS_SOFTWARE=1` + `gl_compatibility`,
`--capture-dir=…/renders --scenario=full`. Deterministic *states*, not deterministic frame times: the demo
pilot acts once per frame, so the final score differs by ±1 between runs (9172 at ×3 capture vs 9173 at
fixed dt 1/30 headless) while integrity/kills/leaks/waves are the same. The full game §4.6 protocol lives in
`../PROBLEM.md`.

## Notes

* `tests/run_all.sh` fails the suite if `SCRIPT ERROR` appears in either test log — a swallowed runtime error
  aborts a GDScript function but would otherwise leave the exit code 0 (this happened during development and
  was fixed; see `../CHANGES.md`).
* ObjectDB "instances leaked at exit" warnings from `test_scene` / `--quit-after` and ALSA errors in capture are
  benign environment messages (see `../ENVIRONMENT.md` §5).
* These tests target **reference**; the starter is deliberately incomplete and fails them by design
  (`../starter/README.md`).
