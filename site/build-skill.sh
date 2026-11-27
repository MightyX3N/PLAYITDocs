#!/usr/bin/env bash
# Packs skill/playit-integration into build/playit-integration.skill (a zip with the
# folder at its root), adding the docs as references/ and the examples as scripts/,
# so the skill always carries the same text as the docs and the website.
set -euo pipefail
cd "$(dirname "$0")/.."
out=build/skill/playit-integration
rm -rf build/skill build/playit-integration.skill && mkdir -p "$out/references" "$out/scripts"
cp skill/playit-integration/SKILL.md "$out/"
cp docs/*.md "$out/references/"
cp examples/playit_client.py examples/playit.sh "$out/scripts/"
python3 - "$out" build/playit-integration.skill <<'PY'
import sys, zipfile, pathlib
src, dst = pathlib.Path(sys.argv[1]), sys.argv[2]
with zipfile.ZipFile(dst, "w", zipfile.ZIP_DEFLATED) as z:
    for f in sorted(src.rglob("*")):
        if f.is_file():
            info = zipfile.ZipInfo.from_file(f, f.relative_to(src.parent).as_posix())
            info.date_time = (2026, 1, 1, 0, 0, 0)   # same input, same file
            info.external_attr = (0o755 if f.suffix == ".sh" else 0o644) << 16
            z.writestr(info, f.read_bytes(), zipfile.ZIP_DEFLATED)
PY
echo "Built build/playit-integration.skill"
