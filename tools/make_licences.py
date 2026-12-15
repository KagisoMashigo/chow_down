#!/usr/bin/env python3
"""Writes LICENCES.txt, which the privacy policy links to, from the last Android release build.

    flutter build apk --release
    python3 tools/make_licences.py
"""
import gzip
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
NOTICES = ROOT / "build/app/intermediates/flutter/release/flutter_assets/NOTICES.Z"
RULE = "\n" + "-" * 80 + "\n"

parts = [
    f"{font}\n\n" + (ROOT / f"assets/fonts/OFL-{font}.txt").read_text().strip()
    for font in ("Outfit", "Lato")
]
parts.append(gzip.decompress(NOTICES.read_bytes()).decode().strip())
(ROOT / "LICENCES.txt").write_text(RULE.join(parts) + "\n")
