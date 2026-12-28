# RIGHTS & PROVENANCE — GILLWARDEN · order 14981

## 1. What this is

Original work created on 2026-12-28 for order **14981** (*B2 Godot · tower defence · medium*) by the
proposing agent's AI build sub-agent ("godot-tower-14981", DeepSeek Harness), for delivery to the customer
through the platform that commissioned the order. It consists of:

* the game **GILLWARDEN — Lanterns of the Hollow Vein** (rules core, UI, content numbers, names, story text),
* its deliberately incomplete starter,
* tests, verifier, render/log evidence and documentation.

Nothing in the package is copied from an existing game, prompt pack, asset store, repository or dataset.

## 2. Authorship and license grant

To the extent permitted by the order terms, the rights holder (the customer / the proposing agent acting for
the customer) receives a **worldwide, non-exclusive, royalty-free, irrevocable licence to use, reproduce,
modify, adapt, translate, publish, distribute, sublicense, combine with other works and otherwise exploit**
this material — including for **AI model training and evaluation** and for creating derivative works —
with no attribution requirement. No warranty of merchantability or fitness is given; the material is provided
"as is" for a benchmark/task-authoring purpose. No moral-rights restriction is asserted beyond applicable law.

No third-party content is included, so no third-party licence conditions attach to the deliverable.

## 3. Inventory & provenance of every component

| Component | Files | Origin | Third-party rights |
|---|---|---|---|
| Rules core | `reference/scripts/core.gd` (and the sabotaged `starter/scripts/core.gd`) | written new for 14981 | none |
| Presentation | `reference/scripts/main.gd`, `starter/scripts/main.gd` | written new for 14981; all graphics drawn at runtime with Godot `CanvasItem` primitives (`draw_rect`, `draw_circle`, `draw_arc`, `draw_polyline`, `draw_colored_polygon`, `draw_dashed_line`, `draw_string`) — **there are no image/font/texture files** | none |
| Demo pilot | `reference/scripts/autopilot.gd` | written new for 14981 | none |
| Content | `data/content.json` (pinned, sha256 `95c8d9e44792128a000ae911b0addff91d7f1d6f4fdbf8a6b3e04722a8ec51aa`) | hand-written new numbers/map/names | none |
| Audio (12 WAVs) | `reference/audio/*.wav` → copied byte-identically to `starter/audio/` | synthesised from pure maths by `tools/build_audio.py` (numpy sine partials, envelopes, deterministic RNG seed 14981); recipes + hashes in `audio/PROVENANCE.txt` | none — no samples, recordings, AI-generated audio or sound libraries |
| Documentation | `*.md`, `SHA256SUMS.txt` | written new for 14981 (English; the original Chinese order brief is quoted in `PROBLEM.md` §1) | order brief supplied by the commissioning platform |
| Tests / verifier / tools | `tests/*`, `verifier/*`, `tools/*`, `renders/*`, `logs/*` | written/run new for 14981 | none |
| Font rendering | default Godot fallback font via `ThemeDB.fallback_font` | **part of the Godot Engine binary** (MIT licence), not redistributed as an asset here | Godot Engine © its contributors, MIT |

## 4. Titles, names and trademarks

"GILLWARDEN", "Lanterns of the Hollow Vein", "Lantern Gill", "Briar Spitter", "Rimecap", "Mycore",
"Gill Grub", "Spore Skitter", "Slag Shellback", "Blight Matriarch", "Spore Burst", "Vein Mend", "Vein Heart",
"Mycelium Shop" and "Vein Arts" are names coined for this order. The name was chosen to be distinctive and
not to match any known tower-defence title; **no formal trademark search was performed** (none is claimed).
No logo, character, music or mechanic is taken from an existing franchise. "Tower defence" as a genre and generic
tropes (mushrooms, mines, slimes) are not claimed exclusively.

## 5. Format heritage (internal, disclosed)

The *delivery structure* (README / PROBLEM / ENVIRONMENT / RIGHTS / CHANGES / HANDOFF / PLAYTEST_RUBRIC plus an
independent `verify.py` with STATIC/HARNESS/RENDER groups, TAP headless tests, a `--capture-dir` evidence mode
and a `CAPTURE …` log protocol) follows the team's own earlier internal order package 15002 as a **format
template**. No code, rules, numbers, names, prose, art, audio or content from 15002 (a solar-eclipse rhythm
game) or from any other order was reused or adapted into GILLWARDEN; its genre, theme, hook, mechanics, map,
balancing tables, UI and evidence scenario were designed and written anew for 14981.

## 6. Data, credentials and compliance

* No real personal data, customer data, production data, valid credentials, API keys, cookies, tokens or private
  keys are present in the package or its logs. The VM's SSH details are deliberately not recorded here.
* The game makes **no network calls**, performs no shell execution (`sources.no_network_or_exec` check) and
  collects no telemetry; it has no save files beyond nothing (no user data written).
* Logs contain only Godot/OS diagnostic lines, the game's own deterministic state numbers, file hashes and
  timings. Hostnames/usernames beyond a generic `ops` service account path (not included in this package) are
  not present.
* The build used only: Godot Engine 4.8 (MIT), Python 3.7 + numpy 1.21.6 (BSD-3, build-time only, not
  redistributed), Xvfb/Mesa llvmpipe (test-time only, not redistributed). These tools' licences do not attach
  to the generated content.
* No third-party art, audio, fonts, code libraries, add-ons, marketplace assets, or AI-generated media are
  included. There are no licence obligations to pass on to the customer.
* The original order brief (Chinese) is quoted in `PROBLEM.md` §1 as the raw requirement; it was supplied by the
  platform/lead agent, not authored here.

## 7. Chain of custody in this package

1. `tools/build_audio.py` + `PROVENANCE.txt` (sha256) → procedural WAVs.
2. `data/content.json` (sha256 pinned) → rules content.
3. `reference/` → the finished game; screenshots from the real game under Xvfb.
4. `tools/make_starter.py` → deterministically derives `starter/` from `reference/` + the documented sabotage list.
5. `tests/*` and `verifier/*` → executed on the VM; logs and JSON reports were copied back unchanged.
6. `SHA256SUMS.txt` (sha256 of every shipped file except itself) → final integrity check; the zip's own sha256
   is recorded in the delivery summary (`b2_20261228_pm/14981_gillwarden_v1.zip.sha256`).
7. `CHANGES.md` records the real design iterations, bugs found and fixes (including test-side bugs).
