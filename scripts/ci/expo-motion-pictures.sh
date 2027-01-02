#!/usr/bin/env bash
set -euo pipefail

shopt -s nullglob
screens=(build/motion/out/*.png)
if ((${#screens[@]} == 0)); then
  echo "No screenshots to print"
  exit 0
fi

# Use the same font on both runners, including macOS without fontconfig.
fonts=$(nix build --inputs-from . nixpkgs-2605#dejavu_fonts --no-link --print-out-paths)
font="$fonts/share/fonts/truetype/DejaVuSans.ttf"
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
tiles=()
for screen in "${screens[@]}"; do
  name=${screen##*/}
  tile="$scratch/${name%.png}.png"
  magick "$screen" -resize 270x600 -background white -gravity center -extent 270x600 \
    -gravity south -splice 0x26 -font "$font" -pointsize 16 -fill black -annotate +0+4 "${name%.png}" "$tile"
  tiles+=("$tile")
done

boards=()
for ((i = 0; i < ${#tiles[@]}; i += 12)); do
  board="$scratch/$(printf 'motion-%02d' "$((i / 12 + 1))")"
  magick montage -font "$font" "${tiles[@]:i:12}" -tile 4x3 -geometry +2+2 -background '#dddddd' "$board.png"
  boards+=("$board")
done

# Count the actual log text, including base64 expansion, delimiters and newlines.
for quality in 85 75 65 55 45 35 25 15 5; do
  : >"$scratch/log"
  for board in "${boards[@]}"; do
    magick "$board.png" -strip -quality "$quality" "$board.jpg"
    name=${board##*/}.jpg
    {
      printf '%s\n' "-----BEGIN $name-----"
      base64 <"$board.jpg" | tr -d '\r\n' | awk '{for (i=1; i<=length($0); i+=4000) print substr($0,i,4000)}'
      printf '%s\n' "-----END $name-----"
    } >>"$scratch/log"
  done
  if (($(wc -c <"$scratch/log") < 2500000)); then
    cat "$scratch/log"
    exit 0
  fi
done
echo "::error::Screenshot sheets exceed the log budget" >&2
exit 1
