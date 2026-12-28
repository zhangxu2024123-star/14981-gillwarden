#!/usr/bin/env python3
"""GILLWARDEN (order 14981) - independent, executable acceptance verifier.

    python3 verifier/verify.py --candidate reference \
        --godot /home/ops/tools/godot48/Godot_v4.8-stable_linux.x86_64 \
        --json verifier/logs/verify_reference.json --log-dir verifier/logs/reference

Groups (all blocking):
  STATIC  files / project settings / pinned content.json + WAV sha256 / WAV headers /
          provenance / public-API text / capture-mode presence / no network or external IP.
  HARNESS copies the candidate to a temp dir, injects verifier/harness_core.gd, runs
          `godot --headless --script ...`, drives the documented core API with its own
          probes and its OWN "Warden-2" pilot, and collects the harness JSON.
  RENDER  (needs xvfb-run; skipped with --skip-render) launches the real game under
          Xvfb + llvmpipe with the documented `--capture-dir=... --scenario=full` mode,
          then validates nine 1280x720 PNGs, the victory/defeat/restart log lines and
          the real WAV loading / playback positions.

Exit codes: 0 accepted (every blocking check passed), 1 rejected, 2 verifier/env error.
Requires Python 3.8+, Godot 4.8, and (for RENDER) xvfb-run on Linux.
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import wave
from datetime import datetime, timezone
from pathlib import Path

HERE = Path(__file__).resolve().parent
HARNESS = HERE / "harness_core.gd"

EXPECTED_CONTENT_SHA256 = "95c8d9e44792128a000ae911b0addff91d7f1d6f4fdbf8a6b3e04722a8ec51aa"
EXPECTED_AUDIO = {
    "music_loop.wav": "3598046c51aeedf02425c3f6f54b89f0d22b8fb18ba13dd040baa92801f6fbd0",
    "sfx_burst.wav": "c3f94258e0034499cf333c934f4b151f68bdb13ec0204f32f5c0539fcaf03776",
    "sfx_click.wav": "5b79e1d3d35dfbc3df35557481b93f49e28335a00f76af95d626d66491ec73dd",
    "sfx_defeat.wav": "c1d5600c11ede9a2ec8fdfac7cccb80f308af10cddcd455ce6979ec77bfeca44",
    "sfx_kill.wav": "81e95c1133c273e11a1c1e9d820fb81f54752eb0aa4a9dcb5365228fc2eff249",
    "sfx_leak.wav": "82709f40e7c06f4b094e46598b747519df4ad4ca983a2ce8af1ea1e7808b24d6",
    "sfx_mend.wav": "dc4ea9a6ced87fa1d7942e7e6ee991b8a4d89659876ecc1cdc1af9d48ef3454a",
    "sfx_place.wav": "a4240d6841942a43b85edc9ea8b6fa516c647159f1d3689388b1c3758ef75550",
    "sfx_sell.wav": "0fa3d5d272e9d66c8b39f2eea20c37a8f8fd4ab591c3d220e4645582c009c20b",
    "sfx_upgrade.wav": "871d430d9c9d79ee1c24c88d509291ff1100c41d8697a2495529d90f783113ff",
    "sfx_victory.wav": "e31dd97eeee9215b0c630a510c6b248a91dc04fc4c30350e40077f487aa345b2",
    "sfx_wave.wav": "05aed08615f68ddd04ea6716d157e893382684d11b31259c9d3269d93e81c5f4",
}
AUDIO_DURATION = {  # seconds, +/- tolerance 0.06
    "music_loop.wav": 16.0, "sfx_burst.wav": 1.0, "sfx_click.wav": 0.08, "sfx_defeat.wav": 2.8,
    "sfx_kill.wav": 0.16, "sfx_leak.wav": 0.5, "sfx_mend.wav": 0.95, "sfx_place.wav": 0.24,
    "sfx_sell.wav": 0.3, "sfx_upgrade.wav": 0.55, "sfx_victory.wav": 3.2, "sfx_wave.wav": 1.2,
}
SHOT_NAMES = ["01_title.png", "02_build_plan.png", "03_combat_early.png", "04_combat_mid.png",
              "05_matriarch.png", "06_victory.png", "07_restart_after_victory.png",
              "08_defeat.png", "09_restart_after_defeat.png"]
REQUIRED = ["project.godot", "main.tscn", "scripts/core.gd", "scripts/main.gd",
            "data/content.json", "audio/PROVENANCE.txt"]
API_FUNCS = ["start_game", "advance", "place_tower", "sell_tower", "upgrade_tower", "set_target_mode",
             "cycle_target_mode", "use_skill", "call_next_wave", "toggle_pause", "set_paused",
             "drain_events", "summary", "score", "tower_id_at", "get_tower", "is_buildable",
             "upgrade_cost", "tower_upgrade_cost", "skill_cooldown", "_spawn_enemy", "_sample_route",
             "_pick_target", "_slow_at", "_damage_enemy", "_reap_dead", "_refresh_links",
             "_compute_effective"]
CAP_RE = re.compile(
    r"^CAPTURE (\S+) (\d+)x(\d+) err=(-?\d+) shots=(\d+) sim=([\d.]+) state=(\w+) phase=(\w+) "
    r"wave=(\d+) integrity=(\d+) gold=(\d+) towers=(\d+) links=(\d+) enemies=(\d+) "
    r"music_playing=(\w+) music_pos=([\d.]+) audio_loaded=(\d+) speed=x(\d+)")
RESULT_RE = re.compile(r"^RESULT (victory|defeat)=(true|false) (\{.*\})\s*$")
RESTART_RE = re.compile(r"^RESTART_AFTER_(VICTORY|DEFEAT) state=(\w+) phase=(\w+) wave=(\d+) "
                        r"integrity=(\d+) gold=(\d+) towers=(\d+)")
DONE_RE = re.compile(r"^CAPTURE_DONE shots=(\d+)")

CHECKS = []
LOG_LINES = []
RENDER_SKIPPED = False


def say(line=""):
    LOG_LINES.append(str(line))
    print(str(line), flush=True)


def add(group, ident, ok, detail=""):
    CHECKS.append({"group": group, "id": ident, "ok": bool(ok), "detail": str(detail)[:600]})
    say("%s [%s] %s%s" % ("PASS" if ok else "FAIL", group, ident, (" - " + str(detail)[:300]) if detail != "" else ""))
    return bool(ok)


def guard(group, ident, fn):
    try:
        ok, detail = fn()
    except Exception as exc:  # noqa: BLE001
        ok, detail = False, "EXC %s: %s" % (type(exc).__name__, str(exc)[:300])
    return add(group, ident, bool(ok), detail)


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def read_text(path):
    return Path(path).read_text(encoding="utf-8", errors="replace")


def png_size(path):
    with open(path, "rb") as f:
        head = f.read(24)
    if len(head) < 24 or head[:8] != b"\x89PNG\r\n\x1a\n" or head[12:16] != b"IHDR":
        return None
    return (int.from_bytes(head[16:20], "big"), int.from_bytes(head[20:24], "big"))


def find_godot(explicit):
    cands = []
    if explicit:
        cands.append(explicit)
    if os.environ.get("GODOT_BIN"):
        cands.append(os.environ["GODOT_BIN"])
    for name in ("godot4.8", "godot48", "godot4", "godot"):
        w = shutil.which(name)
        if w:
            cands.append(w)
    cands.append(str(Path.home() / "tools" / "godot48" / "Godot_v4.8-stable_linux.x86_64"))
    for c in cands:
        if c and Path(c).exists():
            return str(c)
    return None


def find_xvfb():
    return shutil.which("xvfb-run")


# ------------------------------------------------------------------ STATIC
def run_static(cand):
    def _required():
        missing = [r for r in REQUIRED if not (cand / r).exists()]
        missing += ["audio/" + a for a in EXPECTED_AUDIO if not (cand / "audio" / a).exists()]
        return not missing, "missing: " + ",".join(missing) if missing else "required files present (incl. 12 WAVs)"
    guard("STATIC", "files.required", _required)

    def _project():
        txt = read_text(cand / "project.godot")
        need = ["config_version=5", 'run/main_scene="res://main.tscn"', "viewport_width=1280",
                "viewport_height=720", 'renderer/rendering_method="gl_compatibility"', "4.8"]
        miss = [n for n in need if n not in txt]
        return not miss, "missing: " + ",".join(miss) if miss else "Godot 4.8, 1280x720, GL Compatibility, main.tscn"
    guard("STATIC", "project.settings", _project)

    def _main_scene():
        txt = read_text(cand / "main.tscn")
        ok = "ExtResource(" in txt and "main.gd" in txt and "Control" in txt
        return ok, "main.tscn references scripts/main.gd on a Control"
    guard("STATIC", "main.scene", _main_scene)

    def _content_pin():
        p = cand / "data" / "content.json"
        got = sha256(p)
        return got == EXPECTED_CONTENT_SHA256, "sha256=%s%s" % (got[:16], "" if got == EXPECTED_CONTENT_SHA256 else " (expected 95c8d9e4...)")
    guard("STATIC", "content.pinned_sha256", _content_pin)

    def _audio_pin():
        bad = []
        for name, want in EXPECTED_AUDIO.items():
            p = cand / "audio" / name
            if not p.exists() or sha256(p) != want:
                bad.append(name)
        return not bad, "mismatched: " + ",".join(bad) if bad else "all 12 WAV sha256 match the canonical procedural set"
    guard("STATIC", "audio.pinned_sha256", _audio_pin)

    def _audio_headers():
        bad = []
        for name in EXPECTED_AUDIO:
            p = cand / "audio" / name
            try:
                with wave.open(str(p), "rb") as w:
                    ch, sw, fr, nf = w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getnframes()
                    dur = nf / float(fr)
                if ch != 1 or sw != 2 or fr != 44100 or abs(dur - AUDIO_DURATION[name]) > 0.06:
                    bad.append("%s(%dch/%dbit/%dHz/%.2fs)" % (name, ch, sw * 8, fr, dur))
            except Exception as exc:  # noqa: BLE001
                bad.append("%s:%s" % (name, type(exc).__name__))
        return not bad, "; ".join(bad) if bad else "12 WAVs: 44.1 kHz mono 16-bit, documented durations"
    guard("STATIC", "audio.wav_headers", _audio_headers)

    def _provenance():
        p = cand / "audio" / "PROVENANCE.txt"
        txt = read_text(p)
        ok = "seed 14981" in txt and sum(1 for n, h in EXPECTED_AUDIO.items() if h in txt) == len(EXPECTED_AUDIO)
        return ok, "PROVENANCE.txt lists the synthesised recipe, seed and all 12 sha256"
    guard("STATIC", "audio.provenance", _provenance)

    def _api_text():
        txt = read_text(cand / "scripts" / "core.gd")
        miss = [n for n in API_FUNCS if ("func " + n + "(") not in txt]
        return not miss, "missing: " + ",".join(miss) if miss else "all %d documented functions are present in core.gd" % len(API_FUNCS)
    guard("STATIC", "scripts.api_surface", _api_text)

    def _capture_text():
        txt = read_text(cand / "scripts" / "main.gd")
        miss = [n for n in ["--capture-dir", "--scenario", "save_png", "CAPTURE_DONE"] if n not in txt]
        return not miss, "missing: " + ",".join(miss) if miss else "main.gd implements the documented capture mode"
    guard("STATIC", "scripts.capture_mode", _capture_text)

    def _no_network():
        bad = []
        for p in list(cand.rglob("*.gd")) + list(cand.rglob("*.tscn")) + [cand / "project.godot"]:
            if not p.exists():
                continue
            txt = read_text(p)
            for tok in ("http://", "https://", "HTTPRequest", "WebSocketPeer", "OS.execute", "OS.shell_open"):
                if tok in txt:
                    bad.append("%s:%s" % (p.name, tok))
        return not bad, "external network/exec tokens: " + "; ".join(bad) if bad else "no network / shell-exec tokens in game sources"
    guard("STATIC", "sources.no_network_or_exec", _no_network)

    def _no_external_media():
        # Every shipped byte outside audio/ and data/ must be small source text.
        big = []
        for p in cand.rglob("*"):
            if not p.is_file():
                continue
            rel = p.relative_to(cand).as_posix()
            if rel.startswith(".godot/") or rel.startswith("audio/"):
                continue
            if p.suffix.lower() in (".png", ".jpg", ".jpeg", ".svg", ".webp", ".ogg", ".mp3", ".ttf", ".otf", ".woff", ".blend", ".glb"):
                big.append(rel)
            elif p.suffix.lower() not in (".gd", ".tscn", ".tres", ".json", ".txt", ".md", ".godot", ".cfg", ".import", ".uid"):
                big.append(rel)
        return not big, "unexpected external asset files: " + ",".join(big[:10]) if big else "no external image/font/audio files (art is procedural)"
    guard("STATIC", "sources.original_procedural_assets", _no_external_media)


# ------------------------------------------------------------------ HARNESS
def run_harness(godot, cand, tmp, log_dir):
    ws = tmp / "candidate"
    ignore = shutil.ignore_patterns(".godot", "__pycache__", "*.pyc", "logs", "renders", "_vm", ".git", "variants")
    shutil.copytree(cand, ws, ignore=ignore)
    shutil.copyfile(HARNESS, ws / "__verify_harness.gd")
    out_json = tmp / "harness_out.json"
    cmd = [godot, "--headless", "--path", str(ws), "--script", str(ws / "__verify_harness.gd"), "--", "--out=" + str(out_json)]
    say("HARNESS CMD: " + " ".join(cmd))
    try:
        proc = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=300,
                              encoding="utf-8", errors="replace")
        output, code = proc.stdout or "", proc.returncode
    except subprocess.TimeoutExpired as exc:
        output, code = "HARNESS TIMEOUT after 300 s\n" + str(exc.output or ""), -9
    except Exception as exc:  # noqa: BLE001
        output, code = "HARNESS LAUNCH ERROR %s: %s" % (type(exc).__name__, exc), -8
    if log_dir:
        try:
            (log_dir / "harness.log").write_text(output, encoding="utf-8")
        except Exception:  # noqa: BLE001
            pass
    say(output[-14000:])
    add("HARNESS", "exit_and_report", code == 0 and out_json.is_file(),
        "exit=%s report_exists=%s" % (code, out_json.is_file()))
    data = None
    if out_json.is_file():
        try:
            data = json.loads(out_json.read_text(encoding="utf-8"))
        except Exception as exc:  # noqa: BLE001
            add("HARNESS", "report_json_parses", False, "%s: %s" % (type(exc).__name__, exc))
    if data is None:
        add("HARNESS", "report_json_parses", False, "no harness report written")
        return {}
    hchecks = data.get("checks") or []
    for c in hchecks:
        add("HARNESS", str(c.get("id", "?")), bool(c.get("ok", False)), str(c.get("detail", "")))
    add("HARNESS", "report_counts_consistent", int(data.get("passed", -1)) + int(data.get("failed", -1)) == len(hchecks)
        and int(data.get("failed", -1)) == sum(1 for c in hchecks if not c.get("ok", False)),
        "harness passed=%s failed=%s checks=%d" % (data.get("passed"), data.get("failed"), len(hchecks)))
    return data


# ------------------------------------------------------------------ RENDER
def parse_render_log(text):
    caps, results, restarts, done = [], [], [], None
    for line in text.splitlines():
        m = CAP_RE.match(line)
        if m:
            caps.append({
                "file": m.group(1), "w": int(m.group(2)), "h": int(m.group(3)), "err": int(m.group(4)),
                "shots": int(m.group(5)), "sim": float(m.group(6)), "state": m.group(7), "phase": m.group(8),
                "wave": int(m.group(9)), "integrity": int(m.group(10)), "gold": int(m.group(11)),
                "towers": int(m.group(12)), "links": int(m.group(13)), "enemies": int(m.group(14)),
                "music_playing": m.group(15) == "true", "music_pos": float(m.group(16)),
                "audio_loaded": int(m.group(17)), "speed": int(m.group(18)),
            })
            continue
        m = RESULT_RE.match(line)
        if m:
            try:
                results.append({"kind": m.group(1), "flag": m.group(2) == "true", "summary": json.loads(m.group(3))})
            except Exception:  # noqa: BLE001
                results.append({"kind": m.group(1), "flag": False, "summary": {}, "bad_json": True})
            continue
        m = RESTART_RE.match(line)
        if m:
            restarts.append({"after": m.group(1), "state": m.group(2), "phase": m.group(3), "wave": int(m.group(4)),
                             "integrity": int(m.group(5)), "gold": int(m.group(6)), "towers": int(m.group(7))})
            continue
        m = DONE_RE.match(line)
        if m:
            done = int(m.group(1))
    return caps, results, restarts, done


def run_render(godot, cand, tmp, log_dir):
    xvfb = find_xvfb()
    if not xvfb:
        add("RENDER", "xvfb_run_available", False, "xvfb-run not found; RENDER group cannot run (use --skip-render on non-Linux hosts)")
        return {}
    ws = tmp / "render_ws"
    ignore = shutil.ignore_patterns(".godot", "__pycache__", "*.pyc", "logs", "renders", "_vm", ".git", "variants")
    shutil.copytree(cand, ws, ignore=ignore)
    shots = tmp / "shots"
    shots.mkdir(exist_ok=True)
    cmd = [xvfb, "-a", "--server-args=-screen 0 1280x720x24", "env", "LIBGL_ALWAYS_SOFTWARE=1", godot,
           "--path", str(ws), "--rendering-method", "gl_compatibility", "--resolution", "1280x720",
           "--", "--capture-dir=" + str(shots), "--scenario=full"]
    say("RENDER CMD: " + " ".join(cmd))
    try:
        proc = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=560,
                              encoding="utf-8", errors="replace")
        output, code = proc.stdout or "", proc.returncode
    except subprocess.TimeoutExpired as exc:
        output, code = "RENDER TIMEOUT after 560 s\n" + str(exc.output or ""), -9
    except Exception as exc:  # noqa: BLE001
        output, code = "RENDER LAUNCH ERROR %s: %s" % (type(exc).__name__, exc), -8
    if log_dir:
        try:
            (log_dir / "render.log").write_text(output, encoding="utf-8")
        except Exception:  # noqa: BLE001
            pass
    say(output[-12000:])
    add("RENDER", "exit_zero", code == 0, "exit=%s" % code)
    caps, results, restarts, done = parse_render_log(output)
    add("RENDER", "capture_done", done == 9, "CAPTURE_DONE shots=%s" % done)
    names = [c["file"] for c in caps]
    add("RENDER", "capture_lines", len(caps) == 9 and names == SHOT_NAMES or sorted(names) == sorted(SHOT_NAMES),
        "captured %d: %s" % (len(caps), ",".join(names)))
    dims_ok = len(caps) > 0 and all(c["w"] == 1280 and c["h"] == 720 and c["err"] == 0 for c in caps)
    add("RENDER", "capture_lines_1280x720", dims_ok, "all capture lines report 1280x720 err=0")
    files = [shots / n for n in SHOT_NAMES]
    exists = all(p.is_file() for p in files)
    add("RENDER", "png_files_exist", exists, "missing: " + ",".join(n for n, p in zip(SHOT_NAMES, files) if not p.is_file()))
    if exists:
        sizes = [png_size(p) for p in files]
        okdim = all(s == (1280, 720) for s in sizes)
        add("RENDER", "png_headers_1280x720", okdim, str(sizes))
        bytes_ = [p.stat().st_size for p in files]
        hashes = [sha256(p) for p in files]
        add("RENDER", "png_nonblank_and_distinct",
            all(b > 30000 for b in bytes_) and len(set(hashes)) == 9,
            "bytes=%s distinct=%d/9" % (bytes_, len(set(hashes))))
    else:
        add("RENDER", "png_headers_1280x720", False, "no PNG files")
        add("RENDER", "png_nonblank_and_distinct", False, "no PNG files")

    def _shot(name):
        for c in caps:
            if c["file"] == name:
                return c
        return {}

    c01, c02, c03, c04, c05, c06, c07, c08, c09 = (_shot(n) for n in SHOT_NAMES)
    add("RENDER", "title_shot", c01.get("state") == "title" and c01.get("wave") == 0 and c01.get("towers") == 0,
        "01_title: state=%s wave=%s towers=%s" % (c01.get("state"), c01.get("wave"), c01.get("towers")))
    add("RENDER", "build_plan_shot", c02.get("state") == "playing" and c02.get("phase") == "prep" and c02.get("gold") == 260,
        "02_build_plan: state=%s phase=%s gold=%s" % (c02.get("state"), c02.get("phase"), c02.get("gold")))
    add("RENDER", "early_combat_shot", c03.get("state") == "playing" and c03.get("phase") == "combat"
        and c03.get("wave") == 0 and c03.get("enemies", 0) >= 5 and c03.get("towers", 0) >= 3,
        "03: wave=%s enemies=%s towers=%s" % (c03.get("wave"), c03.get("enemies"), c03.get("towers")))
    add("RENDER", "mid_combat_shot", c04.get("state") == "playing" and c04.get("phase") == "combat"
        and c04.get("wave", 0) >= 4 and c04.get("enemies", 0) >= 4 and c04.get("links", 0) >= 4,
        "04: wave=%s enemies=%s links=%s" % (c04.get("wave"), c04.get("enemies"), c04.get("links")))
    add("RENDER", "boss_shot", c05.get("state") == "playing" and c05.get("wave", 0) >= 7 and c05.get("enemies", 0) >= 4
        and c05.get("towers", 0) >= 8, "05: wave=%s enemies=%s towers=%s" % (c05.get("wave"), c05.get("enemies"), c05.get("towers")))
    add("RENDER", "state_progression", c01.get("state") == "title" and c03.get("phase") == "combat"
        and c04.get("wave", 0) > c03.get("wave", 0) and c05.get("wave", 0) > c04.get("wave", 0)
        and c06.get("state") == "victory" and c08.get("state") == "defeat",
        "title -> combat w%d -> combat w%d -> boss w%d -> victory -> defeat" % (c03.get("wave", -1), c04.get("wave", -1), c05.get("wave", -1)))
    # RESULT lines
    vr = next((r for r in results if r["kind"] == "victory"), None)
    dr = next((r for r in results if r["kind"] == "defeat"), None)
    vs = (vr or {}).get("summary", {})
    ds = (dr or {}).get("summary", {})
    add("RENDER", "victory_result", bool(vr and vr["flag"] and vr.get("summary", {}).get("victory") is True
                                          and int(vs.get("waves_cleared", -1)) == 10 and int(vs.get("integrity", 0)) > 0
                                          and int(vs.get("kills", -1)) + int(vs.get("leaks", -1)) == 366
                                          and int(vs.get("links", 0)) >= 6 and int(vs.get("upgrades", 0)) >= 8),
        "victory summary: waves=%s integrity=%s kills=%s leaks=%s links=%s upgrades=%s score=%s" % (
            vs.get("waves_cleared"), vs.get("integrity"), vs.get("kills"), vs.get("leaks"), vs.get("links"), vs.get("upgrades"), vs.get("score")))
    add("RENDER", "defeat_result", bool(dr and dr["flag"] and ds.get("defeat") is True
                                         and int(ds.get("integrity", -1)) == 0 and int(ds.get("leaks", -1)) == 20
                                         and int(ds.get("kills", -1)) == 0 and int(ds.get("wave_index", -1)) == 1),
        "defeat summary: integrity=%s leaks=%s kills=%s wave_index=%s" % (
            ds.get("integrity"), ds.get("leaks"), ds.get("kills"), ds.get("wave_index")))
    rv = next((r for r in restarts if r["after"] == "VICTORY"), {})
    rd = next((r for r in restarts if r["after"] == "DEFEAT"), {})
    fresh_ok = lambda r: (r.get("state") == "playing" and r.get("phase") == "prep" and r.get("wave") == 0
                          and r.get("integrity") == 20 and r.get("gold") == 260 and r.get("towers") == 0)
    add("RENDER", "restart_after_victory", fresh_ok(rv) and c07.get("state") == "playing" and c07.get("phase") == "prep"
        and c07.get("gold") == 260 and c07.get("integrity") == 20 and c07.get("towers") == 0 and c07.get("wave") == 0,
        "07: state=%s phase=%s wave=%s integrity=%s gold=%s towers=%s" % (
            c07.get("state"), c07.get("phase"), c07.get("wave"), c07.get("integrity"), c07.get("gold"), c07.get("towers")))
    add("RENDER", "restart_after_defeat", fresh_ok(rd) and c09.get("state") == "playing" and c09.get("phase") == "prep"
        and c09.get("gold") == 260 and c09.get("integrity") == 20 and c09.get("towers") == 0 and c09.get("wave") == 0,
        "09: state=%s phase=%s wave=%s integrity=%s gold=%s towers=%s" % (
            c09.get("state"), c09.get("phase"), c09.get("wave"), c09.get("integrity"), c09.get("gold"), c09.get("towers")))
    add("RENDER", "audio_loaded_and_playing",
        len(caps) >= 9 and all(c["audio_loaded"] == 12 for c in caps)
        and sum(1 for c in caps if c["music_playing"]) >= 8
        and len(set(round(c["music_pos"], 1) for c in caps if c["music_playing"])) >= 3,
        "audio_loaded=12 in all; music_playing true in %d/9; distinct playback positions=%d" % (
            sum(1 for c in caps if c["music_playing"]), len(set(round(c["music_pos"], 1) for c in caps if c["music_playing"]))))
    add("RENDER", "speed_toggle_used", any(c["speed"] == 3 for c in caps if c.get("state") == "playing")
        and c09.get("speed") == 1, "speeds seen: " + ",".join(str(c["speed"]) for c in caps))
    return {"captures": caps, "results": results, "restarts": restarts, "done": done}


# ------------------------------------------------------------------ MAIN
def main():
    global RENDER_SKIPPED
    ap = argparse.ArgumentParser(description="GILLWARDEN 14981 independent verifier")
    ap.add_argument("--candidate", required=True, help="project workspace to judge (reference | starter | variant dir)")
    ap.add_argument("--godot", default=None, help="Godot 4.8 executable (else $GODOT_BIN, PATH, ~/tools/godot48/...)")
    ap.add_argument("--json", default=None, help="write the JSON report here")
    ap.add_argument("--log-dir", default=None, help="write harness.log / render.log / verify.log here")
    ap.add_argument("--skip-render", action="store_true", help="run STATIC + HARNESS only (no Xvfb)")
    ap.add_argument("--keep-temp", action="store_true", help="keep the temp harness copy + shots for debugging")
    args = ap.parse_args()
    started = time.time()
    cand = Path(args.candidate).resolve()
    if not cand.is_dir():
        say("VERIFIER ENV ERROR: candidate directory not found: " + str(cand))
        return 2
    log_dir = Path(args.log_dir).resolve() if args.log_dir else None
    if log_dir:
        log_dir.mkdir(parents=True, exist_ok=True)
    godot = find_godot(args.godot)
    if not godot:
        say("VERIFIER ENV ERROR: Godot 4.8 executable not found (use --godot or $GODOT_BIN)")
        return 2
    try:
        ver = subprocess.run([godot, "--version"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=60,
                             encoding="utf-8", errors="replace").stdout.strip()
    except Exception as exc:  # noqa: BLE001
        say("VERIFIER ENV ERROR: cannot run godot --version: %s" % exc)
        return 2
    say("GILLWARDEN verifier - order 14981")
    say("candidate: " + str(cand))
    say("godot: %s (%s)" % (godot, ver))
    if not ver.startswith("4.8"):
        say("NOTE: verifier was validated against Godot 4.8; got " + ver)
    if not HARNESS.is_file():
        say("VERIFIER ENV ERROR: harness_core.gd missing next to verify.py")
        return 2
    if not args.skip_render and not find_xvfb():
        say("NOTE: xvfb-run not found - RENDER group will be reported as failed; use --skip-render for logic-only runs")

    run_static(cand)
    tmp = Path(tempfile.mkdtemp(prefix="gw14981_"))
    try:
        harness = run_harness(godot, cand, tmp, log_dir)
        RENDER_SKIPPED = bool(args.skip_render)
        render = {}
        if not args.skip_render:
            render = run_render(godot, cand, tmp, log_dir)
        if args.keep_temp:
            say("temp kept at: " + str(tmp))
    finally:
        if not args.keep_temp:
            shutil.rmtree(tmp, ignore_errors=True)

    ok_count = sum(1 for c in CHECKS if c["ok"])
    total = len(CHECKS)
    groups = {}
    for c in CHECKS:
        g = groups.setdefault(c["group"], {"ok": 0, "total": 0})
        g["total"] += 1
        g["ok"] += 1 if c["ok"] else 0
    accepted = ok_count == total and total > 0
    report = {
        "order": 14981, "title": "GILLWARDEN - Lanterns of the Hollow Vein", "tool": "independent verifier 1.0",
        "candidate": str(cand), "godot": godot, "godot_version": ver, "render_skipped": RENDER_SKIPPED,
        "started_utc": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "elapsed_s": round(time.time() - started, 1),
        "verdict": "ACCEPT" if accepted else "REJECT", "passed": accepted,
        "ok": ok_count, "total": total, "groups": groups,
        "pilot": (harness or {}).get("pilot"), "idle": (harness or {}).get("idle"),
        "checks": CHECKS,
    }
    if args.json:
        out = Path(args.json)
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(json.dumps(report, ensure_ascii=False, indent=1), encoding="utf-8")
        say("report written: " + str(out))
    if log_dir:
        try:
            (log_dir / "verify.log").write_text("\n".join(LOG_LINES) + "\n", encoding="utf-8")
        except Exception:  # noqa: BLE001
            pass
    say("")
    say("==== GILLWARDEN VERDICT: %s  (%d/%d checks, groups: %s) ====" % (
        report["verdict"], ok_count, total, ", ".join("%s %d/%d" % (k, v["ok"], v["total"]) for k, v in groups.items())))
    say("pilot: " + json.dumps((harness or {}).get("pilot") or {}, ensure_ascii=False))
    say("idle: " + json.dumps((harness or {}).get("idle") or {}, ensure_ascii=False))
    return 0 if accepted else 1


if __name__ == "__main__":
    sys.exit(main())
