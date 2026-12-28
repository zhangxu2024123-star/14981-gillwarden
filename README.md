# GILLWARDEN — Lanterns of the Hollow Vein · order 14981

**B2 · Godot 4.8 · tower defence · medium** — a complete, original, two-gallery mine tower-defence game,
its deliberately incomplete starter, a pinned procedural content/audio set, an independent executable
verifier, 294 headless checks and nine real Xvfb/llvmpipe screenshots.

![GILLWARDEN title screen](renders/01_title.png)

![Mid-game combat with mycelium links](renders/04_combat_mid.png)

## TL;DR (all measured, logs in this folder)

| Item | Result |
|---|---|
| Reference | `reference/` — Godot 4.8, 1280×720, GL Compatibility, zero image assets (all procedural), 12 synthesised WAVs |
| Theme / hook | abandoned amethyst mine; **mycelium links**: ≤2 links per tower within Chebyshev 2, +15 % damage per link, linked Mycores add +20 % dmg / +8 % rate per level |
| Content | 20×15 map, 2 galleries (1536 / 1584 px), 56 tunnel + 16 rock cells, 4 towers × 3 levels, 4 enemy kinds, **10 waves / 366 crawlers**, 2 skills |
| Starter | `starter/` — boots, shows the map, crawls & leaks, plants lanterns … and **cannot be won** (13 planted defects, see `starter/README.md`) |
| Headless tests | `tests/test_core.gd` **222/222 ok**, `tests/test_scene.gd` **72/72 ok**, exit 0, no script errors |
| Independent verifier | `verifier/verify.py` → reference **ACCEPT 145/145** (STATIC 11, HARNESS 115, RENDER 19); starter **REJECT 68/126** (logic only) |
| Negative controls | `no_link_bonus` 114/126 REJECT · `paper_armor` 121/126 REJECT · `leaky_restart` 122/126 REJECT |
| Real renders | **9 PNGs, 1280×720**, Xvfb + llvmpipe: title, build plan, early combat, mid combat, Matriarch, victory, restart-after-victory, defeat, restart-after-defeat |
| Real win / loss | demo pilot: victory, integrity **18/20**, 365 kills / 1 leak, 12 towers, 21 upgrades, 10 links, 16 bursts, 2 mends, score **9172**, 383.2 s sim at ×3 capture · verifier's own pilot: victory, integrity 8/20, 363 kills / 3 leaks, 11 towers, 12 upgrades, 11 links, score 8048, 413.4 s sim · idle run: defeat at 88.5 s, wave 2, 20 leaks |
| Audio | 12 WAVs (44.1 kHz mono 16-bit): 16 s looping drone + 11 sfx; loaded 12/12, music playback positions logged in real time. **No sound card on the VM** — headless playback only (see limitations) |

## Play it

```bash
# Godot 4.8, Linux (path used for every result in this folder)
GODOT=/home/ops/tools/godot48/Godot_v4.8-stable_linux.x86_64
"$GODOT" --path reference            # opens the game, 1280×720

# On Windows / macOS with Godot 4.8 installed: import reference/project.godot and press F5.
```

### Controls

| Input | Action |
|---|---|
| `ENTER` / click | title → run; result → title |
| `1`–`4` or click a shop card | select Lantern Gill / Briar Spitter / Rimecap / Mycore, then click a free soil cell to plant |
| click a tower / right-click / `ESC` | inspect tower / clear selection |
| `U` · `X` / `Delete` · `T` | upgrade · sell (70 % refund) · cycle targeting FIRST→LAST→STRONG→NEAREST |
| `Q` · `E` | Spore Burst (26 dmg to all, 24 s) · Vein Mend (+3 integrity, 40 s) |
| `N` | call the pending wave early during prep: `floor(prep_seconds)` bonus gold |
| `SPACE` · `TAB` | pause · speed ×1 / ×2 / ×3 |
| `R` · `F2` · `H` | restart · demo-pilot toggle (off by default; capture/evidence only) · field notes |

### Loop

**Title** → **prep** (10 s, or `N`) → **combat** — crawlers from gallery A (amber, top) and gallery B
(teal, bottom) wind through the tunnels and merge into the exit; every crawler that reaches the **Vein Heart**
costs integrity (1 / 1 / 2 / 8). Kills and wave clears pay gold. Build, sell, upgrade and re-wire links between
waves; spend both vein arts before things go wrong. After wave 10 with integrity > 0 → **THE VEIN HOLDS**
(score = earned + 10×kills + 100×integrity + 50×waves + 1000). Integrity 0 → **THE HEART GOES DARK**.
`R` = clean instant restart in both cases. Full rules: [`PROBLEM.md`](PROBLEM.md).

**The hook, in one breath:** every tower links to at most two neighbours within 2 cells (Chebyshev),
greedily chosen by nearest pairs after each build/sell/upgrade. Each link = +15 % damage. A linked
**Mycore** adds +20 % damage and +8 % fire rate *per Mycore level* to each of its linked partners — but a
Mycore has no attack of its own, and a Rimecap's slow aura never stacks. Tight blocks saturate quickly
(2 links each), so where you put the Mycore decides which lanterns get the boost. The board and the
inspector show every link and the effective numbers.

## Verify it yourself

```bash
# 1) logic only — any OS with Python 3.8+ and a Godot 4.8 binary
python3 verifier/verify.py --candidate reference --godot "$GODOT" --skip-render
python3 verifier/verify.py --candidate starter   --godot "$GODOT" --skip-render   # expect REJECT 68/126

# 2) full acceptance on Linux with xvfb-run (this is what verifier/logs/verify_reference.json records)
python3 verifier/verify.py --candidate reference --godot "$GODOT" \
  --json verifier/logs/verify_reference.json --log-dir verifier/logs/reference

# 3) headless suites / real-render capture
bash tests/run_all.sh          # test_core + test_scene + starter smoke + script-error scan
bash tests/capture.sh          # Xvfb + llvmpipe → renders/*.png + logs/capture_vm.log

# 4) negative controls (generated on demand, not shipped in the zip)
python3 tools/make_variants.py
bash tools/run_variants_vm.sh
```

The verifier **never imports the candidate's tests or autopilot**. It copies the candidate to a temp dir,
injects its own `verifier/harness_core.gd`, calls the candidate's documented core API with its own probes and
its **own** "Warden-2" pilot (different layout/plan, 11 towers / 12 upgrades / win at 8 integrity), then
launches the real game under Xvfb/llvmpipe with `--capture-dir --scenario=full` and validates the PNGs and the
`CAPTURE / RESULT / RESTART_AFTER_* / CAPTURE_DONE` protocol. See [`verifier/README.md`](verifier/README.md).

### Evidence highlights (real files, no hand-written results)

| File | What it proves |
|---|---|
| `verifier/logs/verify_reference.json` | **ACCEPT 145/145**, pilot + idle summaries, 178.8 s wall |
| `verifier/logs/verify_starter.json` | **REJECT 68/126** — 56 HARNESS checks fail; tested failures include all links, upgrades, targeting, firing, slow, skills |
| `verifier/logs/verify_variant_*.json` | three single-rule regressions each **REJECT** (link bonus, flat armour, clean restart) |
| `verifier/logs/reference/render.log` | 9 × `CAPTURE … 1280x720 err=0`, `RESULT victory=true`, `RESULT defeat=true`, `RESTART_AFTER_*`, `CAPTURE_DONE shots=9` |
| `logs/capture_vm.log` | the delivered `renders/` capture (×3 pilot run, ×3 idle loss) |
| `logs/test_core.log`, `logs/test_scene.log` | `# pass 222 / # fail 0`, `# pass 72 / # fail 0` |
| `logs/run_all_console.log` | suite exit 0, `no_script_errors` |

## Layout

```
14981/
  README.md  PROBLEM.md  ENVIRONMENT.md  RIGHTS.md  CHANGES.md  HANDOFF.md  PLAYTEST_RUBRIC.md  SHA256SUMS.txt
  reference/          finished Godot project
    project.godot  main.tscn
    scripts/core.gd          rules core (RefCounted, deterministic)
    scripts/main.gd          1280×720 procedural UI, input, audio, capture mode
    scripts/autopilot.gd     demo pilot (assists evidence; never part of the rules)
    data/content.json        pinned task content (map, towers, enemies, waves, economy, links, skills)
    audio/*.wav + PROVENANCE.txt   12 synthesised WAVs, hashes + recipe
  starter/            runnable-but-unwinnable workspace (same pinned data + audio, sabotaged core, prototype shell)
  tests/              test_core.gd · test_scene.gd · run_all.sh · capture.sh · README.md
  verifier/           verify.py · harness_core.gd · README.md · logs/ (reference, starter, 3 variants)
  renders/            01_title … 09_restart_after_defeat.png + README.md
  logs/               test_core.log · test_scene.log · run_all_console.log · capture_vm.log · capture_runner.log · starter_smoke.log
  tools/              build_audio.py · make_starter.py (+ starter_main.gd, starter_README.md) · make_variants.py
                      · run_variants_vm.sh · sim.gd · package.py
  solver_pack/README.md
```

## Honest limitations (read before judging)

* **No human has played it with a real mouse/keyboard.** All evidence is automated: `test_scene.gd` drives the
  real `_input → _handle_key/_handle_mouse` paths in `main.tscn` headless; the capture scenario drives the same
  handlers/real core; the verifier drives the core only. A human play-test plan + 100-point rubric is in
  [`PLAYTEST_RUBRIC.md`](PLAYTEST_RUBRIC.md) — it has not been executed by a person.
* **The VM has no sound card.** Godot logs ALSA failures and falls back to the dummy driver; the 12 WAVs are
  loaded through `AudioStreamWAV.load_from_file`, `play()` is called, and the logged `music_pos` advances
  in real time (delivered ×3 log: 1.49 → 2.23 → 3.16 → 2.55 → 1.11 → 2.78 → 4.08 → 2.26 → 3.56 s, wrapping at
  16 s) — but nobody has *heard* it; latency/mix quality is unverified.
* **Rendering evidence is software-rendered** (Xvfb + Mesa llvmpipe, GL Compatibility, 1280×720). No GPU,
  Windows or macOS run was made.
* **Balance is tuned around two authored plans** (the bundled demo pilot at 18/20 integrity and the verifier's
  independent Warden-2 pilot at 8/20). A different plan may win more comfortably (the reference pilot ends
  with 307 gold banked) or lose; there are no difficulty modes. The loss path shown is an *idle* player —
  a bad-but-active build was not exhaustively searched.
* **Victory-run screenshots are captured at the game's ×3 speed** (title/prep/restart shots at ×1); the log
  records `speed=xN` on every CAPTURE line. The idle failure run is also ×3.
* **Link recompute is global and greedy**: adding a tower can rewire existing links (e.g. a 2×2 block of four
  towers forms 4 links; the fifth neighbour gets none). This is deterministic, documented and drawn in-game,
  but it is a design choice, not a bug — an early draft assumed only local additions.
* **No save/load, settings, leaderboard, gamepad, localization or exported binaries.** Not required, not built.
* `starter/` runs but is explicitly **not acceptable**: every planted defect is listed in its README and in
  `CHANGES.md`; the expected starter verdict is REJECT.

## Provenance / rights

All code, design, numbers, names, art (CanvasItem drawing) and audio (numpy synthesis, seed 14981) are original
work created for order 14981 for the proposing agent. No third-party libraries beyond Godot 4.8 and
Python/numpy at build time. No real personal data, credentials or production data. See [`RIGHTS.md`](RIGHTS.md)
and [`CHANGES.md`](CHANGES.md) for the design history (v1 balancing iterations, bug-fix log).
