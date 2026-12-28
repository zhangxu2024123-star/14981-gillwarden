#!/usr/bin/env bash
# GILLWARDEN (14981) - headless suite: core TAP tests + scene-input test + starter smoke.
# Render evidence is produced separately (see README "Verify it yourself").
# Requirements: bash, Godot 4.8 linux binary, writable ./logs.
set -uo pipefail
cd "$(dirname "$0")/.."
G="${GODOT_BIN:-$HOME/tools/godot48/Godot_v4.8-stable_linux.x86_64}"
mkdir -p logs
echo "== Godot =="
"$G" --version
echo "== headless core tests (TAP) =="
"$G" --headless --path reference --script "$PWD/tests/test_core.gd" > logs/test_core.log 2>&1
CORE=$?
echo "core_exit=$CORE ok=$(grep -c '^ok' logs/test_core.log || true)"
grep '^not ok' logs/test_core.log || true
tail -2 logs/test_core.log
echo "== headless scene / input-path test =="
"$G" --headless --path reference --script "$PWD/tests/test_scene.gd" > logs/test_scene.log 2>&1
SCENE=$?
echo "scene_exit=$SCENE ok=$(grep -c '^ok' logs/test_scene.log || true)"
grep '^not ok' logs/test_scene.log || true
tail -2 logs/test_scene.log
echo "== starter smoke (intentionally incomplete, must still boot) =="
"$G" --headless --path starter --quit-after 5 > logs/starter_smoke.log 2>&1
echo "starter_smoke_exit=$?"
grep -E 'STARTER_READY|SCRIPT ERROR|Parse Error' logs/starter_smoke.log | head -5 || true
echo "== script-error scan (a swallowed runtime error must fail the suite) =="
FAILSCAN=0
if grep -q 'SCRIPT ERROR' logs/test_core.log logs/test_scene.log; then
  echo "SCRIPT_ERRORS_FOUND"
  grep -n 'SCRIPT ERROR' logs/test_core.log logs/test_scene.log || true
  FAILSCAN=1
else
  echo "no_script_errors"
fi
echo "ALL_HEADLESS_DONE core=$CORE scene=$SCENE scan=$FAILSCAN"
if [ "$CORE" -ne 0 ] || [ "$SCENE" -ne 0 ] || [ "$FAILSCAN" -ne 0 ]; then exit 1; fi
exit 0
