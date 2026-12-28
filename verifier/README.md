# verifier — GILLWARDEN (order 14981)

`verify.py` is an **independent, executable black-box acceptance programme**. It never trusts the candidate's
tests, autopilot or claims: it copies the candidate project to a temp directory, injects its own
`harness_core.gd`, drives the documented core API with its own probes and its **own** "Warden-2" pilot, then
(in the default mode) launches the real game under Xvfb + llvmpipe with the documented evidence-capture mode
and validates the nine PNGs and the log protocol. Everything is blocking.

## Usage

```bash
# full acceptance on Linux with xvfb-run — this is what verifier/logs/verify_reference.json records
python3 verifier/verify.py --candidate reference \
  --godot /home/ops/tools/godot48/Godot_v4.8-stable_linux.x86_64 \
  --json verifier/logs/verify_reference.json --log-dir verifier/logs/reference

# logic groups only — any OS with Python 3.8+ and Godot 4.8 (no Xvfb, no display)
python3 verifier/verify.py --candidate starter --godot "$GODOT" --skip-render

# optional
#   --candidate <dir>    reference | starter | variants/<name> (after tools/make_variants.py)
#   --keep-temp          keep the temp candidate copy, harness JSON and rendered shots
#   --godot <path>       else $GODOT_BIN, PATH (godot4.8/godot48/godot4/godot), ~/tools/godot48/...
#   --log-dir <dir>      writes harness.log / render.log / verify.log there
#   --json <file>        writes the machine-readable report
```

Exit codes: **0** accepted (every blocking check passed) · **1** rejected · **2** verifier/environment error
(candidate dir missing, Godot missing, harness missing).

## Groups & counts (reference full run: 145/145, 178.8 s wall)

### STATIC — 11 checks (no Godot needed)

- required files: `project.godot`, `main.tscn`, `scripts/core.gd`, `scripts/main.gd`, `data/content.json`,
  `audio/PROVENANCE.txt` + all 12 WAVs;
- `project.godot`: config_version 5, main scene, 1280×720 viewport, GL Compatibility, 4.8 feature;
- `main.tscn` references `scripts/main.gd` on a `Control`;
- **pinned SHA-256** of `data/content.json` (`95c8d9e4…51aa`) and of all 12 WAVs;
- WAV headers: 44.1 kHz mono 16-bit with the documented durations; `PROVENANCE.txt` lists recipe/seed/hashes;
- `core.gd` contains all documented functions (28 names incl. probe hooks); `main.gd` implements
  `--capture-dir`, `--scenario`, `save_png`, `CAPTURE_DONE`;
- no `http://`, `https://`, `HTTPRequest`, `WebSocketPeer`, `OS.execute`, `OS.shell_open` tokens in game sources;
- no external image/font/extra audio files in the candidate (art must be procedural; audio only the pinned WAVs).

### HARNESS — 115 checks (headless, candidate's own `core.gd` loaded dynamically)

`harness_core.gd` is copied to `<temp copy>/__verify_harness.gd` and run as
`godot --headless --path <copy> --script <copy>/__verify_harness.gd -- --out=<json>`. It prints one
`HCHECK PASS|FAIL <id> <detail>` line per check and writes the JSON. Completion check: exit 0, report exists,
counts consistent.

Coverage (ids in the JSON): `api.*` fresh state/tables/methods/hooks/pinned constants/map/routes ·
`life.*` start, advance, auto wave start, spawns, call refusal, events, pause ·
`build.*` placement costs & all validation errors, no-gold, upgrade costs/flow/effects/gold gate, sell base &
invested (70 %), stats, unknown ids · `links.*` lone/pair/triangle/fourth-recompute/far/rebuild-after-sale/
Chebyshev-2/distance-3; Mycore base/L2/L3/no-attack/scoped; max 2 links per tower ·
`target.*` default FIRST, LAST, STRONG, NEAREST, invalid mode, cycle order, unknown tower, strong really
fires at the shellback with armour, no-enemy/no-shot, out-of-range · `combat.*` linked damage, 0.5 s cadence,
armour floor, briar splash, kill bounty, slow value/movement/upgrade/no-stack, baseline movement ·
`leak.*` grub/shellback/matriarch costs · `defeat.*` trigger, frozen after defeat ·
`restart.after_defeat` full reset · `skills.*` refusals, burst-all (armour), cooldown, tick, burst-kill +
wave clear, mend/clamp, prep ticks, title refusal · `flow.*` early-call bonus + record, double-call, coarse
vs fine substeps, summary keys, score formula, escalation · `pilot.*` the verifier's **own** Warden-2 pilot
(see below) wins, clears 10 waves, all 366 crawlers accounted, builds ≥9 towers / ≥8 upgrades, uses ≥6 links,
uses both arts, invariants, gold conservation, score formula, duration, reproducibility, clean restart ·
`idle.*` an idle player loses in wave 2 with 20 leaks / 0 kills / 272 gold.

**The verifier pilot is independent**: a 24-item build plan in `harness_core.gd` (central 2×2 block
(8,6)(8,7)(9,6)(9,7) → lower cluster (10,10)(11,10)(9,10)(10,9 mycore) → exit lanterns (13,8)(14,8)(13,9)) and
its own reactive skill thresholds. It is NOT `reference/scripts/autopilot.gd`'s plan. On the reference it
produces: victory, integrity **8/20**, 363 kills / 3 leaks, 11 towers, 12 upgrades, 11 links, 17 bursts,
4 mends, score **8048**, 413.4 s, gold left 972. On the starter it loses (defeat, 0 kills, 20 leaks).

### RENDER — 19 checks (needs `xvfb-run`; skipped with `--skip-render`)

Runs the candidate (fresh temp copy) under
`xvfb-run -a --server-args="-screen 0 1280x720x24" env LIBGL_ALWAYS_SOFTWARE=1 godot --path <ws>
--rendering-method gl_compatibility --resolution 1280x720 -- --capture-dir=<shots> --scenario=full`
(timeout 560 s) and parses the `CAPTURE / RESULT / RESTART_AFTER_* / CAPTURE_DONE` lines (format in
`PROBLEM.md` §4.6). Checks: exit 0 · `CAPTURE_DONE shots=9` · 9 capture lines / names · all 1280×720 err=0 ·
PNG files exist · PNG headers 1280×720 · each PNG > 30 kB and 9 distinct hashes · title state · build-plan
state · early combat (wave 0, ≥5 enemies, ≥3 towers) · mid combat (wave ≥4, ≥4 enemies, ≥4 links) · boss shot
(wave ≥7, ≥4 enemies, ≥8 towers) · state progression · victory RESULT summary (waves 10, integrity > 0,
kills+leaks 366, links ≥6, upgrades ≥8) · defeat RESULT summary (integrity 0, leaks 20, kills 0, wave 1) ·
restart-after-victory line + shot 07 (playing/prep, wave 0, 20 integrity, 260 gold, 0 towers) ·
restart-after-defeat line + shot 09 · audio (all lines `audio_loaded=12`, music playing ≥8 of 9 with ≥3
distinct playback positions) · speed toggle (×3 seen in play, shot 09 back at ×1).

The verifier's own render run writes its PNGs into the temp dir (deleted unless `--keep-temp`); the delivered
`renders/` come from `tests/capture.sh` (same game, same protocol).

## Recorded results (all real, logs shipped)

| Run | Verdict | JSON |
|---|---|---|
| reference, full | **ACCEPT 145/145** — STATIC 11/11, HARNESS 115/115, RENDER 19/19 | `logs/verify_reference.json` |
| starter, `--skip-render` | **REJECT 68/126** — STATIC 10/11 (`scripts.capture_mode`), HARNESS 58/115 | `logs/verify_starter.json` |
| variant `no_link_bonus` | REJECT 114/126 — link bonuses/damage checks fail | `logs/verify_variant_no_link_bonus.json` |
| variant `paper_armor` | REJECT 121/126 — armour checks fail | `logs/verify_variant_paper_armor.json` |
| variant `leaky_restart` | REJECT 122/126 — restart checks fail | `logs/verify_variant_leaky_restart.json` |

Per-run logs: `logs/reference/{harness,render,verify}.log`, `logs/starter/{harness,verify}.log`,
`logs/variant_*/…`, plus the `verify_*_console.log` full stdout captures. Negative controls live only in
`../variants/` (generated by `../tools/make_variants.py`; not in the zip).

## What the verifier deliberately does NOT do

- It does not judge aesthetics, comprehension or audio quality (see `../PLAYTEST_RUBRIC.md`).
- It does not run the *full* game in headless mode for the win (only the core pilot), and it does not compare
  pixels of the renders (only sizes, hashes, dimensions, capture-line state values).
- It reads the candidate's `scripts/core.gd` only as a loaded module; its probes call documented functions
  including the documented probe hooks (`_spawn_enemy`, `_pick_target`, …). A solution that changes those
  signatures/names fails HARNESS (they are in the contract, `PROBLEM.md` §4.3).
- It pins `data/content.json` and the WAV hashes; editing the task content is rejected by design.
- RENDER requires Linux `xvfb-run`; on other hosts use `--skip-render` (documented: logic-only run gives 126
  checks; the full reference run gives 145).

## Requirements

Python 3.8+ (stdlib only), Godot 4.8 (`--godot`, `$GODOT_BIN`, PATH, `~/tools/godot48/...`), 1–2 GB free temp
space, and for RENDER: `xvfb-run`, `timeout`-capable subprocess handling (Python's own timeout is used).
