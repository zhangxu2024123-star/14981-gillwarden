#!/usr/bin/env python3
"""GILLWARDEN (order 14981) - deterministic packaging.

  python tools/package.py

Writes
  ../14981/../SHA256SUMS.txt                  sha256 of every shipped file (not of itself)
  ../14981_gillwarden_v1.zip                  zip whose root is 14981/, deterministic order & timestamps
  ../14981_gillwarden_v1.zip.sha256           "sha256  filename  size"

Excluded from the zip: .godot/, __pycache__/, *.pyc, variants/ (negative controls are generated on demand
by tools/make_variants.py), temp/_vm files, .git/, any *.tgz.
"""
import hashlib
import os
import sys
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent                       # .../b2_20261228_pm/14981
PARENT = ROOT.parent                     # .../b2_20261228_pm
ZIP_PATH = PARENT / "14981_gillwarden_v1.zip"
SHA_PATH = PARENT / "14981_gillwarden_v1.zip.sha256"
ARC_ROOT = "14981"
ZIP_TIME = (2026, 12, 28, 0, 0, 0)

EXCLUDE_DIRS = {".godot", "__pycache__", ".pytest_cache", ".git", "_vm", "variants", ".import"}
EXCLUDE_SUFFIX = {".pyc", ".pyo", ".tmp", ".tgz", ".zip"}
EXCLUDE_NAMES = {"SHA256SUMS.txt", ".DS_Store", "Thumbs.db"}


def sha256_bytes(data):
    return hashlib.sha256(data).hexdigest()


def included_files():
    out = []
    for dirpath, dirnames, filenames in os.walk(ROOT):
        dirnames[:] = sorted(d for d in dirnames if d not in EXCLUDE_DIRS)
        for name in sorted(filenames):
            if name in EXCLUDE_NAMES or os.path.splitext(name)[1].lower() in EXCLUDE_SUFFIX:
                continue
            p = Path(dirpath) / name
            out.append(p.relative_to(ROOT).as_posix())
    return sorted(out)


def main():
    files = included_files()
    # SHA256SUMS.txt (inside the folder; excludes itself)
    lines = []
    for rel in files:
        data = (ROOT / rel).read_bytes()
        lines.append("%s  %s" % (sha256_bytes(data), rel))
    with open(str(ROOT / "SHA256SUMS.txt"), "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
    # the zip also contains SHA256SUMS.txt
    zip_rels = sorted(files + ["SHA256SUMS.txt"])
    if ZIP_PATH.exists():
        ZIP_PATH.unlink()
    with zipfile.ZipFile(ZIP_PATH, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for rel in zip_rels:
            data = (ROOT / rel).read_bytes()
            info = zipfile.ZipInfo(ARC_ROOT + "/" + rel, date_time=ZIP_TIME)
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = (0o644 & 0xFFFF) << 16
            info.create_system = 3
            z.writestr(info, data)
    zdata = ZIP_PATH.read_bytes()
    zsha = sha256_bytes(zdata)
    with open(str(SHA_PATH), "w", encoding="utf-8", newline="\n") as f:
        f.write("%s  %s  %d bytes\n" % (zsha, ZIP_PATH.name, len(zdata)))
    total = sum((ROOT / r).stat().st_size for r in zip_rels)
    print("files in zip: %d (root %s/)" % (len(zip_rels), ARC_ROOT))
    print("uncompressed bytes: %d" % total)
    print("zip: %s" % ZIP_PATH)
    print("zip bytes: %d" % len(zdata))
    print("zip sha256: %s" % zsha)
    print("sha file: %s" % SHA_PATH)
    # quick self-check
    with zipfile.ZipFile(ZIP_PATH) as z:
        bad = z.testzip()
        names = z.namelist()
    if bad is not None:
        raise SystemExit("zip self-test failed: " + bad)
    if any("variants/" in n or ".godot/" in n or "__pycache__" in n for n in names):
        raise SystemExit("excluded content leaked into the zip")
    print("zip self-test: OK (%d entries)" % len(names))


if __name__ == "__main__":
    sys.exit(main())
