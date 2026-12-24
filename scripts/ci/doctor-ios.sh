#!/usr/bin/env bash
set -euo pipefail

# Verifies the fetched provisioning profiles actually carry the App Group
# entitlement for every signing target of one landscape. Group⇄bundle-id
# association is invisible to the App Store Connect API, but Apple bakes the
# group into the profile — so decoding the profiles is the one deterministic,
# API-key-only way to check the portal is wired up.
#
# Fails with the exact fix when a target is missing its group: run
# `pls register` (an App Manager's one-time 2FA action per new target).
#
# macOS only (uses `security cms`); runs in CD right after fetch-signing-files.
#
# Usage: ./scripts/ci/doctor-ios.sh <landscape>

LANDSCAPE=${1:?usage: doctor-ios.sh <landscape>}
# Captured (not a process substitution) so a discovery failure aborts the doctor
# instead of being swallowed as an empty loop.
TARGETS=$(./scripts/ci/ios-signing-targets.sh "$LANDSCAPE")
# The App Group is `group.` + the app's bundle id — the first (shortest) target.
EXPECTED_GROUP="group.${TARGETS%%$'\n'*}"
# codemagic-cli-tools saves profiles to the Xcode 16 location
# (~/Library/Developer/Xcode/UserData) — keep the classic path too.
PROFILE_DIRS=(
  "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
  "$HOME/Library/MobileDevice/Provisioning Profiles"
)

# shellcheck source=scripts/ci/stamp-ios-lib.sh disable=SC1091
source "$(dirname "$0")/stamp-ios-lib.sh"
SIWA_FILE=$(landscape_entitlements_file "$(cd "$(dirname "$0")/../.." && pwd)" "$LANDSCAPE")

fail=0
tmp_plist=$(mktemp)
trap 'rm -f "$tmp_plist"' EXIT
while IFS= read -r target_id; do
  found=""
  for dir in "${PROFILE_DIRS[@]}"; do
    for profile in "$dir"/*.mobileprovision; do
      [ -e "$profile" ] || continue
      security cms -D -i "$profile" >"$tmp_plist" 2>/dev/null || continue
      # PlistBuddy, not plutil keypaths: the dotted entitlement key needs
      # plutil's `\.` escaping, which the CI runner's macOS doesn't support —
      # it silently extracted nothing and failed every release with a bogus
      # "profile lacks App Group". PlistBuddy paths are colon-separated, so
      # dotted key names need no escaping at all.
      app_id=$(/usr/libexec/PlistBuddy -c "Print :Entitlements:application-identifier" "$tmp_plist" 2>/dev/null) || continue
      # application-identifier is TEAMID.<bundle id>
      [ "${app_id#*.}" = "$target_id" ] || continue
      found=$profile
      groups=$(/usr/libexec/PlistBuddy -c "Print :Entitlements:com.apple.security.application-groups" "$tmp_plist" 2>/dev/null) || groups=""
      if printf '%s' "$groups" | grep -qF "$EXPECTED_GROUP"; then
        echo "doctor: OK    $target_id ← $EXPECTED_GROUP"
      else
        echo "doctor: FAIL  $target_id — profile lacks App Group $EXPECTED_GROUP" >&2
        echo "    application-groups in profile: ${groups:-<key absent>}" >&2
        echo "  → the group must be ticked on this App ID in the Apple Developer" >&2
        echo "    portal (Identifiers → App ID → App Groups → Configure) and the" >&2
        echo "    stale profile rotated ('pls register' rotates), then re-run." >&2
        echo "    See docs/developer/standard/bundle-id.md." >&2
        fail=1
      fi
      # The app target of a landscape with Sign in with Apple
      # (RunnerPichu.entitlements) needs it in its profile too.
      if [ "$target_id" = "${TARGETS%%$'\n'*}" ] && [ -n "$SIWA_FILE" ] &&
        grep -qF com.apple.developer.applesignin "$SIWA_FILE"; then
        if /usr/libexec/PlistBuddy -c "Print :Entitlements:com.apple.developer.applesignin" "$tmp_plist" >/dev/null 2>&1; then
          echo "doctor: OK    $target_id ← Sign in with Apple"
        else
          echo "doctor: FAIL  $target_id — profile lacks Sign in with Apple" >&2
          echo "  → tick Sign in with Apple on this App ID in the Apple Developer" >&2
          echo "    portal (Identifiers → App ID). That invalidates the old profile," >&2
          echo "    so the next run's fetch-signing-files --create makes a new one." >&2
          fail=1
        fi
      fi
      # And push notifications, when the landscape's file asks for them.
      if [ "$target_id" = "${TARGETS%%$'\n'*}" ] && [ -n "$SIWA_FILE" ] &&
        grep -qF aps-environment "$SIWA_FILE"; then
        if /usr/libexec/PlistBuddy -c "Print :Entitlements:aps-environment" "$tmp_plist" >/dev/null 2>&1; then
          echo "doctor: OK    $target_id ← Push Notifications"
        else
          echo "doctor: FAIL  $target_id — profile lacks Push Notifications" >&2
          echo "  → tick Push Notifications on this App ID in the Apple Developer" >&2
          echo "    portal (Identifiers → App ID). That invalidates the old profile," >&2
          echo "    so the next run's fetch-signing-files --create makes a new one." >&2
          fail=1
        fi
      fi
      break 2
    done
  done
  if [ -z "$found" ]; then
    echo "doctor: FAIL  $target_id — no provisioning profile fetched for it" >&2
    fail=1
  fi
done <<<"$TARGETS"

exit "$fail"
