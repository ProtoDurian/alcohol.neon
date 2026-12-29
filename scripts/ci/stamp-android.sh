#!/usr/bin/env bash
set -euo pipefail

# Re-badges the single built AAB into one landscape's release artifact — the
# Android half of the build-once/stamp-per-landscape CD model. The Dart binary
# is landscape-agnostic by design (bundle-id-as-marker, docs/developer/standard/
# bundle-id.md), so the only per-landscape content is packaging: the manifest,
# the resource table's package name and launcher-icon art. The manifest is the
# landscape's own, as aapt2 compiled it for a real build of that flavor (the
# donor job stages one per landscape), so every flavor-only entry (ids, label,
# link hosts, enabled widgets, …) ships as that build would; only the version
# fields change.
#
# Usage:
#   stamp-android.sh <in.aab> <landscape> <version-code> <out.aab>
#
# Env:
#   STAGED_DIR                 the donor job's per-landscape aapt2 output:
#                              <landscape>/AndroidManifest.pb, resources.pb and res.crc
#                              ("<crc32> <path>" per res/ file)
#   ANDROID_KEYSTORE_PATH      upload keystore (.jks) — re-sign after patching
#   ANDROID_KEYSTORE_PASSWORD / ANDROID_KEY_ALIAS / ANDROID_KEY_PASSWORD
#
# Needs: protoc + bundletool + jarsigner (nix cd-android and publish-android shells), yq,
# python3 (scripts/ci/aab_res.py; the runner's, like zip).
#
# Invariants this relies on (verified 2026-07-07, see docs/github-actions-release.md):
#   - resource namespace is constant across flavors, so resources.pb only carries
#     the applicationId in its top-level package_name field;
#   - per-flavor res dirs differ ONLY in launcher PNG bytes (same names/paths);
#   - release PNG crunching is disabled (isCrunchPngs=false), so repo PNG bytes
#     land verbatim in the AAB and can be swapped 1:1;
#   - the protoc text-format round-trip must never edit inside the source_pool
#     `data:` blob (length-prefixed string pool — any width change corrupts it).

# version-name (optional 5th arg): set when the donor was built before the
# release tag existed (CI-built donors carry pubspec's version); empty keeps
# the donor's versionName.
IN=$1 LANDSCAPE=$2 VERSION_CODE=$3 OUT=$4 VERSION_NAME=${5:-}

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PROTO_DIR="$ROOT/scripts/ci/proto"
LPSM="$ROOT/lpsm.yaml"
GRADLE="$ROOT/android/app/build.gradle.kts"

P=$(yq '.platform' "$LPSM")
S=$(yq '.service' "$LPSM")
NEW_ID="cloud.durian.$LANDSCAPE.$P.$S.app"

# Display name comes from the gradle flavor block — the file that defines it —
# so the stamp can never drift from what a real per-flavor build would produce.
NEW_LABEL=$(awk -v l="$LANDSCAPE" '
  $0 ~ "create\\(\"" l "\"\\)" { in_flavor = 1 }
  in_flavor && /manifestPlaceholders\["appName"\]/ {
    sub(/.*= *"/, ""); sub(/".*/, ""); print; exit
  }' "$GRADLE")
[ -n "$NEW_LABEL" ] || {
  echo "stamp-android: no appName for flavor '$LANDSCAPE' in $GRADLE" >&2
  exit 1
}

STAGED="${STAGED_DIR:-}/$LANDSCAPE"
[ -f "$STAGED/AndroidManifest.pb" ] && [ -f "$STAGED/resources.pb" ] && [ -f "$STAGED/res.crc" ] || {
  echo "stamp-android: STAGED_DIR must hold $LANDSCAPE/AndroidManifest.pb, resources.pb and res.crc" >&2
  exit 1
}

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
cp "$IN" "$OUT"
OUT_ABS=$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")

decode() { protoc --proto_path="$PROTO_DIR" --decode="$1" "$PROTO_DIR/Resources.proto"; }
encode() { protoc --proto_path="$PROTO_DIR" --encode="$1" "$PROTO_DIR/Resources.proto"; }

# --- manifest ---------------------------------------------------------------
unzip -qq "$OUT" base/manifest/AndroidManifest.xml -d "$WORK"
decode aapt.pb.XmlNode <"$WORK/base/manifest/AndroidManifest.xml" >"$WORK/manifest.txt"

OLD_ID=$(awk '/name: "package"/ { grab = 1 } grab && /value: "/ {
  sub(/.*value: "/, ""); sub(/".*/, ""); print; exit }' "$WORK/manifest.txt")
[ -n "$OLD_ID" ] || {
  echo "stamp-android: failed to read the donor's package from its manifest" >&2
  exit 1
}

# The staging must be what a build produces: the donor's own landscape's
# staged manifest is byte-identical to the donor's, and every landscape's
# staged resource table holds the same resources at the same ids as the
# donor's, so the swapped-in manifest's resource ids mean the same here.
DONOR_LANDSCAPE=$(cut -d. -f3 <<<"$OLD_ID")
cmp -s "$WORK/base/manifest/AndroidManifest.xml" "${STAGED_DIR}/$DONOR_LANDSCAPE/AndroidManifest.pb" || {
  echo "stamp-android: the staged $DONOR_LANDSCAPE manifest isn't the donor's — stale or mismatched staging" >&2
  exit 1
}
res_table() { decode aapt.pb.ResourceTable <"$1" >"$2.txt" && python3 -I "$ROOT/scripts/ci/aab_res.py" table "$2.txt" >"$2"; }
unzip -qq "$IN" base/resources.pb -d "$WORK/donor"
res_table "$WORK/donor/base/resources.pb" "$WORK/donor.table"
res_table "$STAGED/resources.pb" "$WORK/landscape.table"
[ -s "$WORK/donor.table" ] || {
  echo "stamp-android: read no resources from the donor's table" >&2
  exit 1
}
diff -u "$WORK/donor.table" "$WORK/landscape.table" >&2 || {
  echo "stamp-android: $LANDSCAPE's resources differ from the donor's (- donor, + $LANDSCAPE)" >&2
  exit 1
}
# The donor's resource values (strings, colors, ...) ship to every landscape, so
# they must be every landscape's: its staged (unshrunk) table equals the donor
# landscape's apart from the package name.
values() { decode aapt.pb.ResourceTable <"$1" | grep -v '^  package_name: '; }
diff <(values "$STAGED_DIR/$DONOR_LANDSCAPE/resources.pb") <(values "$STAGED/resources.pb") >/dev/null || {
  echo "stamp-android: $LANDSCAPE's resource values differ from $DONOR_LANDSCAPE's" >&2
  exit 1
}

# This landscape's own compiled manifest replaces the donor's. Only the version
# fields change: versionCode (its attribute carries the value twice: the raw
# string and the compiled int) and — when given — versionName (plain string
# attribute, no compiled twin).
set_version() { # <vc> <vn> < manifest.txt > manifest.txt
  awk -v vc="$1" -v vn="$2" '
    /name: "versionCode"/ { in_vc = 1 }
    in_vc && /value: "/            { sub(/value: "[^"]*"/, "value: \"" vc "\"") }
    in_vc && /int_decimal_value: / { sub(/int_decimal_value: [0-9]*/, "int_decimal_value: " vc); in_vc = 0 }
    /name: "versionName"/ { in_vn = 1 }
    in_vn && /value: "/ {
      if (vn != "") sub(/value: "[^"]*"/, "value: \"" vn "\"")
      in_vn = 0
    }
    { print }'
}
decode aapt.pb.XmlNode <"$STAGED/AndroidManifest.pb" >"$WORK/landscape.txt"
set_version "$VERSION_CODE" "$VERSION_NAME" <"$WORK/landscape.txt" >"$WORK/manifest.new.txt"

encode aapt.pb.XmlNode <"$WORK/manifest.new.txt" >"$WORK/base/manifest/AndroidManifest.xml"
(cd "$WORK" && zip -qq "$OUT_ABS" base/manifest/AndroidManifest.xml)

# --- resource table ----------------------------------------------------------
# ONLY the top-level package_name field may change. Everything else in the
# table is either landscape-independent or inert source-path diagnostics whose
# string pool must not be touched (see invariants above).
unzip -qq "$OUT" base/resources.pb -d "$WORK"
decode aapt.pb.ResourceTable <"$WORK/base/resources.pb" >"$WORK/restable.txt"
sed -e "s|^\( *package_name: \)\"$OLD_ID\"|\1\"$NEW_ID\"|" \
  "$WORK/restable.txt" >"$WORK/restable.new.txt"
encode aapt.pb.ResourceTable <"$WORK/restable.new.txt" >"$WORK/base/resources.pb"
(cd "$WORK" && zip -qq "$OUT_ABS" base/resources.pb)

# --- launcher icons ----------------------------------------------------------
# Swap PNG bytes at their existing AAB paths (aapt2 appends -v4 to density
# qualifiers). XML/values resources are identical across flavors and stay put.
ENTRIES=$(unzip -Z1 "$OUT")
find "$ROOT/android/app/src/$LANDSCAPE/res" -name '*.png' | while IFS= read -r png; do
  qualifier=$(basename "$(dirname "$png")")
  name=$(basename "$png")
  entry=""
  for cand in "base/res/$qualifier-v4/$name" "base/res/$qualifier/$name"; do
    if grep -qxF "$cand" <<<"$ENTRIES"; then entry=$cand && break; fi
  done
  [ -n "$entry" ] || {
    echo "stamp-android: no AAB entry for $qualifier/$name" >&2
    exit 1
  }
  mkdir -p "$WORK/$(dirname "$entry")"
  cp "$png" "$WORK/$entry"
  (cd "$WORK" && zip -qq "$OUT_ABS" "$entry")
done

# --- re-sign -----------------------------------------------------------------
zip -qq -d "$OUT" "META-INF/*" >/dev/null 2>&1 || true
jarsigner -keystore "$ANDROID_KEYSTORE_PATH" \
  -storepass:env ANDROID_KEYSTORE_PASSWORD -keypass:env ANDROID_KEY_PASSWORD \
  -digestalg SHA-256 -sigalg SHA256withRSA \
  "$OUT" "$ANDROID_KEY_ALIAS" >/dev/null

# --- doctor ------------------------------------------------------------------
# Assert every stamped field before this artifact goes anywhere near Play.
bundletool validate --bundle="$OUT" >/dev/null
DUMP=$(bundletool dump manifest --bundle="$OUT")
wants=(
  "package=\"$NEW_ID\""
  "android:versionCode=\"$VERSION_CODE\""
  "android:label=\"$NEW_LABEL\""
  "android:scheme=\"$NEW_ID\""
)
if [ -n "$VERSION_NAME" ]; then wants+=("android:versionName=\"$VERSION_NAME\""); fi
for want in "${wants[@]}"; do
  grep -qF "$want" <<<"$DUMP" || {
    echo "stamp-android doctor: missing $want" >&2
    exit 1
  }
done
# The app's own-scheme redirects must open the right activity with this
# landscape's scheme: zinc's Strava OAuth return (…://strava) in MainActivity,
# Logto's sign-in return (…://callback) in flutter_web_auth_2's CallbackActivity.
redirect() {
  bundletool dump manifest --bundle="$OUT" \
    --xpath "/manifest/application/activity[intent-filter/data/@android:host='$1']/@android:name"
  bundletool dump manifest --bundle="$OUT" \
    --xpath "/manifest/application/activity/intent-filter[data/@android:host='$1']/data/@android:scheme"
}
for want in "strava cloud.atomi.alcohol_neon.MainActivity" \
  "callback com.linusu.flutter_web_auth_2.CallbackActivity"; do
  host=${want%% *} activity=${want#* }
  got=$(redirect "$host" | tr '\n' ' ')
  [ "$got" = "$activity $NEW_ID " ] || {
    echo "stamp-android doctor: ://$host should open $activity with scheme $NEW_ID, got: $got" >&2
    exit 1
  }
done
# The stamped manifest is the landscape's own apart from its version fields,
# and every app resource it points at survived the donor's resource shrinking.
unzip -qq -o "$OUT" base/manifest/AndroidManifest.xml -d "$WORK/out"
decode aapt.pb.XmlNode <"$WORK/out/base/manifest/AndroidManifest.xml" >"$WORK/out.txt"
diff <(set_version 0 0 <"$WORK/landscape.txt") <(set_version 0 0 <"$WORK/out.txt") >&2 || {
  echo "stamp-android doctor: the stamped manifest isn't $LANDSCAPE's own" >&2
  exit 1
}
python3 -I "$ROOT/scripts/ci/aab_res.py" refs "$WORK/out.txt" >"$WORK/refs"
[ -s "$WORK/refs" ] || {
  echo "stamp-android doctor: read no resource refs from the stamped manifest" >&2
  exit 1
}
python3 -I "$ROOT/scripts/ci/aab_res.py" valued "$WORK/donor.table.txt" >"$WORK/valued"
missing=$(comm -13 "$WORK/valued" "$WORK/refs")
[ -z "$missing" ] || {
  echo "stamp-android doctor: the manifest points at resources the AAB has no value for: $missing" >&2
  exit 1
}
# Every resource file in the stamped AAB (layouts, drawables, the swapped
# icons, ...) is byte-for-byte the landscape's own build's (CRC per path).
unzip -v "$OUT" | awk '$8 ~ /^base\/res\// { sub(/^base\//, "", $8); print $7, $8 }' | LC_ALL=C sort -k2 >"$WORK/out.crc"
[ -s "$WORK/out.crc" ] || {
  echo "stamp-android doctor: read no resource files from the stamped AAB" >&2
  exit 1
}
wrong=$(LC_ALL=C join -1 2 -2 2 -a1 -e none -o 0,1.1,2.1 "$WORK/out.crc" <(LC_ALL=C sort -k2 "$STAGED/res.crc") | awk '$2 != $3 { print $1 }')
[ -z "$wrong" ] || {
  echo "stamp-android doctor: these resource files aren't $LANDSCAPE's own: $wrong" >&2
  exit 1
}
if [ "$OLD_ID" != "$NEW_ID" ] && grep -qF "$OLD_ID" <<<"$DUMP"; then
  echo "stamp-android doctor: donor id $OLD_ID still present" >&2
  exit 1
fi
jarsigner -verify "$OUT" | grep -q "jar verified" ||
  {
    echo "stamp-android doctor: signature verification failed" >&2
    exit 1
  }

echo "stamp-android: $LANDSCAPE ok — $NEW_ID versionCode=$VERSION_CODE label='$NEW_LABEL'"
