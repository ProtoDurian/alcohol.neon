#!/usr/bin/env bash
set -euo pipefail

guard="$PWD/scripts/ci/expo-publish.sh"
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"
mkdir expo
export PACKAGE=cloud.durian.pichu.alcohol.neon.app TRACK=internal
jq -n --arg id "$PACKAGE" '{expo: {android: {package: $id}, ios: {bundleIdentifier: $id}}}' >pichu.json
cp pichu.json expo/app.json
"$guard" guard

reject() {
  if "$guard" guard; then
    echo "Guard accepted $1" >&2
    exit 1
  fi
}
PACKAGE=cloud.durian.raichu.alcohol.neon.app reject "another package"
TRACK=production reject "another track"
PACKAGE='' reject "a missing package"
TRACK='' reject "a missing track"
for field in android.package ios.bundleIdentifier; do
  jq --arg field "$field" 'setpath(["expo"] + ($field | split(".")); "wrong")' pichu.json >expo/app.json
  reject "a mismatched $field"
done
echo "Expo publish guard passed"
