#!/usr/bin/env bash
set -euo pipefail

# Info.plist helpers for scripts/ci/stamp-ios.sh, kept separate so
# scripts/ci/stamp-ios-test.sh can exercise them without signing files.
# macOS only (PlistBuddy, plutil).

# Re-points the app's own URL scheme: Info.plist registers
# $(PRODUCT_BUNDLE_IDENTIFIER) as a CFBundleURLSchemes entry (the Strava/OAuth
# redirect target), which Xcode expanded to the donor's bundle id. Every
# CFBundleURLName or scheme equal to <old-id> becomes <new-id>.
restamp_url_schemes() {
  local plist=$1 old=$2 new=$3 i=0 j cur
  while [ -n "$(/usr/libexec/PlistBuddy -c "Print :CFBundleURLTypes:$i" "$plist" 2>/dev/null)" ]; do
    cur=$(/usr/libexec/PlistBuddy -c "Print :CFBundleURLTypes:$i:CFBundleURLName" "$plist" 2>/dev/null || true)
    if [ "$cur" = "$old" ]; then
      /usr/libexec/PlistBuddy -c "Set :CFBundleURLTypes:$i:CFBundleURLName $new" "$plist"
    fi
    j=0
    while :; do
      cur=$(/usr/libexec/PlistBuddy -c "Print :CFBundleURLTypes:$i:CFBundleURLSchemes:$j" "$plist" 2>/dev/null || true)
      [ -n "$cur" ] || break
      if [ "$cur" = "$old" ]; then
        /usr/libexec/PlistBuddy -c "Set :CFBundleURLTypes:$i:CFBundleURLSchemes:$j $new" "$plist"
      fi
      j=$((j + 1))
    done
    i=$((i + 1))
  done
}

# Fails when the donor's bundle id is still anywhere in a stamped plist, so a
# future build-time key that expands to it can't silently ship (it broke the
# Strava redirect on pichu and pikachu once).
assert_no_donor_id() {
  local plist=$1 old=$2 xml rc=0
  # Read the whole plist first: grep -q stops at its first match, and plutil still
  # writing then dies of the closed pipe, so under pipefail the donor id would go
  # unseen. The failure is explicit: errexit is off when a caller uses this
  # function inside if or ||.
  xml=$(plutil -convert xml1 -o - "$plist") || {
    echo "stamp-ios doctor: could not read $plist" >&2
    return 1
  }
  grep -qF "$old" <<<"$xml" || rc=$?
  if [ "$rc" -gt 1 ]; then
    echo "stamp-ios doctor: grep failed (exit $rc) reading $plist" >&2
    return 1
  fi
  if [ "$rc" -eq 0 ]; then
    echo "stamp-ios doctor: $plist still contains the donor id $old:" >&2
    grep -nF "$old" <<<"$xml" >&2
    return 1
  fi
}

# The landscape's own entitlements file, such as ios/Runner/RunnerPichu.entitlements
# for pichu; empty when the landscape uses the shared Runner.entitlements.
landscape_entitlements_file() {
  local root=$1 landscape=$2 file
  file="$root/ios/Runner/Runner$(printf '%s' "${landscape:0:1}" | tr '[:lower:]' '[:upper:]')${landscape:1}.entitlements"
  if [ -f "$file" ]; then echo "$file"; fi
}

# Sign in with Apple is per landscape (the Xcode project gives pichu
# RunnerPichu.entitlements), but every landscape is stamped from the raichu
# donor, whose signature lacks it. Copies the key from <landscape-file> into
# the <entitlements> the app is re-signed with; no-op when the file is empty
# or lacks the key.
add_sign_in_with_apple() {
  local ents=$1 landscape_file=$2 key=com.apple.developer.applesignin
  [ -n "$landscape_file" ] || return 0
  /usr/libexec/PlistBuddy -c "Print :$key" "$landscape_file" >/dev/null 2>&1 || return 0
  /usr/libexec/PlistBuddy -c "Delete :$key" "$ents" 2>/dev/null || true
  /usr/libexec/PlistBuddy -c "Add :$key array" -c "Add :$key:0 string Default" "$ents"
}

# Phone pushes are per landscape too (pichu's RunnerPichu.entitlements has
# aps-environment) and the raichu donor's signature lacks them. Adds
# aps-environment = production (TestFlight and the App Store use the
# production APNs) when <landscape-file> has the key; no-op otherwise.
add_push_notifications() {
  local ents=$1 landscape_file=$2 key=aps-environment
  [ -n "$landscape_file" ] || return 0
  /usr/libexec/PlistBuddy -c "Print :$key" "$landscape_file" >/dev/null 2>&1 || return 0
  /usr/libexec/PlistBuddy -c "Delete :$key" "$ents" 2>/dev/null || true
  /usr/libexec/PlistBuddy -c "Add :$key string production" "$ents"
}

# Universal Link hosts are per landscape too: pichu's RunnerPichu.entitlements
# adds its own argon host (quest /c/ and friend /f/ links), and the raichu
# donor's signature has only the shared hosts. Replaces the associated domains
# in <entitlements> with <landscape-file>'s list when it has one; no-op
# otherwise.
add_associated_domains() {
  local ents=$1 landscape_file=$2 key=com.apple.developer.associated-domains i=0 domain
  [ -n "$landscape_file" ] || return 0
  /usr/libexec/PlistBuddy -c "Print :$key" "$landscape_file" >/dev/null 2>&1 || return 0
  /usr/libexec/PlistBuddy -c "Delete :$key" "$ents" 2>/dev/null || true
  /usr/libexec/PlistBuddy -c "Add :$key array" "$ents"
  while domain=$(/usr/libexec/PlistBuddy -c "Print :$key:$i" "$landscape_file" 2>/dev/null); do
    /usr/libexec/PlistBuddy -c "Add :$key:$i string $domain" "$ents"
    i=$((i + 1))
  done
}

# A value from the landscape's xcconfig, such as BUNDLE_DISPLAY_NAME in
# ios/Flutter/pichuRelease.xcconfig; empty when the file lacks the key.
xcconfig_value() {
  local file=$1 key=$2
  sed -n "s/^$key=\(.*\)\$/\1/p" "$file" | tail -1
}

# Google sign-in on iPhone. Info.plist takes GIDClientID and the Google URL
# scheme from GOOGLE_IOS_CLIENT_ID and GOOGLE_REVERSED_CLIENT_ID, which only
# pichu*.xcconfig sets, so the raichu donor carries an empty GIDClientID and
# an empty scheme, and GoogleSignIn crashes the app when Google is tapped.
# Drops the empty scheme, then sets both from <client-id> and <reversed-id>;
# with either empty, Google stays out (no GIDClientID, so the app hides it).
stamp_google_sign_in() {
  local plist=$1 client=$2 reversed=$3 i=0 j cur
  while [ -n "$(/usr/libexec/PlistBuddy -c "Print :CFBundleURLTypes:$i" "$plist" 2>/dev/null)" ]; do
    # Count by Print succeeding: an empty scheme prints as nothing.
    j=0
    while /usr/libexec/PlistBuddy -c "Print :CFBundleURLTypes:$i:CFBundleURLSchemes:$j" "$plist" >/dev/null 2>&1; do
      j=$((j + 1))
    done
    j=$((j - 1))
    while [ "$j" -ge 0 ]; do
      cur=$(/usr/libexec/PlistBuddy -c "Print :CFBundleURLTypes:$i:CFBundleURLSchemes:$j" "$plist" 2>/dev/null || true)
      if [ -z "$cur" ] || [ "$cur" = "$reversed" ]; then
        /usr/libexec/PlistBuddy -c "Delete :CFBundleURLTypes:$i:CFBundleURLSchemes:$j" "$plist"
      fi
      j=$((j - 1))
    done
    i=$((i + 1))
  done
  /usr/libexec/PlistBuddy -c "Delete :GIDClientID" "$plist" 2>/dev/null || true
  if [ -n "$client" ] && [ -n "$reversed" ]; then
    /usr/libexec/PlistBuddy -c "Add :GIDClientID string $client" "$plist"
    /usr/libexec/PlistBuddy -c "Add :CFBundleURLTypes:0:CFBundleURLSchemes: string $reversed" "$plist"
  fi
}
