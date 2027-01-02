#!/usr/bin/env bash
# "node" for Gradle, answered by Bun. Bun drops the first word after --eval CODE; give it a spare one.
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
  if [[ $spare == 0 && ($a == --eval || $a == -e) ]]; then spare=1; fi
done
exec -a node "$here/bun-real" "${out[@]}"
