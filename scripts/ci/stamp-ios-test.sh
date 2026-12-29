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

# Sign in with Apple: pichu's own entitlements add it; raichu's shared file doesn't.
ENTS="$WORK/app.entitlements"
cp "$ROOT/ios/Runner/Runner.entitlements" "$ENTS"
add_sign_in_with_apple "$ENTS" "$(landscape_entitlements_file "$ROOT" raichu)"
if /usr/libexec/PlistBuddy -c 'Print :com.apple.developer.applesignin' "$ENTS" >/dev/null 2>&1; then
  fail "raichu got Sign in with Apple"
fi
add_sign_in_with_apple "$ENTS" "$(landscape_entitlements_file "$ROOT" pichu)"
[ "$(/usr/libexec/PlistBuddy -c 'Print :com.apple.developer.applesignin:0' "$ENTS")" = Default ] ||
  fail "pichu lacks Sign in with Apple"

# Phone pushes: pichu's entitlements add production APNs; raichu's don't.
PENTS="$WORK/push.entitlements"
cp "$ROOT/ios/Runner/Runner.entitlements" "$PENTS"
add_push_notifications "$PENTS" "$(landscape_entitlements_file "$ROOT" raichu)"
if /usr/libexec/PlistBuddy -c 'Print :aps-environment' "$PENTS" >/dev/null 2>&1; then
  fail "raichu got push notifications"
fi
add_push_notifications "$PENTS" "$(landscape_entitlements_file "$ROOT" pichu)"
[ "$(/usr/libexec/PlistBuddy -c 'Print :aps-environment' "$PENTS")" = production ] ||
  fail "pichu lacks production push notifications"

# Universal Links: pichu's entitlements add its own argon host; raichu keeps
# the donor's shared hosts.
DENTS="$WORK/domains.entitlements"
cp "$ROOT/ios/Runner/Runner.entitlements" "$DENTS"
add_associated_domains "$DENTS" "$(landscape_entitlements_file "$ROOT" raichu)"
if /usr/libexec/PlistBuddy -c 'Print :com.apple.developer.associated-domains' "$DENTS" | grep -q workers.dev; then
  fail "raichu got pichu's link host"
fi
add_associated_domains "$DENTS" "$(landscape_entitlements_file "$ROOT" pichu)"
DOMAINS=$(/usr/libexec/PlistBuddy -c 'Print :com.apple.developer.associated-domains' "$DENTS")
grep -qF applinks:argon-alcohol-pichu.kirinnee.workers.dev <<<"$DOMAINS" || fail "pichu lacks its link host"
grep -qF applinks:t.lazytax.club <<<"$DOMAINS" || fail "pichu lost the shared link host"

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
