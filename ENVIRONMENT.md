# ENVIRONMENT — how every result in this order was produced

No credentials, tokens, usernames-with-secrets, private keys or personal data are recorded here. VM access was
supplied to the build agent by the outer operator; the working copy path on the VM was
`~/b2_20261228_pm/14981` (same tree as this folder, minus `variants/` which is generated on demand).

## 1. Measured stack

| Component | Version / value (observed) |
|---|---|
| OS | Linux x86_64, kernel `5.15.0-78-generic` (Ubuntu 22.04 base) |
| Engine | **Godot 4.8.stable.official.6b1d9928d** — `/home/ops/tools/godot48/Godot_v4.8-stable_linux.x86_64` |
| Renderer | `gl_compatibility` under `xvfb-run -a --server-args="-screen 0 1280x720x24"`, `LIBGL_ALWAYS_SOFTWARE=1` (Mesa llvmpipe) |
| Display | 1280×720 project viewport, `window/stretch/mode="canvas_items"`, `aspect="keep"` |
| Audio device | **none on the VM** → ALSA init errors, Godot dummy audio driver; WAVs still load/play logically |
| VM Python | 3.10.12 (only stdlib used by `verifier/verify.py`) |
| Build-host Python | 3.7.7 + numpy 1.21.6 (only used by `tools/build_audio.py`) |
| No other dependency | no pip packages, no third-party Godot add-ons, no assets, no network access at run time |

## 2. Commands that were actually run (VM, from `~/b2_20261228_pm/14981`)

```bash
G=/home/ops/tools/godot48/Godot_v4.8-stable_linux.x86_64

# headless: core rules (TAP) and the real main.tscn input paths
"$G" --headless --path reference --script "$PWD/tests/test_core.gd"      # exit 0, 222 ok / 0 fail
"$G" --headless --path reference --script "$PWD/tests/test_scene.gd"     # exit 0, 72 ok / 0 fail
"$G" --headless --path starter --quit-after 6                            # exit 0, STARTER_READY ...
bash tests/run_all.sh                                                    # exit 0, no_script_errors (logs/run_all_console.log)

# independent verifier (reference, full incl. Xvfb RENDER) and starter (logic only)
python3 verifier/verify.py --candidate reference \
        --json verifier/logs/verify_reference.json --log-dir verifier/logs/reference
python3 verifier/verify.py --candidate starter --skip-render \
        --json verifier/logs/verify_starter.json --log-dir verifier/logs/starter
python3 verifier/verify.py --candidate variants/no_link_bonus --skip-render ...   # + paper_armor, leaky_restart

# real-renderer evidence (the delivered renders/ + logs/capture_vm.log)
bash tests/capture.sh
#   == timeout 460s xvfb-run -a --server-args="-screen 0 1280x720x24" env LIBGL_ALWAYS_SOFTWARE=1 \
#        "$G" --path reference --rendering-method gl_compatibility --resolution 1280x720 -- \
#        --capture-dir="$PWD/renders" --scenario=full
```

Key measured numbers (from the JSON reports / logs shipped here):

* full reference verify wall time **178.8 s** (harness 2 pilots + idle + 33 probe scenarios; then the Xvfb render);
* `verifier/verify.py` reference → **ACCEPT 145/145** (STATIC 11, HARNESS 115, RENDER 19), exit 0;
* starter → **REJECT 68/126** (STATIC 10/11, HARNESS 58/115), exit 1 — RENDER skipped by design for the starter;
* negative controls → `no_link_bonus` 114/126, `paper_armor` 121/126, `leaky_restart` 122/126, all exit 1;
* headless TAP: **222 / 222** core checks, **72 / 72** scene checks, 0 `SCRIPT ERROR` lines;
* capture: **9 PNGs**, every `CAPTURE` line `1280x720 err=0`, ends `CAPTURE_DONE shots=9`, exit 0.

## 3. Audio in a soundless VM (important disclosure)

`logs/capture_vm.log` contains real ALSA errors on start-up (`snd_func_card_inum … No such file or directory`,
`Condition "status < 0" is true. Returning: ERR_CANT_OPEN`). Godot then falls back to its dummy driver.
The game calls `AudioStreamWAV.load_from_file(ProjectSettings.globalize_path("res://audio/…"))` for 11 sfx
plus `music_loop.wav` (loop_mode = LOOP_FORWARD; loop_end = length × mix_rate), creates 12 players, and calls
`play()`. Evidence that the audio path is real, not stubbed:

* `GILLWARDEN_READY … audio_loaded=12`;
* every `CAPTURE` line has `audio_loaded=12 music_playing=true music_pos=<seconds>`, and the positions advance in
  real time (e.g. 1.49 → 2.23 → 3.16 → 2.55 → 1.11 → 2.78 → 4.08 → 2.26 → 3.56; the loop wraps at 16 s);
* `PROVENANCE.txt` lists each WAV's SHA-256, duration and synthesis recipe (`tools/build_audio.py`).
**Nobody has listened to the output.** No claim is made about timbre, loudness in a real mix, latency, or
speaker behaviour.

## 4. Determinism caveats

* The rules core is deterministic **for a given sequence of `advance(dt)` calls**. `advance(dt)` splits into
  `ceil(dt/(1/60))` equal substeps, so `advance(10.0)` and 600×`advance(1/60)` agree (checked: `flow.deterministic_substeps`),
  and two pilot runs with the same dt produce identical score/kills/integrity/elapsed (`pilot.reproducible`).
* Real-time rendering under Xvfb does **not** call `advance` with a fixed dt: the capture advances
  `frame_delta × speed`, and the demo pilot acts once per frame. That changes *when* pilot purchases happen
  by a few milliseconds of game time. The measured effect on the reference pilot: headless at dt = 1/30 →
  score 9173 / elapsed 382.4 s; Xvfb capture at ×3 → score 9172 / elapsed 383.2 s (integrity 18, kills 365,
  leaks 1 in both). The verifier therefore checks the capture *ranges* (`waves_cleared 10`, integrity > 0,
  kills+leaks = 366, links ≥ 6, upgrades ≥ 8), not an exact score; the headless deterministic checks pin the
  exact numbers.
* Headless (`--headless`) only uses the dummy display; scene tests exercise logic + input handlers, not pixels.
  Pixel evidence is only the RENDER group.

## 5. Benign warnings that are expected (not failures)

| Message | Why |
|---|---|
| `ALSA lib … No such file or directory` / `ERR_CANT_OPEN` | no sound device on the VM (see §3) |
| `WARNING: 27 ObjectDB instances were leaked at exit` (test_scene) | test calls `quit()` while the instantiated scene is still in the tree; test process exit only |
| `WARNING: 2 ObjectDB instances were leaked at exit` (`--quit-after`) | smoke-run termination while the scene is alive |
| `WARNING: Integer division …` in GDScript console | non-fatal GDScript warning from `i >> 1`-free code; ignored by the tests |

The headless suite explicitly scans for `SCRIPT ERROR` in both test logs (`tests/run_all.sh`) so a swallowed
runtime error cannot hide a skipped check (this caught a real test bug during development — see `CHANGES.md`).

## 6. Runtime files / hashes

| File | sha256 |
|---|---|
| `reference/data/content.json` | `95c8d9e44792128a000ae911b0addff91d7f1d6f4fdbf8a6b3e04722a8ec51aa` |
| `reference/audio/music_loop.wav` | `3598046c51aeedf02425c3f6f54b89f0d22b8fb18ba13dd040baa92801f6fbd0` |
| `reference/audio/sfx_*.wav` | all 12 hashes are in `reference/audio/PROVENANCE.txt`, `SHA256SUMS.txt` and hard-coded in `verifier/verify.py` |

`starter/data/content.json` and all `starter/audio/*.wav` are byte-identical copies (same sha256).
Everything else is text (`.gd/.tscn/.json/.md/.sh/.py/.txt`).

## 7. Fresh-machine reproduction recipe

```bash
# 1. unzip  b2_20261228_pm/14981_gillwarden_v1.zip  → 14981/
cd 14981
# 2. check the package
sha256sum -c SHA256SUMS.txt            # on Windows: Get-FileHash / compare with the file
# 3. play
godot --path reference                 # Godot 4.8; Linux/Windows/macOS desktop
# 4. logic-only acceptance (fast, no Xvfb)
python3 verifier/verify.py --candidate reference --skip-render
python3 verifier/verify.py --candidate starter   --skip-render     # expected REJECT
# 5. full acceptance with real rendering (Linux + xvfb-run)
python3 verifier/verify.py --candidate reference --json /tmp/verify_ref.json
# 6. tests / capture
GODOT_BIN=/path/to/godot bash tests/run_all.sh
GODOT_BIN=/path/to/godot bash tests/capture.sh
# 7. optional negative controls
python3 tools/make_variants.py && bash tools/run_variants_vm.sh
```

Note: the delivered `renders/` were produced by `tests/capture.sh`; `verifier/verify.py` also produces its
own nine PNGs, in a temp directory, during the full RENDER group (deleted unless `--keep-temp`).
