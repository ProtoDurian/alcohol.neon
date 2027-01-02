#!/usr/bin/env bash
set -euo pipefail

# The habit and sport pictures as images, from Flutter's SVG files.
# 224 pixels: the largest place, 56 points, on a screen of 4 pixels a point.
#   nix shell nixpkgs#resvg nixpkgs#libwebp -c expo/scripts/art.sh
cd "$(dirname "$0")/../.."
png=$(mktemp --suffix .png)
trap 'rm -f "$png"' EXIT
for svg in assets/habit_art/*.svg assets/sport_art/*.svg; do
  name=${svg#assets/}
  name=${name#habit_art/}
  resvg -w 224 -h 224 "$svg" "$png"
  cwebp -quiet -lossless -z 9 "$png" -o "expo/assets/${name%.svg}.webp"
done
