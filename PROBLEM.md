# PROBLEM — GILLWARDEN · order 14981

**Engine:** Godot 4.8 (stable, official build `6b1d9928d`) · **Genre:** tower defence · **Difficulty:** medium
**Deliverable:** one self-contained Godot project (the *starter* completed), with a reference answer,
environment notes, an independent executable verifier, headless tests and an agent play-test rubric.

---

## 1. Original brief (from the order, verbatim)

> 【需求】完整游戏开发题（引擎：Godot）：从原始需求出发做出可玩、可验收的游戏版本。
> 【本单玩法】塔防；难度：中等。
> 【每题须含】原始需求、起始工程或素材、可复现运行环境、参考成品。
> 【验收材料】优先同时给：1. 可执行测试程序（预设操作校验行为）；2. Agent 试玩方案（操作说明/目标/评分 rubric）。
> 【加分】设计改版记录、AI 开发轨迹、试玩反馈。
> 【权利与合规】素材、代码、成品来源可追溯，授权覆盖 AI 模型训练与评测并允许改写加工；不得含真实生产数据、有效凭证、个人隐私或无权对外交付的第三方内容；开源或购买素材须附来源与许可证。

English restatement: *build a complete, original Godot tower-defence game of medium depth from an original
brief; ship the raw requirement, a starter project or assets, a reproducible environment and a finished
reference; acceptance material should be an executable test programme and/or an agent play-test plan with a
rubric; all code/art/audio must be traceable and licensed for AI training/evaluation and modification; no
real production data, credentials, personal data or unlicensed third-party content.*

**One-sentence pitch:** *GILLWARDEN — Lanterns of the Hollow Vein*: defend the glowing Vein Heart of an
abandoned amethyst mine for ten waves by planting lantern-fungi along two gallery routes, wiring them into a
deterministic **mycelium link network** and choosing what to upgrade before the Blight Matriarchs arrive.

This theme, title, mechanics, content numbers and art are original to order 14981. No third-party game,
franchise, name, asset or sound is used.

---

## 2. What the player does (finished game)

Boot → **title screen** → `ENTER` / click → **prep** (10 s, or `N` to call the wave early for gold) →
**combat** → wave cleared (reward + prep) → … → wave 10 → **victory** (`THE VEIN HOLDS`) or **defeat**
(`THE HEART GOES DARK`) → `R` restarts a clean run, `ENTER` returns to title.

Two crawler **galleries** enter from the left and merge into one exit tunnel on the right:

| Route | Entry | Waypoints (col,row) | Length |
|---|---|---|---|
| A (amber) | y = 120 px | (-1,2)→(3,2)→(3,5)→(8,5)→(8,2)→(13,2)→(13,7)→(20,7) | 1536 px |
| B (teal) | y = 552 px | (-1,11)→(4,11)→(4,8)→(8,8)→(8,12)→(12,12)→(12,7)→(20,7) | 1584 px |

Board is 20 × 15 cells of 48 px (960 × 720 px), sidebar 320 px → window **1280 × 720** (`canvas_items`, `keep`).
300 cells: 56 are tunnel, 16 are decorative rock, the other **228 are buildable soil**.

### 2.1 Towers (shop cards `1`–`4`, click a free cell to plant)

| id | Name | Cost | Role | Base stats | Upgrade L2 / L3 cost |
|---|---|---|---|---|---|
| `lantern` | Lantern Gill | 50 | single-target shooter | dmg 9, range 2.5 cells, interval 0.5 s | 45 / 65 |
| `briar` | Briar Spitter | 75 | splash shooter | dmg 16, range 1.9 cells, interval 0.85 s, splash 0.9 cells | 68 / 98 |
| `rimecap` | Rimecap | 60 | aura slow, never shoots | slow 30 %, range 2.1 cells | 54 / 78 |
| `mycore` | Mycore | 95 | support, never shoots | boosts *linked* neighbours only | 86 / 124 |

Levels 1→3 (max 3): damage ×1.5 per extra level, range +0.25 cell per level, interval ×0.9 per level,
Rimecap slow +0.05 per level (35 %, 40 %). Upgrade cost = `round(cost × 0.9)` for L2 and `round(cost × 1.3)` for L3.
Selling refunds `floor(invested × 0.70)` (invested = purchase + all upgrades). Upgrading or selling is
allowed in prep and combat; purchases are refused when gold is insufficient.

### 2.2 The hook — mycelium links (deterministic, global recompute)

* Every tower can hold **at most 2 links**; partners are any towers with **Chebyshev cell distance ≤ 2**.
* Build candidate pairs (all tower pairs in range), sort by `(Chebyshev distance, Euclidean distance, id_a, id_b)`
  and greedily accept a pair while **both** endpoints have spare slots. This happens after every build,
  sell and upgrade (`_refresh_links()`), so adding a tower may rewire existing links. Links are symmetric.
* Every link gives **+15 % damage** to that tower. Every linked **Mycore** additionally gives
  `+20 % × its level` damage and `+8 % × its level` fire rate to *its* linked partners.
  A linked Rimecap or Mycore itself still receives the generic bonus, but has no attack to use it on.
* Effective attack interval = `eff.interval / eff.rate_mult`; raw damage per shot = `eff.damage × eff.damage_mult`.
* The UI must draw links and the 5×5-cell link zone, and the inspector must show links / effective stats.

### 2.3 Enemies

| id | Name | HP | Speed px/s | Bounty | Leak cost | Armour | Radius |
|---|---|---|---|---|---|---|---|
| `grub` | Gill Grub | 40 | 42 | 4 | 1 | 0 | 9 |
| `skitter` | Spore Skitter | 28 | 80 | 3 | 1 | 0 | 8 |
| `shellback` | Slag Shellback | 150 | 30 | 9 | 2 | 4 | 12 |
| `matriarch` | Blight Matriarch | 2600 | 22 | 55 | 8 | 7 | 20 |

Damage: `max(1, raw − armour)` per hit (flat armour). Splash uses `raw` then applies armour per victim.
Slow = strongest Rimecap aura in range (never additive); speed = `base × (1 − slow)`.
Crawlers spawn at the first waypoint, follow their route by arc length, and **leak** at the exit:
reduce integrity by the leak cost and remove the crawler. At integrity 0 → **defeat** (field and queue are cleared).
A crawler dies when HP ≤ 0 → bounty gold, `kills +1`, tower attribution (`damage_dealt`, `kills`).

### 2.4 Waves (10 fixed waves, 366 crawlers, rewards as listed)

Group fields: `kind`, `route` (0 = A, 1 = B), `count`, `gap` seconds, `delay` seconds. Spawn schedule =
`delay + i × gap` for every crawler, sorted by `(t, group-order-seq)`; a crawler spawns when wave time reaches `t`.

| # | Label | Reward | Groups (kind ×count @route, gap/delay s) |
|---|---|---|---|
| 1 | First Tremor | 12 | grub×7@A .8/0; grub×6@B .9/2.0 |
| 2 | Skittering | 15 | grub×8@A .7/0; skitter×8@B .5/1.5; grub×6@B .8/5.0 |
| 3 | Iron Shells | 18 | grub×10@A .6/0; skitter×6@A .45/4.0; shellback×4@B 1.9/1.0; grub×8@B .7/4.5 |
| 4 | Crossflow | 22 | skitter×12@A .4/0; grub×12@B .55/.5; shellback×4@B 2.0/3.5; shellback×2@A 2.0/1.0 |
| 5 | Slag Tide | 25 | shellback×6@A 1.5/0; grub×10@A .5/2.5; skitter×14@B .4/.5; skitter×8@A .45/5.5; grub×6@B .6/6.0 |
| 6 | Twin Galleries | 28 | grub×12@A .5/0; shellback×6@A 1.5/2.5; skitter×12@B .4/0; shellback×6@B 1.6/2.5 |
| 7 | Rush of Gnaw | 32 | skitter×16@A .33/0; grub×14@B .42/.3; shellback×7@B 1.4/2.0; grub×10@A .5/5.0; shellback×4@A 1.5/2.5 |
| 8 | Crusted Deep | 36 | shellback×8@A 1.3/0; skitter×12@A .35/2.5; shellback×8@B 1.3/.4; skitter×14@B .35/3.5; matriarch×1@A 1/8.0 |
| 9 | The Matriarch | 40 | matriarch×1@A 1/.5; grub×10@A .45/2.5; skitter×14@B .35/0; shellback×6@B 1.4/2.5; skitter×10@A .4/7.0; shellback×5@A 1.5/3.0 |
| 10 | Heart of the Vein | 50 | matriarch×1@A 1/0; matriarch×1@B 1/4.0; shellback×6@A 1.4/3.0; skitter×16@B .3/2.0; shellback×7@B 1.4/4.0; grub×10@A .42/7.0; skitter×12@A .33/10.0 |

### 2.5 Economy, skills, states, score

* Start: **260 gold**, **20 integrity**, 10 s prep before wave 1. Gold from kills (bounty), wave-clear reward,
  and calling the next wave early: `bonus = floor(prep_remaining × 1.0)` (button `N`, prep only).
* Skills (`Q` / `E`): **Spore Burst** — 26 raw damage to *every* living crawler (armour applies, min 1),
  cooldown 24 s, refused when no crawler is alive; **Vein Mend** — +3 integrity clamped to 20, cooldown 40 s,
  refused at full integrity. Cooldowns tick during prep and combat. A refused skill never starts its cooldown.
* `start_game()` (restart) = full clean reset from any state (gold 260, integrity 20, wave 0, 10 s prep,
  elapsed 0, stats zeros, no towers/enemies/links/queue/events except one `run_start`, cooldowns 0, paused false).
* States: `title` → `playing` (`phase`: `prep` / `combat`) → `victory` / `defeat` (`phase = ended`).
  `advance(dt)` is frozen in title / paused / result; splits dt into `ceil(dt / (1/60))` equal substeps.
* Score: `earned + kills×10 + integrity×100 + waves_cleared×50 + (victory ? 1000 : 0)`.
  `earned` includes bounties, wave rewards and early-call bonuses; `spent` includes purchases and upgrades.

### 2.6 Controls (finished UI)

| Input | Action |
|---|---|
| click on title / result | `ENTER`/click on title starts; `R` restarts on result; `ENTER`/click on result → title |
| `1` `2` `3` `4`, shop-card click | select build kind (then click a free soil cell) |
| click tower; `ESC` / right-click | select tower (inspector); clear selection |
| `U` / UPGRADE, `X` or `Delete` / SELL, `T` / TARGET | upgrade, sell, cycle targeting FIRST→LAST→STRONG→NEAREST |
| `Q` / `E` | Spore Burst / Vein Mend |
| `N` | call the pending wave early (prep only) |
| `SPACE` | pause / resume |
| `TAB` | speed ×1 → ×2 → ×3 |
| `R` | restart (any time while playing, and on result screens) |
| `F2` | toggle the bundled demo pilot (assist/evidence only; off by default) |
| `H` | field notes overlay; `ESC` closes overlays/clears selection first |

Mouse and keyboard paths must both work. The screen must show: title, HUD (gold, vein, wave, phase/prep
countdown, enemies, queued), shop with costs/stats, inspector (name, level, effective damage/interval/range,
links, upgrade/sell/target buttons), both skills with cooldown overlays, speed/pause/restart buttons, wave
banner, boss HP bar, range ring + link zone for the selected/hovered piece, link curves, result overlays
(stats + score + restart hints), pause overlay, help overlay and toasts for refused actions.

---

## 3. Required deliverables (all present in this order)

```
README.md  PROBLEM.md  ENVIRONMENT.md  RIGHTS.md  CHANGES.md  HANDOFF.md  PLAYTEST_RUBRIC.md  SHA256SUMS.txt
reference/     finished Godot 4.8 project  (project.godot, main.tscn, scripts/{core,main,autopilot}.gd,
                                           data/content.json, audio/*.wav + PROVENANCE.txt)
starter/       deliberate incomplete workspace  (same data + audio, sabotaged core.gd, prototype main.gd, README)
tests/         test_core.gd (222 TAP checks) · test_scene.gd (72 checks) · run_all.sh · capture.sh · README
verifier/      verify.py · harness_core.gd · README · logs/ (reference ACCEPT, starter REJECT, 3 variants REJECT)
renders/       nine 1280×720 PNGs captured under Xvfb + llvmpipe (+ README)
logs/          test_core.log · test_scene.log · run_all_console.log · capture_vm.log · starter_smoke.log
tools/         build_audio.py · make_starter.py · starter_main.gd · starter_README.md · make_variants.py
               · run_variants_vm.sh · sim.gd · package.py
solver_pack/   short entry notes for whoever solves the task from the starter
```

---

## 4. Technical contract (what the verifier relies on)

### 4.1 Content is pinned

`data/content.json` is **shared task content**, identical in `reference/` and `starter/` and pinned by SHA-256
`95c8d9e44792128a000ae911b0addff91d7f1d6f4fdbf8a6b3e04722a8ec51aa`; the 12 WAVs are pinned too
(`audio/PROVENANCE.txt` lists every hash). Do not retune them — implement the code. The verifier recomputes
and checks the SHA-256 of every file.

### 4.2 Project shape

* `project.godot`: `config_version=5`, `run/main_scene="res://main.tscn"`, viewport and window override
  1280×720, `window/stretch/mode="canvas_items"`, `aspect="keep"`, `renderer/rendering_method="gl_compatibility"`,
  `config/features` includes `4.8`.
* `main.tscn`: a `Control` (full-rect anchors) with `scripts/main.gd`.
* `scripts/core.gd`: `extends RefCounted`, pure rules — **no nodes, no rendering, no input, no `_process`**.
  It loads `res://data/content.json` in `_init()`.
* `scripts/main.gd`: the view. It may only mutate simulation state through the core API.
* No network, no shell execution, no downloaded assets; art is drawn procedurally and audio is the pinned WAVs.

### 4.3 Core API (public fields + methods)

Fields: `content, cols, rows, cell, tower_order, enemy_order, tower_defs, enemy_defs, waves,
economy_cfg, link_cfg, balance_cfg, skills_cfg, state, phase, paused, gold, integrity, max_integrity,
wave_index, prep_remaining, wave_time, elapsed, burst_cd, mend_cd, towers, enemies, links, events,
wave_queue, stats, last_error`.

`wave_index` = number of waves cleared while playing (the wave in combat is `wave_index` 0-based, displayed as
`wave_index + 1`); at victory it equals 10. `stats` keys: `kills, leaks, earned, spent, refunded, shots,
bursts, mends, leaked_integrity, built, sold, upgrades, early_bonus`.

Tower record: `{id, kind, cell: Vector2i(col,row), pos: Vector2, level, cooldown, target_mode, invested,
kills, damage_dealt, links: Array[int], eff: {role, damage, range_px, interval, splash_px, slow, damage_mult,
rate_mult, level}}`. Enemy record: `{id, kind, route, hp, max_hp, dist, pos, slow, dead, killed_by}`.

| Method | Contract |
|---|---|
| `start_game()` | full fresh reset (see §2.5), from any state; emits `run_start` |
| `advance(dt)` | ignores dt when not playing or paused; substeps ≤ 1/60 s; order in a combat step: spawn → move/leak → towers fire → wave-end check |
| `place_tower(cell, kind) -> int` | returns new id or −1; `last_error` ∈ `not_playing, unknown_kind, out_of_bounds, on_route, blocked, occupied, gold`; never charges on failure |
| `sell_tower(id) -> int` | refund `floor(invested×0.70+0.0001)` or −1 (`no_such_tower`, `not_playing`); rebuilds links |
| `upgrade_tower(id) -> bool` | `max_level` / `gold` / `no_such_tower`; costs per §2.1; rebuilds effective stats |
| `upgrade_cost(kind, level) -> int` | cost to go from `level` to `level+1`; −1 if unknown / level ≥ 3 |
| `tower_upgrade_cost(id) -> int` | same for a live tower, −1 otherwise |
| `set_target_mode(id, mode) -> bool` | mode ∈ `first,last,strong,nearest`; else `bad_mode`; unknown tower `no_such_tower` |
| `cycle_target_mode(id) -> String` | next mode in that order (wraps); `""` + `last_error` on failure |
| `tower_id_at(cell) -> int`, `get_tower(id) -> Dictionary` | −1 / `{}` when absent |
| `is_buildable(cell) -> bool`, `cell_for_position(Vector2) -> Vector2i`, `path_cells()`, `blocked_cells()` | map queries; `path_cells()` cells are tunnel; `blocked_cells()` rock cells |
| `route_points(i) -> PackedVector2Array`, `route_length(i) -> float` | i = 0 (A), 1 (B); points are cell centres |
| `call_next_wave() -> bool` | prep only; bonus `floor(prep_remaining×1.0+0.0001)`; emits `call`; starts the wave |
| `toggle_pause() -> bool`, `set_paused(bool)` | only meaningful while playing |
| `use_skill(name) -> bool` | `burst` / `mend` see §2.5; `last_error` ∈ `not_playing, unknown_skill, cooldown, no_targets, full_integrity`; starting a burst also runs the wave-end check |
| `skill_cooldown(name) -> float` | remaining seconds (0 before first use) |
| `drain_events() -> Array` | returns and clears the event queue (each event has `at` = elapsed) |
| `score() -> int`, `summary() -> Dictionary` | score per §2.5; `summary` keys: `state, victory, defeat, gold, integrity, max_integrity, wave_index, waves_cleared, wave_total, kills, leaks, earned, spent, built, upgrades, bursts, mends, early_bonus, links, towers, elapsed, score` |

**Probe hooks (also part of the testable API; present in the starter and used by the verifier):**
`_spawn_enemy(kind, route) -> int` (appends one enemy at distance 0), `_sample_route(route, dist) -> Vector2`,
`_pick_target(tower) -> int` (index into `enemies` or −1), `_slow_at(pos) -> float`, `_damage_enemy(enemy, raw,
by_tower) -> float` (applies armour floor of 1, marks `dead`/`killed_by`, records `damage_dealt`),
`_reap_dead()` (removes dead, pays bounty, increments kills), `_refresh_links()`, `_compute_effective(tower)`.

### 4.4 Deterministic tie-breaks (required — the tests pin *exact* outcomes)

* Spawn queue sorted by `(t, seq)`; seq = running index over groups in listed order.
* Link pairs sorted by `(Chebyshev, Euclidean, id_a, id_b)`; greedy accept while both degrees < 2; `links`
  appended in acceptance order; each tower's `links` appended in the order pairs are accepted.
* Targets: `first` = greatest `dist` (tie: lower enemy id); `last` = smallest `dist` (tie: lower id);
  `strong` = greatest `max_hp` (tie: greater `dist`); `nearest` = smallest squared distance to the tower
  (tie: lower id). Only living enemies inside `range_px` of the tower centre compete.
* Fire loop: every attack tower's `cooldown = max(0, cooldown − dt)`; when it is 0 and a target exists, fire
  and set `cooldown = eff.interval / eff.rate_mult`. A tower with no target keeps cooldown at 0 (so it fires
  immediately when a target enters range). Burst damage: all living enemies, same helper, then reap, then
  wave-end check. Splash: victims whose centre is within `splash_px` of the target's position at fire time
  (the target included, damaged once). Tower iteration order = `towers` array order.
* `floor(x + 0.0001)` for gold refunds/bonus. Rimecap range/slow scale by level as in §2.1. Slow never stacks.

### 4.5 Presentation requirements

Procedural drawing only (CanvasItem primitives; no image files), the pinned WAVs loaded at runtime with
`AudioStreamWAV.load_from_file(ProjectSettings.globalize_path("res://audio/…"))` (music looped), all the
screens/HUD/components listed in §2.6, both input paths, pause overlay, help overlay, toasts.

### 4.6 Evidence protocol — capture mode (needed for the RENDER group)

`main.gd` must parse user args after `--`: `--capture-dir=<absolute dir>` and `--scenario=full`. In capture
mode it drives a full evidence scenario **through the game's real UI/core** and writes nine PNGs (via
`get_viewport().get_texture().get_image().save_png(...)` after `RenderingServer.frame_post_draw`), printing
the following single-line records to stdout (startup record `GILLWARDEN_READY … audio_loaded=<n>`):

```
CAPTURE <file> <w>x<h> err=<0> shots=<n> sim=<elapsed> state=<state> phase=<phase> wave=<wave_index> integrity=<n> gold=<n> towers=<n> links=<n> enemies=<n> music_playing=<true|false> music_pos=<float> audio_loaded=<n> speed=x<1|2|3>
RESULT victory=<true|false> <one-line JSON of summary()>          # when the victory overlay is captured
RESULT defeat=<true|false> <one-line JSON of summary()>           # when the defeat overlay is captured
RESTART_AFTER_VICTORY state=<s> phase=<p> wave=<n> integrity=<n> gold=<n> towers=<n>
RESTART_AFTER_DEFEAT state=<s> phase=<p> wave=<n> integrity=<n> gold=<n> towers=<n>
CAPTURE_DONE shots=<9>                                            # then exit 0
```

Expected nine files/states (any correct implementation may reach them with its own plan, at ×3 speed where
shown in the reference):

| file | what the verifier requires |
|---|---|
| `01_title.png` | state title, wave 0, towers 0 |
| `02_build_plan.png` | playing/prep, 260 gold (a shop card selected + ghost/range ring is the reference's choice) |
| `03_combat_early.png` | playing/combat, wave 0, ≥5 enemies, ≥3 towers |
| `04_combat_mid.png` | playing/combat, wave_index ≥ 4, ≥4 enemies, ≥4 links |
| `05_matriarch.png` | playing, wave_index ≥ 7, ≥4 enemies (a Matriarch is on screen), ≥8 towers |
| `06_victory.png` | state victory + a `RESULT victory=true` line whose summary has `waves_cleared 10`, `integrity > 0`, `kills + leaks == 366`, `links ≥ 6`, `upgrades ≥ 8` |
| `07_restart_after_victory.png` | playing/prep, wave 0, integrity 20, gold 260, towers 0, and a matching `RESTART_AFTER_VICTORY` line |
| `08_defeat.png` | state defeat + a `RESULT defeat=true` line whose summary has `integrity 0`, `leaks 20`, `kills 0`, `wave_index 1` (an idle, no-tower run must lose during wave 2) |
| `09_restart_after_defeat.png` | playing/prep, wave 0, integrity 20, gold 260, towers 0, and a matching `RESTART_AFTER_DEFEAT` line |

All nine PNGs must be 1280×720, > 30 kB, pairwise distinct; all `CAPTURE` lines must report `audio_loaded=12`
and the music must report `music_playing=true` at ≥ 8 captures with ≥ 3 distinct playback positions;
`state=playing` entries should include `speed=x3` for at least the mid/boss captures, and `09` must be back at
`speed=x1`. The reference's own scenario is documented in `README.md` (toggle ×3, demo pilot on until
victory, then restart and let an idle run lose at ×3, restart again). A different, deterministic winning
plan is fine as long as the records satisfy the table.

### 4.7 Environment the verifier runs in

VM: Godot 4.8 linux binary `/home/ops/tools/godot48/Godot_v4.8-stable_linux.x86_64`; `xvfb-run` + Mesa
**llvmpipe** (`LIBGL_ALWAYS_SOFTWARE=1`, GL Compatibility). No sound card → Godot's ALSA init fails and the
audio driver falls back to dummy; WAV files still load and the playback clock advances (see ENVIRONMENT.md).

---

## 5. Acceptance matrix (requirement → check)

| Requirement | Verified by (group / ids) |
|---|---|
| Deliverables complete, original procedural art & audio, pinned content | STATIC `files.required`, `project.settings`, `main.scene`, `content.pinned_sha256`, `audio.pinned_sha256`, `audio.wav_headers`, `audio.provenance`, `scripts.api_surface`, `scripts.capture_mode`, `sources.no_network_or_exec`, `sources.original_procedural_assets` |
| Map, two routes, four tower kinds, four enemy kinds, ten waves (§2) | HARNESS `api.*`, `life.*`, `flow.escalation`, `idle.*` |
| Build / sell / upgrade economy, refunds, error handling (§2.1, §2.5) | HARNESS `build.*`, `pilot.gold_conservation` |
| Mycelium link hook + Mycore boost (§2.2) | HARNESS `links.*`, `combat.linked_damage`, `pilot.used_links` |
| Target selection modes (§2.4, §4.4) | HARNESS `target.*` |
| Combat: cadence, damage, armour, splash, slow, kills, leaks (§2.3) | HARNESS `combat.*`, `leak.*` |
| Skills, cooldowns, refusals (§2.5) | HARNESS `skills.*`, `pilot.used_both_arts` |
| Wave flow, early-call bonus, wave rewards, pause, deterministic substeps (§2.4–2.5, §4.4) | HARNESS `life.*`, `flow.*`, `pilot.reproducible` |
| Full win path and full lose path, restart clean (§2.5) | HARNESS `pilot.*`, `idle.*`, `restart.*`, `defeat.*` + RENDER `victory_result`, `defeat_result`, `restart_after_victory`, `restart_after_defeat` |
| Presentation (title, HUD, shop, inspector, links, skills, overlays, 1280×720) | RENDER `title_shot`, `build_plan_shot`, `early_combat_shot`, `mid_combat_shot`, `boss_shot`, `state_progression`, `png_*` |
| Procedural audio loaded and playing | RENDER `audio_loaded_and_playing` |
| Fast ×3 speed control, return to ×1 after restart | RENDER `speed_toggle_used` |
| Negative controls: a single broken rule must be rejected | `tools/make_variants.py` + `verifier/logs/verify_variant_*.json` (no_link_bonus, paper_armor, leaky_restart) |

The verifier's full reference report is **ACCEPT 145/145** (STATIC 11, HARNESS 115, RENDER 19).
Starter (logic only) is **REJECT 68/126**.  Details and real logs: `verifier/logs/`.

---

## 6. Starter baseline (what the solver starts from)

`starter/` boots and shows a prototype board (title, map, crawlers walking and leaking, lantern planting,
R restart), but it **cannot be won**: see `starter/README.md` for the 13 planted defects / TODOs
(no link graph, no link bonus, no upgrades, no targeting, towers never fire, armour ignored, no slow, no
skills, early-call bonus 0, refund 50 % not 70 %, partial restart, prototype UI without capture mode).
`verifier/verify.py --candidate starter --skip-render` → 68/126 REJECT; the starter fails 58 of 115
HARNESS checks and 1 of 11 STATIC checks.  A finished solution should pass all 145 checks.

## 7. Out of scope (not required, not verified)

Save/load or profiles, leaderboards, settings/options menus, controller/gamepad input, an exported binary
(presets), Windows/macOS runs, extra maps or difficulty modes, localization, online features.
`reference/scripts/autopilot.gd` (demo pilot) and the `F2` demo toggle are evidence helpers, not a
requirement for a candidate solution — but capture mode's victory screenshots need *some* deterministic
winning plan.
