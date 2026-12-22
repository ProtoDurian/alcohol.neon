#!/usr/bin/env bash
set -euo pipefail
# Rebuilds Wisp from the paintings: assets/puppets/* and the numbers the
# Flutter test checks against. Run from anywhere. See docs/wisp.md.
cd "$(dirname "$0")"
bun crawl/cut.ts
bun live/rig.ts
bun crawl/real.ts
bun crawl/rig.ts
bun crawl/hang.ts
bun check.ts
for pair in live:sitting crawl:crawling hang:hanging; do
  for ext in puppet.json webp; do
    cp "out/wisp-${pair%%:*}.$ext" "../../assets/puppets/wisp-${pair##*:}.$ext"
  done
done
bun fixture.ts
