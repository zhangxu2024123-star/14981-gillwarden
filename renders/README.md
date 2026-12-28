# renders — real Xvfb + llvmpipe evidence (GILLWARDEN, order 14981)

Nine PNGs at **1280×720**, produced by the finished game itself under
`xvfb-run -a --server-args="-screen 0 1280x720x24"` with `LIBGL_ALWAYS_SOFTWARE=1`,
`--rendering-method gl_compatibility`, `-- --capture-dir=… --scenario=full`.
Command: `tests/capture.sh` → log `logs/capture_vm.log` (and the same protocol is re-checked independently by
`verifier/verify.py` RENDER → `verifier/logs/reference/render.log`). Nothing here is hand-drawn or faked.

| File | Bytes | State in the capture log | What it shows |
|---|---|---|---|
| `01_title.png` | 115 839 | `state=title`, wave 0, towers 0 | Title screen: procedural mushroom lantern emblem, glowing motes, hyphae, cave silhouettes, 100 % drawn with CanvasItem primitives |
| `02_build_plan.png` | 130 689 | `state=playing phase=prep`, gold 260, towers 0 | 布防/planning screen: Lantern Gill card selected, ghost tower + 2.5-cell range ring on (8,6), next-wave composition, shop prices, link rules hint, skills |
| `03_combat_early.png` | 127 769 | combat, wave_index 0, 4 towers, 4 links, 5 enemies | Wave 1 “FIRST TREMOR” banner, grubs entering gallery A, first 2×2 block with link curves |
| `04_combat_mid.png` | 139 765 | combat, wave_index 4, 8 towers, 7 links, 12 enemies | Wave 5 “SLAG TIDE”, towers up both sides of the two galleries, live links, inspector with next-wave preview |
| `05_matriarch.png` | 157 308 | combat, wave_index 7, 11 towers, 10 links, 34 enemies | Wave 8 “CRUSTED DEEP”: boss HP bar “BLIGHT MATRIARCH”, packed galleries, gold 29, mid-combat inspector |
| `06_victory.png` | 111 865 | `state=victory`, wave 10, integrity 18/20 | “THE VEIN HOLDS” overlay: integrity 18/20, waves 10/10, crawlers slain 365, leaks 1, towers/links 12/10, gold earned 2,222, gold left 307, time 6:22, score 9,172 |
| `07_restart_after_victory.png` | 113 500 | playing/prep, wave 0, 20/20, gold 260, 0 towers | Clean restart after victory (`R`): fresh HUD, empty board, prep countdown, 1/10 |
| `08_defeat.png` | 103 786 | `state=defeat`, integrity 0/20, wave 2/10, 20 leaks, 0 kills | “THE HEART GOES DARK” after an idle (no towers) run — wave 2, score 62, leaks 20 |
| `09_restart_after_defeat.png` | 113 508 | playing/prep, wave 0, 20/20, gold 260, 0 towers | Clean restart after defeat (`R`), back at ×1 speed |

Capture facts (from `logs/capture_vm.log`; parse details in `../PROBLEM.md` §4.6): every `CAPTURE` line is
`1280x720 err=0`, `audio_loaded=12`, `music_playing=true`, `music_pos` advancing/wrapping
(1.49, 2.23, 3.16, 2.55, 1.11, 2.78, 4.08, 2.26, 3.56 s); `RESULT victory=true` summary — integrity 18,
kills 365, leaks 1, waves_cleared 10, towers 12, upgrades 21, links 10, bursts 16, mends 2, score 9172,
elapsed 383.18 s; `RESULT defeat=true` summary — integrity 0, kills 0, leaks 20, wave_index 1, gold 272,
score 62, elapsed 88.54 s; `RESTART_AFTER_VICTORY` / `RESTART_AFTER_DEFEAT` lines show
`state=playing phase=prep wave=0 integrity=20 gold=260 towers=0`; ends `CAPTURE_DONE shots=9`, exit 0.

How the scenario was played (honest description): the bundled demo pilot (`F2` / `scripts/autopilot.gd`) plays
the victory run in the game's own **×3** speed mode (set after the ×1 title/prep shots); after victory the
pilot is switched off, `R` restarts and the idle run loses at ×3 in wave 2; `R` again. Title/build-plan/restart
shots are at ×1. The `CAPTURE` line of each shot records the state so the speed is visible (`speed=x3` on
03–06 and 08, `speed=x1` on 01/02/07/09). The audio was **not listened to** (soundless VM) — only load counts
and playback positions exist.

The verifier's own full run re-creates an equivalent set in a temp directory and validates it with 19 RENDER
checks; these files are the copy from `tests/capture.sh` (same build).
