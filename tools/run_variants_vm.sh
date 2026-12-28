#!/usr/bin/env bash
# GILLWARDEN (14981) - run the independent verifier (logic groups) on the three negative controls.
set -uo pipefail
cd "$(dirname "$0")/.."
mkdir -p verifier/logs
for v in no_link_bonus paper_armor leaky_restart; do
  python3 verifier/verify.py --candidate "variants/$v" --skip-render \
    --json "verifier/logs/verify_variant_$v.json" --log-dir "verifier/logs/variant_$v" \
    > "verifier/logs/verify_variant_$v.console.log" 2>&1
  rc=$?
  echo "$v exit=$rc  $(grep 'VERDICT' "verifier/logs/verify_variant_$v.console.log" | tail -1)"
done
