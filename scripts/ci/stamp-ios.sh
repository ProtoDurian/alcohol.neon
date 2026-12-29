#!/usr/bin/env bash
set -euo pipefail

# Re-badges the single built iOS IPA (raichu donor) into one landscape's
# release artifact — the iOS half of the build-once/stamp-per-landscape CD
# model (Android: scripts/ci/stamp-android.sh). The compiled app is
# landscape-agnostic (bundle-id-as-marker); per-landscape content is packaging
# only: bundle ids (app + widget), display name, icon pointer (the donor's
# Assets.car carries every AppIcon-* set via
# ASSETCATALOG_COMPILER_INCLUDE_ALL_APPICON_ASSETS), App Group, provisioning
# profiles, and CFBundleVersion. Everything is patched with PlistBuddy and
# re-signed inner→outer with codesign.
#
# Usage:
#   stamp-ios.sh <in.ipa> <landscape> <build-number> <out.ipa> [version-name]
#
# Expects (prepared by cd-ios.sh):
#   - the landscape's App Store profiles fetched to the standard profile dirs
#     (app-store-connect fetch-signing-files) and doctor-ios.sh-verified;
#   - the Apple Distribution certificate in the keychain (keychain
#     add-certificates), matching those profiles.

# version-name (optional 5th arg): set when the donor was built before the
# release tag existed (CI-built donors carry pubspec's version); empty keeps
# the donor's CFBundleShortVersionString.
IN=$1 LANDSCAPE=$2 BUILD_NUMBER=$3 OUT=$4 VERSION_NAME=${5:-}

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
LPSM="$ROOT/lpsm.yaml"
P=$(yq '.platform' "$LPSM")
S=$(yq '.service' "$LPSM")
NEW_ID="cloud.durian.$LANDSCAPE.$P.$S.app"
WIDGET_ID="$NEW_ID.widget"
GROUP="group.$NEW_ID"

# Display name comes from the flavor's xcconfig — the file that defines it for
# real per-flavor builds — so the stamp can never drift from Xcode's output.
XCCONFIG="$ROOT/ios/Flutter/${LANDSCAPE}Release.xcconfig"
NEW_NAME=$(sed -n 's/^BUNDLE_DISPLAY_NAME=\(.*\)$/\1/p' "$XCCONFIG")
[ -n "$NEW_NAME" ] || {
  echo "stamp-ios: no BUNDLE_DISPLAY_NAME in ${LANDSCAPE}Release.xcconfig" >&2
  exit 1
}

PROFILE_DIRS=(
  "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
  "$HOME/Library/MobileDevice/Provisioning Profiles"
)

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

# The IPA tree and the signing scratch files live in separate dirs — the repack
# zips the IPA dir verbatim, so nothing extra can leak in and no exclusion
# pattern can eat a payload file (an -x '*.mobileprovision*' here once stripped
# the app's embedded.mobileprovision and App Store validation 409'd).
IPA_DIR="$WORK/ipa"
SCRATCH="$WORK/scratch"
mkdir -p "$IPA_DIR" "$SCRATCH"

unzip -qq "$IN" -d "$IPA_DIR"
APP="$IPA_DIR/Payload/Runner.app"
APPEX="$APP/PlugIns/NeonWidgetExtension.appex"
[ -d "$APP" ] && [ -d "$APPEX" ] || {
  echo "stamp-ios: unexpected IPA layout in $IN" >&2
  exit 1
}

# shellcheck source=scripts/ci/stamp-ios-lib.sh disable=SC1091
source "$ROOT/scripts/ci/stamp-ios-lib.sh"
# Google sign-in's iOS client, like the display name, from the xcconfig.
GOOGLE_CLIENT=$(xcconfig_value "$XCCONFIG" GOOGLE_IOS_CLIENT_ID)
GOOGLE_REVERSED=$(xcconfig_value "$XCCONFIG" GOOGLE_REVERSED_CLIENT_ID)

pb() { /usr/libexec/PlistBuddy -c "$1" "$2"; }
pbq() { /usr/libexec/PlistBuddy -c "$1" "$2" 2>/dev/null || true; }

# --- locate the landscape's profiles (by their baked application-identifier) --
find_profile() {
  local want=$1 dest=$2 plist appid profile
  plist=$(mktemp)
  for dir in "${PROFILE_DIRS[@]}"; do
    for profile in "$dir"/*.mobileprovision; do
      [ -e "$profile" ] || continue
      security cms -D -i "$profile" >"$plist" 2>/dev/null || continue
      appid=$(pbq "Print :Entitlements:application-identifier" "$plist")
      if [ "${appid#*.}" = "$want" ]; then
        cp "$profile" "$dest"
        rm -f "$plist"
        return 0
      fi
    done
  done
  rm -f "$plist"
  echo "stamp-ios: no provisioning profile for $want — did cd-ios.sh fetch-signing-files for $LANDSCAPE?" >&2
  return 1
}

# --- signing entitlements: derived from the donor's own signature -------------
# The donor was built from the real Xcode project, so its signed entitlements
# carry every app-authored value (NFC reader formats, associated domains,
# beta-reports-active, team id, …) exactly as a per-flavor build would. Only
# the identity bits change per landscape. Profile-verbatim entitlements would
# instead ship Apple's wildcards (associated-domains = *), which break
# Universal Links and App Store validation.
derive_entitlements() {
  local bundle=$1 out=$2 new_appid=$3 cur seed
  codesign -d --entitlements - --xml "$bundle" >"$out" 2>/dev/null
  plutil -lint "$out" >/dev/null || {
    echo "stamp-ios: could not extract entitlements from $bundle" >&2
    return 1
  }
  cur=$(pb "Print :application-identifier" "$out")
  seed=${cur%%.*}
  pb "Set :application-identifier $seed.$new_appid" "$out"
  pb "Set :com.apple.security.application-groups:0 $GROUP" "$out"
}

find_profile "$NEW_ID" "$SCRATCH/app.mobileprovision"
find_profile "$WIDGET_ID" "$SCRATCH/widget.mobileprovision"

# --- patch the app's Info.plist -----------------------------------------------
INFO="$APP/Info.plist"
OLD_ID=$(pb "Print :CFBundleIdentifier" "$INFO")
pb "Set :CFBundleIdentifier $NEW_ID" "$INFO"
# The app's own URL scheme (Strava/OAuth redirects) is its bundle id.
restamp_url_schemes "$INFO" "$OLD_ID" "$NEW_ID"
stamp_google_sign_in "$INFO" "$GOOGLE_CLIENT" "$GOOGLE_REVERSED"
pb "Set :CFBundleName $NEW_NAME" "$INFO"
pbq "Set :CFBundleDisplayName $NEW_NAME" "$INFO"
pb "Set :CFBundleVersion $BUILD_NUMBER" "$INFO"
if [ -n "$VERSION_NAME" ]; then pb "Set :CFBundleShortVersionString $VERSION_NAME" "$INFO"; fi
pb "Set :NeonAppGroup $GROUP" "$INFO"
# Re-point every icon reference from the donor's set to this landscape's
# (Assets.car carries all sets — see raichuRelease.xcconfig).
OLD_PREFIX=$(pbq "Print :CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconName" "$INFO" | sed 's/AppIcon-//')
for keypath in \
  ":CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconName" \
  ":CFBundleIcons~ipad:CFBundlePrimaryIcon:CFBundleIconName" \
  ":CFBundleIconName"; do
  cur=$(pbq "Print $keypath" "$INFO")
  if [ -n "$cur" ]; then pb "Set $keypath AppIcon-$LANDSCAPE" "$INFO"; fi
done
# CFBundleIconFiles entries keep the donor prefix (e.g. AppIcon-raichu60x60).
for icons in ":CFBundleIcons" ":CFBundleIcons~ipad"; do
  i=0
  while :; do
    cur=$(pbq "Print $icons:CFBundlePrimaryIcon:CFBundleIconFiles:$i" "$INFO")
    [ -n "$cur" ] || break
    pb "Set $icons:CFBundlePrimaryIcon:CFBundleIconFiles:$i ${cur/AppIcon-$OLD_PREFIX/AppIcon-$LANDSCAPE}" "$INFO"
    i=$((i + 1))
  done
done

# --- patch the widget's Info.plist ---------------------------------------------
WINFO="$APPEX/Info.plist"
pb "Set :CFBundleIdentifier $WIDGET_ID" "$WINFO"
pb "Set :CFBundleVersion $BUILD_NUMBER" "$WINFO"
# ASC requires the extension's short version to match the app's.
if [ -n "$VERSION_NAME" ]; then pb "Set :CFBundleShortVersionString $VERSION_NAME" "$WINFO"; fi
pb "Set :NeonAppGroup $GROUP" "$WINFO"

# --- embed profiles + re-sign inner→outer --------------------------------------
# Entitlements are derived from the donor's ORIGINAL signatures (before any
# re-sign below). Frameworks are untouched (their signatures stay valid);
# re-signing the outer bundles re-seals the resource envelope that covers them.
derive_entitlements "$APPEX" "$SCRATCH/widget.entitlements" "$WIDGET_ID"
derive_entitlements "$APP" "$SCRATCH/app.entitlements" "$NEW_ID"
LANDSCAPE_ENTS=$(landscape_entitlements_file "$ROOT" "$LANDSCAPE")
add_sign_in_with_apple "$SCRATCH/app.entitlements" "$LANDSCAPE_ENTS"
add_push_notifications "$SCRATCH/app.entitlements" "$LANDSCAPE_ENTS"
add_associated_domains "$SCRATCH/app.entitlements" "$LANDSCAPE_ENTS"

cp "$SCRATCH/app.mobileprovision" "$APP/embedded.mobileprovision"
cp "$SCRATCH/widget.mobileprovision" "$APPEX/embedded.mobileprovision"

IDENTITY=$(security find-identity -v -p codesigning | sed -n 's/.*\([0-9A-F]\{40\}\) "Apple Distribution.*/\1/p' | head -1)
[ -n "$IDENTITY" ] || {
  echo "stamp-ios: no Apple Distribution identity in the keychain" >&2
  exit 1
}

codesign --force --sign "$IDENTITY" \
  --entitlements "$SCRATCH/widget.entitlements" "$APPEX"
codesign --force --sign "$IDENTITY" \
  --entitlements "$SCRATCH/app.entitlements" "$APP"

# --- repack (keep Symbols/ SwiftSupport/ etc. from the donor export) ----------
rm -f "$OUT"
OUT_ABS=$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")
(cd "$IPA_DIR" && zip -qry "$OUT_ABS" .)

# --- doctor --------------------------------------------------------------------
# Assert every stamped field before this artifact goes anywhere near TestFlight.
codesign --verify --deep --strict "$APP"
checks=(
  "CFBundleIdentifier=$NEW_ID=$INFO"
  "CFBundleVersion=$BUILD_NUMBER=$INFO"
  "NeonAppGroup=$GROUP=$INFO"
  "CFBundleURLTypes:0:CFBundleURLName=$NEW_ID=$INFO"
  "CFBundleURLTypes:0:CFBundleURLSchemes:0=$NEW_ID=$INFO"
  "CFBundleIdentifier=$WIDGET_ID=$WINFO"
  "NeonAppGroup=$GROUP=$WINFO"
)
if [ -n "$VERSION_NAME" ]; then
  checks+=(
    "CFBundleShortVersionString=$VERSION_NAME=$INFO"
    "CFBundleShortVersionString=$VERSION_NAME=$WINFO"
  )
fi
for check in "${checks[@]}"; do
  key=${check%%=*}
  rest=${check#*=}
  want=${rest%%=*}
  plist=${rest#*=}
  got=$(pb "Print :$key" "$plist")
  [ "$got" = "$want" ] || {
    echo "stamp-ios doctor: $plist $key = '$got', want '$want'" >&2
    exit 1
  }
done
# Google: both keys or neither, and never an empty URL scheme (each crashed
# Continue with Google on iPhone in 1.58.0).
if [ -n "$GOOGLE_CLIENT" ] && [ -n "$GOOGLE_REVERSED" ]; then
  [ "$(pbq "Print :GIDClientID" "$INFO")" = "$GOOGLE_CLIENT" ] || {
    echo "stamp-ios doctor: GIDClientID is not $GOOGLE_CLIENT" >&2
    exit 1
  }
  plutil -extract CFBundleURLTypes xml1 -o - "$INFO" | grep -qF "<string>$GOOGLE_REVERSED</string>" || {
    echo "stamp-ios doctor: no Google URL scheme $GOOGLE_REVERSED" >&2
    exit 1
  }
elif pbq "Print :GIDClientID" "$INFO" | grep -q .; then
  echo "stamp-ios doctor: GIDClientID set without a Google client for $LANDSCAPE" >&2
  exit 1
fi
# The checks above already demand CFBundleURLTypes, so a read error is a failure.
url_types=$(plutil -extract CFBundleURLTypes xml1 -o - "$INFO") || {
  echo "stamp-ios doctor: could not read CFBundleURLTypes from $INFO" >&2
  exit 1
}
grep_rc=0
grep -qE '<string></string>|<string/>' <<<"$url_types" || grep_rc=$?
if [ "$grep_rc" -gt 1 ]; then
  echo "stamp-ios doctor: grep failed (exit $grep_rc) on the URL types of $INFO" >&2
  exit 1
fi
if [ "$grep_rc" -eq 0 ]; then
  echo "stamp-ios doctor: empty URL scheme in $INFO" >&2
  exit 1
fi
if [ "$OLD_ID" != "$NEW_ID" ]; then
  assert_no_donor_id "$INFO" "$OLD_ID"
  assert_no_donor_id "$WINFO" "$OLD_ID"
fi
codesign -d --entitlements :- "$APP" 2>/dev/null | grep -qF "$GROUP" || {
  echo "stamp-ios doctor: app signature lacks App Group $GROUP" >&2
  exit 1
}
codesign -d --entitlements :- "$APPEX" 2>/dev/null | grep -qF "$GROUP" || {
  echo "stamp-ios doctor: widget signature lacks App Group $GROUP" >&2
  exit 1
}
# App-authored entitlement values must survive the stamp — a profile-derived
# wildcard (e.g. associated-domains = *) in the app signature breaks Universal
# Links and App Store validation.
if [ -n "$LANDSCAPE_ENTS" ] && grep -qF com.apple.developer.applesignin "$LANDSCAPE_ENTS" &&
  ! codesign -d --entitlements :- "$APP" 2>/dev/null | grep -qF com.apple.developer.applesignin; then
  echo "stamp-ios doctor: app signature lacks Sign in with Apple" >&2
  exit 1
fi
app_ents=$(codesign -d --entitlements - --xml "$APP" 2>/dev/null) || {
  echo "stamp-ios doctor: could not read the app signature entitlements" >&2
  exit 1
}
grep_rc=0
grep -qF "<string>*</string>" <<<"$app_ents" || grep_rc=$?
if [ "$grep_rc" -gt 1 ]; then
  echo "stamp-ios doctor: grep failed (exit $grep_rc) on the app entitlements" >&2
  exit 1
fi
if [ "$grep_rc" -eq 0 ]; then
  echo "stamp-ios doctor: wildcard entitlement leaked into the app signature" >&2
  exit 1
fi
# Every Universal Link host the landscape's entitlements name must be signed
# in, or its links open the browser instead of the app.
if [ -n "$LANDSCAPE_ENTS" ]; then
  i=0
  while domain=$(/usr/libexec/PlistBuddy -c "Print :com.apple.developer.associated-domains:$i" "$LANDSCAPE_ENTS" 2>/dev/null); do
    grep -qF "<string>$domain</string>" <<<"$app_ents" || {
      echo "stamp-ios doctor: app signature lacks $domain" >&2
      exit 1
    }
    i=$((i + 1))
  done
fi
# The checks above ran against the extracted tree — also assert the packed IPA
# itself carries the pieces App Store validation demands.
PACKED=$(unzip -Z1 "$OUT")
for entry in \
  "Payload/Runner.app/embedded.mobileprovision" \
  "Payload/Runner.app/PlugIns/NeonWidgetExtension.appex/embedded.mobileprovision" \
  "Payload/Runner.app/Info.plist" \
  "Payload/Runner.app/Assets.car"; do
  grep -qxF "$entry" <<<"$PACKED" || {
    echo "stamp-ios doctor: packed IPA is missing $entry" >&2
    exit 1
  }
done

echo "stamp-ios: $LANDSCAPE ok — $NEW_ID build=$BUILD_NUMBER name='$NEW_NAME'"
