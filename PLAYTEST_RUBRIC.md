# PLAYTEST RUBRIC — GILLWARDEN (order 14981)

**Purpose:** let a human or an AI agent play-test the finished game without reading its source, and turn the
session into a comparable 100-point result. The executable verifier (`verifier/verify.py`) covers mechanics
and evidence; this rubric covers the *experience* (can a fresh player understand, play, win and retry?).

> **Status disclosure:** this rubric was written by the author and has **not yet been executed by a human**.
> The automation in `tests/test_scene.gd` (72 input-path checks), `tests/test_core.gd` (222 checks) and the
> nine Xvfb screenshots cover the same screens mechanically. A real-ish play-test report should be added by
> whoever runs it; no such report is claimed to exist in this package.

---

## 0. Setup (2 min)

```bash
cd 14981
GODOT_BIN=/path/to/godot-4.8          # or pass --godot to the verifier
"$GODOT_BIN" --path reference          # 1280×720 window, title screen
# optional before playing:  python3 verifier/verify.py --candidate reference --skip-render
#                           bash tests/run_all.sh     (sanity: 222 + 72 ok)
```

Tester should know nothing beyond this file. Read only the title screen + `H` field notes, not the source.
Record the machine, display scaling and whether audio was actually audible (the VM used for evidence has no
sound card).

**What you are trying to do:** keep the Vein Heart (integrity) above zero for all 10 waves. Two galleries
(A amber, top; B teal, bottom) merge into the exit tunnel on the right; every crawler that reaches the Heart
costs 1/1/2/8 integrity. Build lantern-fungi, wire them into a **mycelium link network**, upgrade what works,
use two vein arts, and restart cleanly when you fail or win.

Controls cheat-sheet: `1–4` pick a tower; click a free soil cell to plant; click a tower to inspect;
`U` upgrade, `X`/`Delete` sell, `T` cycle target mode; `Q` Spore Burst, `E` Vein Mend; `N` call the next wave
early; `SPACE` pause; `TAB` speed ×1/×2/×3; `R` restart; `H` field notes; `ENTER`/click start / back to title.
Right-click or `ESC` clears the selection. `F2` toggles the bundled demo pilot (off by default — do **not**
use it for the skill section; note if you did).

---

## 1. Critical gates (must all pass, otherwise the session is FAIL regardless of points)

| Gate | Evidence you must personally observe |
|---|---|
| **G1 — real victory** | Reach `THE VEIN HOLDS` with integrity > 0 after wave 10 (10/10 cleared; score shown). A victory obtained by editing data/code or leaving the game on the demo pilot does not count. |
| **G2 — real defeat** | Start a fresh run, build nothing, let it run: `THE HEART GOES DARK` appears during wave 2 with integrity 0, leaks 20, kills 0. |
| **G3 — clean restart both ways** | On each result screen `R` starts a new run with 260 gold, 20/20 integrity, wave 0, 0 towers, prep countdown and no leftover overlay; on victory `ENTER` returns to title. |
| **G4 — the hook is real** | Two towers within 2 cells show a link curve; the inspector's damage multiplier becomes ×1.15 for one link and ×1.30 for two; a linked Mycore visibly raises its partners' damage and interval (×1.35 dmg / ×1.08 rate at level 1); a lone tower stays ×1.00. |
| **G5 — no crashes / soft-locks** | No Godot error dialog, frozen screen or unrecoverable state during the 10–15 minute session; `R` always recovers. |

---

## 2. Scored sections (100 points)

Score each item 0 / partial / full as indicated. "Observed" means you saw it in the running game.

### A. Boot, title and comprehension — 8 points

| # | Check | Pts |
|---|---|---|
| A1 | Title screen appears within ~2 s at 1280×720; title, subtitle and a start prompt are readable; animated elements move. | 2 |
| A2 | `ENTER` and a left click both start a run; the HUD shows 260 gold, 20/20 Vein, wave 1/10, 10 s prep countdown. | 2 |
| A3 | Without consulting the source, you can state the objective (survive 10 waves, keep integrity > 0) and the meaning of gold/vein/wave from the title + HUD + `H` notes. | 2 |
| A4 | `H` opens help, `ESC` closes it before clearing the selection; help text is legible (≥13 px-ish) and accurate against what you then observe. | 2 |

### B. Building and placement — 18 points

| # | Check | Pts |
|---|---|---|
| B1 | `1–4` and clicking a shop card both select a kind (card highlights); the ghost/range ring follows the mouse over buildable soil; prices 50/75/60/95 and the stat line match what the inspector shows after planting. | 4 |
| B2 | Clicking a free cell plants the tower and deducts the cost; clicking a tunnel cell, a rock, an occupied cell or an unaffordable kind is refused with a readable toast and no gold loss. | 4 |
| B3 | Range ring appears for the selected/hovered tower and for the ghost; the 5×5-cell link zone appears for a Mycore or a selected tower. | 2 |
| B4 | Rimecap visibly slows crawlers (icy ring; they move measurably slower) and never shoots; Mycore never shoots. | 3 |
| B5 | Clicking an existing tower opens the inspector (name, level, dmg ×mult, interval, range, links, kills/dealt); right-click/`ESC` clears it; HUD always shows the correct gold after each action. | 3 |
| B6 | Plant at least 8 towers across the two galleries; the board stays readable (no UI covering play area, enemies/towers distinguishable by shape and colour). | 2 |

### C. Mycelium link hook — 14 points

| # | Check | Pts |
|---|---|---|
| C1 | Link curves are visible between linked towers and animate; unlinked towers have none. | 2 |
| C2 | Building the second tower within 2 cells creates 1 link and both inspectors show ×1.15; a third adjacent tower closes a 3-link triangle and shows ×1.30. | 3 |
| C3 | Adding a fourth tower within the block re-wires the graph to 4 links (every one of the four shows 2 links); you can explain what happened after watching the curves change. | 3 |
| C4 | A linked Mycore shows its boost in the neighbours' inspector (lvl 1: ×1.35 damage, interval 0.5→0.463 for a lantern); upgrading the Mycore raises the boost (lvl 2 ×1.55 / interval 0.431; lvl 3 ×1.75 / 0.403). | 4 |
| C5 | Selling a linked tower removes its curves and the remaining graph re-forms; sold ids never remain in the inspector. | 2 |

### D. Combat, targeting, upgrades, economy — 18 points

| # | Check | Pts |
|---|---|---|
| D1 | Lantern bolts are single-target; Briar pods splash multiple crawlers (visible on a pack); the damage numbers / HP bars respond. | 3 |
| D2 | Armoured Slag Shellbacks take visibly less from small hits than from big ones; armoured units are recognisably different. | 2 |
| D3 | `T` cycles FIRST→LAST→STRONG→NEAREST with a toast; with a mixed group you can see a difference (e.g. STRONG hits the Shellback first). | 3 |
| D4 | Upgrading changes the inspector numbers (lantern dmg 9.0→13.5→20.25, interval 0.50→0.45→0.405, range 2.5→2.75→3.0 cells) and costs 45 then 65; at level 3 `U` says max level. | 3 |
| D5 | Selling refunds 70 % of everything invested (e.g. a lvl-3 lantern: 160 invested → 112 refunded) and says so; gold updates. | 2 |
| D6 | Kill bounties, wave-clear rewards (12/15/18/…/50) and the early-call bonus (`N`, floor of remaining prep seconds) are visible and correct. | 3 |
| D7 | `TAB` cycles ×1→×2→×3 with the button label updating; `SPACE` pauses (overlay; timers stop) and resumes; `R` restarts mid-run cleanly. | 2 |

### E. Vein arts — 10 points

| # | Check | Pts |
|---|---|---|
| E1 | `Q` with no crawlers: refused with an explanation, button stays READY (no cooldown burnt). | 1 |
| E2 | `Q` with crawlers present: all HP bars drop (grub −26, shellback −22), 24 s cooldown overlay and countdown, READY returns. | 3 |
| E3 | `E` at full integrity: refused, no cooldown; after losing integrity `E` heals +3 (clamped at 20), 40 s cooldown overlay. | 3 |
| E4 | Both skills also tick their cooldowns during prep; kills from Spore Burst pay bounties; the last kill from a burst ends the wave (reward toast, prep starts). | 3 |

### F. The full win — 14 points

| # | Check | Pts |
|---|---|---|
| F1 | You reach wave 5+ without losing; the wave banner names each wave, boss HP bar appears for Matriarchs (wave 8+). | 3 |
| F2 | Your build includes at least one upgrade, one Mycore-linked attacker, one Rimecap and both skills used at least once. | 3 |
| F3 | Late waves (8–10) create real pressure: at least one crawler leaks or you use Vein Mend / tighten the build because of it. | 3 |
| F4 | `THE VEIN HOLDS` overlay: integrity > 0, waves cleared 10/10, kills + leaks = 366, towers/links, gold earned/left, time, score; `R` and `ENTER` work from it. | 3 |
| F5 | Total session time for the winning run is reasonable (evidence ×3 capture ≈ 2.5 min wall; real-time ×1 ≈ 6–7 min). | 2 |

### G. Loss and restart — 8 points

| # | Check | Pts |
|---|---|---|
| G1 | Idle run loses in wave 2 with `THE HEART GOES DARK`, integrity 0, 20 leaks, 0 kills; stats are dimmed correctly behind the overlay. | 3 |
| G2 | `R` from defeat gives 260 gold / 20 integrity / wave 0 / prep countdown / no towers, and the HUD/pause state are reset (a pause before losing must not carry over). | 2 |
| G3 | A partial-failure run (some towers, some leaks) can be restarted mid-combat with `R`; speed returns to ×1 and selections clear. | 2 |
| G4 | After a defeat you can win on the next attempt without restarting the app. | 1 |

### H. Presentation, audio, accessibility — 10 points

| # | Check | Pts |
|---|---|---|
| H1 | Layout is coherent at 1280×720: board 960 px + sidebar 320 px, no clipped text at the edges, HUD values readable, selected states visible. | 2 |
| H2 | All states have distinct visuals: title, prep (countdown bar), combat (banner), boss bar, paused, victory, defeat, help, toast. | 2 |
| H3 | Audio: ambient music is audible (if your machine has sound) and sfx fire on plant/upgrade/sell/kill/leak/wave/burst/mend/victory/defeat; no harsh clipping; volume control is not required. (On the soundless evidence VM only load/playback positions could be verified — say so.) | 3 |
| H4 | Colour is not the only signal (gallery letters A/B, shapes for the 4 enemies, HP bars, text labels); text contrast is acceptable. | 2 |
| H5 | No placeholder/debug text (e.g. "TODO", "starter", "test") is visible in the finished build; version/order footer does not intrude. | 1 |

---

## 3. Scoring bands

| Score | Meaning |
|---|---|
| **≥ 90 and all gates** | Excellent — ship-ready for the task; note any remaining nits. |
| **80–89 and all gates** | Acceptable — pass; list the top 3 polish items. |
| **60–79** | Needs work — mechanics mostly there but visible failures; reject for benchmark use until fixed. |
| **< 60 or any gate failed** | Not acceptable. |

Also record: **session start/end time**, **whether audio was audible**, **whether you used `F2` demo pilot**,
**final build** (kinds/levels/cells), **final integrity/score/time**, and any **reproducible bug** with exact
steps + a screenshot.

## 4. Report template (copy into the play-test report)

```markdown
# GILLWARDEN play-test report — <date> — <tester/agent name>
Environment: <OS, Godot build, display scale, audio device yes/no, input: human | agent-CUA | headless>
Mode: fresh game via `godot --path reference`   |   used F2 demo pilot: no/yes
Gates: G1 pass/fail · G2 pass/fail · G3 pass/fail · G4 pass/fail · G5 pass/fail
Scores: A /8 · B /18 · C /14 · D /18 · E /10 · F /14 · G /8 · H /10   → TOTAL /100
Winning build: <tower kind @ (col,row) lvl, …>   Final: integrity __/20 · waves __/10 · kills __ · leaks __ · time __ · score __
Confusions (first 10 min): …
Bugs (steps → expected → actual → screenshot): …
Polish suggestions (max 5): …
Honest notes (what was not verified, e.g. no audio): …
```

## 5. Optional agent protocol (no human hands needed)

1. **Read-only pass:** run `verifier/verify.py --candidate reference --skip-render`; expect ACCEPT 126/126
   (logic groups). Run full verify on Linux + Xvfb for ACCEPT 145/145. Do **not** treat this as a play-test —
   it is the mechanical baseline.
2. **Interactive pass (if a desktop + Godot 4.8 is available):** launch `reference`, take a screenshot of each
   state, and drive the game only with mouse/keyboard (CUA). Follow scenario order B→C→D→E→F→G above; one
   sentence + screenshot per scored item is enough. Use ×3 speed (`TAB` twice) for the long win run.
3. **Report** using §4, state clearly that it is an agent's observation (not a human's), and attach the
   screenshots' paths.
4. A grader may re-run `tests/capture.sh` and compare the fresh nine PNGs against `renders/` contextually
   (identical pixels are not required — the pilot is frame-time dependent by ±1 score point).

---

## 6. What the automation already covers (so the play-test can skip re-proving it)

| Rubric area | Automated equivalent already in the package | Result |
|---|---|---|
| Mechanics behind A2–E4 | HARNESS 115 checks (`verifier/harness_core.gd`) | reference 115/115 |
| Input routing of B1–E4, G2–G3 | `tests/test_scene.gd` drives `_input → _handle_key/_handle_mouse` on the real `main.tscn` | 72/72 |
| Rules details / tie-breaks / determinism | `tests/test_core.gd` | 222/222 |
| Screens/evidence for A1, B, C, D, F4, G1 | nine Xvfb PNGs + capture log + RENDER 19 checks | 19/19 |
| Not automated | **human comprehension, first-time clarity, real speaker audio, subjective polish, long-session stability** | → this rubric |
