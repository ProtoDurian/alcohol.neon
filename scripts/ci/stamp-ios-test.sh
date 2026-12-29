#!/usr/bin/env bash
set -euo pipefail

# Tests the stamp-ios.sh Info.plist helpers against the real ios/Runner/
# Info.plist, expanded the way Xcode expands it for the raichu donor.
# macOS only. Run with `pls test:ios-stamp`; cd-ios.sh runs it before the build.

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
# shellcheck source=scripts/ci/stamp-ios-lib.sh disable=SC1091
source "$ROOT/scripts/ci/stamp-ios-lib.sh"

OLD=cloud.durian.raichu.alcohol.neon.app
NEW=cloud.durian.pichu.alcohol.neon.app
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
PLIST="$WORK/Info.plist"
sed -e "s/\$(PRODUCT_BUNDLE_IDENTIFIER)/$OLD/g" -e "s/\$(NEON_APP_GROUP)/group.$OLD/g" \
  -e 's/[$](GOOGLE_[A-Z_]*)//g' \
  "$ROOT/ios/Runner/Info.plist" >"$PLIST"
pb() { /usr/libexec/PlistBuddy -c "$1" "$PLIST"; }
fail() {
  echo "stamp-ios-test: $1" >&2
  exit 1
}

# The guard catches a donor id left behind.
if assert_no_donor_id "$PLIST" "$OLD" 2>/dev/null; then
  fail "assert_no_donor_id passed on an unstamped plist"
fi

# An unreadable plist fails the guard; it must not count as "no donor id".
printf 'not a plist' >"$WORK/broken.plist"
if assert_no_donor_id "$WORK/broken.plist" "$OLD" 2>/dev/null; then
  fail "assert_no_donor_id passed on an unreadable plist"
fi

# The URL scheme follows the new bundle id.
restamp_url_schemes "$PLIST" "$OLD" "$NEW"
[ "$(pb 'Print :CFBundleURLTypes:0:CFBundleURLSchemes:0')" = "$NEW" ] || fail "URL scheme not restamped"
[ "$(pb 'Print :CFBundleURLTypes:0:CFBundleURLName')" = "$NEW" ] || fail "URL name not restamped"

# With the fields stamp-ios.sh already sets, nothing of the donor is left.
pb "Set :CFBundleIdentifier $NEW"
pb "Set :NeonAppGroup group.$NEW"
assert_no_donor_id "$PLIST" "$OLD" || fail "donor id still present after stamping"

# Entitlements: build_entitlements reproduces what Xcode signed into the CD
# raichu donor (fixtures/raichu-*.signed.plist, from v1.80.1's ipa-raichu), and
# pichu's come from RunnerPichu.entitlements alone.
F="$ROOT/scripts/ci/fixtures"
T=65MNKVTTH4
build_entitlements "$ROOT/ios/Runner/Runner.entitlements" "$WORK/raichu-app" "$OLD" "$T" "group.$OLD"
build_entitlements "$ROOT/ios/NeonWidgetExtension.entitlements" "$WORK/raichu-widget" "$OLD.widget" "$T" "group.$OLD"
entitlements_match "$F/raichu-app.signed.plist" "$WORK/raichu-app" || fail "raichu app entitlements aren't Xcode's"
entitlements_match "$F/raichu-widget.signed.plist" "$WORK/raichu-widget" || fail "raichu widget entitlements aren't Xcode's"
PICHU_ENTS=$(landscape_entitlements_file "$ROOT" pichu)
[ -n "$PICHU_ENTS" ] && [ -z "$(landscape_entitlements_file "$ROOT" raichu)" ] ||
  fail "pichu should have its own entitlements file and raichu the shared one"
build_entitlements "$PICHU_ENTS" "$WORK/pichu-app" "$NEW" "$T" "group.$NEW"
ep() { /usr/libexec/PlistBuddy -c "Print :$1" "$WORK/pichu-app"; }
[ "$(ep aps-environment)" = production ] || fail "pichu's APNs should be production"
[ "$(ep com.apple.developer.applesignin:0)" = Default ] || fail "pichu lacks Sign in with Apple"
[ "$(ep com.apple.developer.associated-domains:1)" = applinks:argon-alcohol-pichu.kirinnee.workers.dev ] ||
  fail "pichu lacks its link host"
[ "$(ep com.apple.security.application-groups:0)" = "group.$NEW" ] || fail "pichu's App Group"
[ "$(ep application-identifier)" = "$T.$NEW" ] || fail "pichu's application-identifier"
if entitlements_match "$WORK/pichu-app" "$WORK/raichu-app" >/dev/null; then
  fail "entitlements_match passed different entitlements"
fi
# A build setting the stamp can't resolve fails instead of being signed literally.
cp "$ROOT/ios/Runner/Runner.entitlements" "$WORK/unresolved.entitlements"
# shellcheck disable=SC2016
/usr/libexec/PlistBuddy -c 'Add :keychain-access-groups array' \
  -c 'Add :keychain-access-groups:0 string $(AppIdentifierPrefix)x' "$WORK/unresolved.entitlements"
if build_entitlements "$WORK/unresolved.entitlements" "$WORK/unresolved" "$OLD" "$T" "group.$OLD" 2>/dev/null; then
  fail "build_entitlements signed an unresolved build setting"
fi

# Google: the donor's empty GIDClientID and empty scheme (they crashed
# Continue with Google in 1.58.0) give way to pichu's xcconfig values.
[ "$(pb 'Print :GIDClientID')" = "" ] || fail "donor plist should have an empty GIDClientID"
XC="$ROOT/ios/Flutter/pichuRelease.xcconfig"
CLIENT=$(xcconfig_value "$XC" GOOGLE_IOS_CLIENT_ID)
REVERSED=$(xcconfig_value "$XC" GOOGLE_REVERSED_CLIENT_ID)
[ -n "$CLIENT" ] && [ -n "$REVERSED" ] || fail "pichuRelease.xcconfig lacks the Google client"
[ "$REVERSED" = "$(printf '%s' "$CLIENT" | awk -F. '{for(i=NF;i>0;i--) printf "%s%s",$i,(i>1?".":"")}')" ] ||
  fail "GOOGLE_REVERSED_CLIENT_ID is not GOOGLE_IOS_CLIENT_ID reversed"
GPLIST="$WORK/google.plist"
cp "$PLIST" "$GPLIST"
stamp_google_sign_in "$GPLIST" "$CLIENT" "$REVERSED"
stamp_google_sign_in "$GPLIST" "$CLIENT" "$REVERSED" # twice: still one scheme
gp() { /usr/libexec/PlistBuddy -c "$1" "$GPLIST"; }
[ "$(gp 'Print :GIDClientID')" = "$CLIENT" ] || fail "GIDClientID not stamped"
[ "$(gp 'Print :CFBundleURLTypes:0:CFBundleURLSchemes:0')" = "$NEW" ] || fail "app scheme moved"
[ "$(gp 'Print :CFBundleURLTypes:0:CFBundleURLSchemes:1')" = "$REVERSED" ] || fail "Google scheme not stamped"
if gp 'Print :CFBundleURLTypes:0:CFBundleURLSchemes:2' >/dev/null 2>&1; then fail "extra URL scheme"; fi

# Raichu (no Google client): no GIDClientID and no empty scheme.
cp "$PLIST" "$GPLIST"
stamp_google_sign_in "$GPLIST" \
  "$(xcconfig_value "$ROOT/ios/Flutter/raichuRelease.xcconfig" GOOGLE_IOS_CLIENT_ID)" \
  "$(xcconfig_value "$ROOT/ios/Flutter/raichuRelease.xcconfig" GOOGLE_REVERSED_CLIENT_ID)"
if gp 'Print :GIDClientID' >/dev/null 2>&1; then fail "raichu got a GIDClientID"; fi
[ "$(gp 'Print :CFBundleURLTypes:0:CFBundleURLSchemes:0')" = "$NEW" ] || fail "raichu lost its app scheme"
if gp 'Print :CFBundleURLTypes:0:CFBundleURLSchemes:1' >/dev/null 2>&1; then fail "raichu kept an empty scheme"; fi

echo "stamp-ios-test: ok"
