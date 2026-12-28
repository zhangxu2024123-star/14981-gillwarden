#!/usr/bin/env bash
# GILLWARDEN (14981) - real-renderer evidence: Xvfb + llvmpipe + the game's own
# --capture-dir/--scenario=full mode.  Produces the nine 1280x720 PNGs in renders/.
# Requirements: bash, Godot 4.8 linux binary, xvfb-run (Xvfb), a writable ./renders, ./logs.
set -uo pipefail
cd "$(dirname "$0")/.."
G="${GODOT_BIN:-$HOME/tools/godot48/Godot_v4.8-stable_linux.x86_64}"
mkdir -p renders logs
rm -f renders/*.png
timeout 460s xvfb-run -a --server-args="-screen 0 1280x720x24" \
  env LIBGL_ALWAYS_SOFTWARE=1 "$G" --path reference --rendering-method gl_compatibility \
  --resolution 1280x720 -- --capture-dir="$PWD/renders" --scenario=full > logs/capture_vm.log 2>&1
CAP=$?
echo "capture_exit=$CAP"
grep -E '^CAPTURE|^RESULT|^RESTART|SCRIPT ERROR|Parse Error' logs/capture_vm.log | tail -30
echo "png_count=$(ls renders/*.png 2>/dev/null | wc -l)"
exit $CAP
