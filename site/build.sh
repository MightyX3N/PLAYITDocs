#!/usr/bin/env bash
# Gathers the repository's Markdown into build/pages and builds the website into build/site.
#   pip install mkdocs-material && ./site/build.sh
set -euo pipefail
cd "$(dirname "$0")/.."
rm -rf build && mkdir -p build/pages
./site/build-skill.sh
cp README.md build/pages/index.md
cp AI-GUIDE.md llms.txt build/pages/
cp -r docs examples build/pages/
cp build/playit-integration.skill build/pages/
mkdocs build --strict
echo "Built into build/site"
