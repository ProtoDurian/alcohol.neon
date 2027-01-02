#!/usr/bin/env bash
# The sloth scenes of Flutter and Expo side by side, without a phone.
#   run.sh build                       the Expo app as it is now, for Chrome
#   run.sh expo    [scenes] [look]     its pictures, in $SLOTH/pairs/now
#   run.sh flutter [scenes] [looks]    Flutter's pictures, in $SLOTH/pairs/flutter
#   run.sh compare [scenes] [-v]       how far each sloth is from Flutter's
#   run.sh sheet   [scene-look,…|all]  one picture sheet a scene, in $SLOTH/pairs/sheets
# scenes: names of scenes.ts with commas, "load-*", or all. SLOTH is a scratch folder.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
cd "$root"
SLOTH=$(realpath -m "${SLOTH:-tools/sloth/out}")
cpus=${SLOTH_CPUS:-56-63}
mkdir -p "$SLOTH" tools/sloth/out
CHROME=${CHROME:-$(command -v google-chrome)}
# shellcheck disable=SC2016
find_sdk='d=$(readlink -f "$(command -v flutter)"); echo "${d%/bin/*}"'
flutter=$(nix develop .#test -c bash -c "$find_sdk" | tail -1)
export CHROME ROBOTO="$flutter/bin/cache/artifacts/material_fonts"
expo() { taskset -c "$cpus" nix develop .#expo -c "$@"; }
[ -d tools/sloth/node_modules ] || expo bash -c 'cd tools/sloth && bun install --frozen-lockfile'
do=$1
shift
case $do in
build) expo bash -c "cd tools/sloth && bun build.ts '$SLOTH/web-now'" ;;
expo) expo bun tools/sloth/shoot.ts "$SLOTH/web-now" "$SLOTH/pairs/now" "${1:-all}" ${2:+"$2"} ;;
compare) expo bun tools/sloth/compare.ts "$SLOTH/pairs/flutter" "$SLOTH/pairs/now" "$@" ;;
sheet) expo bun tools/sloth/sheet.ts "$SLOTH/pairs" "$@" ;;
flutter)
  # The phone's date is the scenes' date on this side too.
  [ -f "$SLOTH/clock.so" ] || nix shell nixpkgs#gcc -c gcc -shared -fPIC -O2 -o "$SLOTH/clock.so" tools/sloth/clock.c -ldl
  expo bun tools/sloth/scenes.ts
  export SLOTH_SCENES="$root/tools/sloth/out/scenes.json" SLOTH_OUT="$SLOTH/pairs/flutter" SLOTH_ONLY="${1:-all}" SLOTH_LOOKS="${2:-light,dark}"
  TZ=Asia/Singapore taskset -c "$cpus" nix develop .#test -c env LD_PRELOAD="$SLOTH/clock.so" SLOTH_ZERO=1797991200 \
    flutter test --no-pub --concurrency=1 tools/sloth/scenes_test.dart
  ;;
*) sed -n '2,8p' "$0" ;;
esac
