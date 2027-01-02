#!/usr/bin/env bash
# Bun drops the first argument after eval or print code. Keep Gradle and CocoaPods arguments intact.
set -euo pipefail
here=$(dirname "$(readlink -f "$0")")
out=()
spare=0
for a in "$@"; do
  out+=("$a")
  if [[ $spare == 1 ]]; then
    out+=(spare)
    spare=2
  fi
  if [[ $spare == 0 && ($a == --eval || $a == -e || $a == --print || $a == -p) ]]; then spare=1; fi
done
exec -a node "$here/bun-real" "${out[@]}"
