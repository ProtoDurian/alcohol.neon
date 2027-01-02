#!/usr/bin/env bash
set -euo pipefail

# Fail before querying a store, loading a key or building a release.
if [[ ${PACKAGE:-} != cloud.durian.pichu.alcohol.neon.app || ${TRACK:-} != internal ]]; then
  echo "Expo publishing requires Pichu and the internal track" >&2
  exit 1
fi
jq -e --arg id "$PACKAGE" '.expo.android.package == $id and .expo.ios.bundleIdentifier == $id' \
  expo/app.json >/dev/null || {
  echo "Both Expo app IDs must match Pichu" >&2
  exit 1
}

# Are the files as committed? What stamp itself writes does not count.
committed() {
  local unstamped='del(.expo.android.versionCode, .expo.ios.buildNumber, .expo.extra.build) |
    if .expo.extra == {} then del(.expo.extra) else . end'
  git diff --quiet HEAD -- . ':(exclude)expo/app.json' &&
    [[ -z $(git ls-files --others --exclude-standard -- expo) ]] &&
    cmp -s <(git show HEAD:expo/app.json | jq -S "$unstamped") <(jq -S "$unstamped" expo/app.json)
}
# The app shows the commit from this same file, so it cannot name another one.
same_commit() {
  local config built commit
  config=$(unzip -p "$1" "$2") || {
    echo "No Expo config in $1" >&2
    exit 1
  }
  built=$(jq -r '.extra.build.commit // ""' <<<"$config")
  commit=$(git rev-parse HEAD)
  if [[ ! $commit =~ ^[0-9a-f]{40}$ || $built != "$commit" ]]; then
    echo "$1 is built from '${built:-no known commit}', not from $commit" >&2
    exit 1
  fi
  echo "Built from $commit"
}

case "$1" in
guard)
  exit 0
  ;;
stamp)
  # Only the disposable runner's copy of the Expo config gets the store number
  # and the commit. expo-constants puts that config into both finished apps.
  commit=$(git rev-parse -q --verify HEAD || true)
  branch=$(git symbolic-ref -q --short HEAD || git describe --tags --exact-match 2>/dev/null || true)
  if [[ -n $commit ]] && ! committed; then
    echo "Local build: these files are not as in $commit" >&2
    git status --short >&2
    commit=''
  fi
  config=$(jq --arg n "$BUILD_NUMBER" --arg commit "$commit" --arg branch "$branch" \
    --arg time "$(date -u +%Y-%m-%dT%H:%M:%SZ)" '
    .expo.android.versionCode = ($n | tonumber) | .expo.ios.buildNumber = $n |
    .expo.extra.build = {commit: $commit, branch: $branch, time: $time}' expo/app.json)
  printf '%s\n' "$config" >expo/app.json
  ;;
number-android | number-ios)
  if [[ $1 == number-android ]]; then
    latest=$(google-play get-latest-build-number --package-name "$PACKAGE")
  else
    apple_id=$(yq -e '.landscapes[] | select(.name == "pichu") | .apple_id' lpsm.yaml)
    latest=$(app-store-connect get-latest-build-number "$apple_id")
  fi
  # A failed lookup must never turn into a release with a guessed number.
  [[ $latest =~ ^(0|[1-9][0-9]*)$ ]] || {
    echo "Invalid store build number" >&2
    exit 1
  }
  number=$((latest + 1))
  if ((GITHUB_RUN_NUMBER > number)); then
    number=$GITHUB_RUN_NUMBER
  fi
  echo "number=$number" >>"$GITHUB_OUTPUT"
  ;;
sign-android)
  bundle=expo/android/app/build/outputs/bundle/release/app-release.aab
  same_commit "$bundle" base/assets/app.config
  bundletool validate --bundle="$bundle"
  manifest=$(bundletool dump manifest --bundle="$bundle")
  grep -qF "package=\"$PACKAGE\"" <<<"$manifest"
  grep -qF "android:versionCode=\"$BUILD_NUMBER\"" <<<"$manifest"

  # Expo's template signs release builds with the debug key. Strip its signature
  # before applying the upload key, as in stamp-android.sh.
  zip -q -d "$bundle" 'META-INF/*.SF' 'META-INF/*.RSA' 'META-INF/MANIFEST.MF'
  umask 077
  keystore=$(mktemp)
  trap 'rm -f "$keystore"' EXIT
  printf '%s' "$ANDROID_KEYSTORE_BASE64" | base64 -d >"$keystore"
  jarsigner -keystore "$keystore" -storepass:env ANDROID_KEYSTORE_PASSWORD \
    -keypass:env ANDROID_KEY_PASSWORD -digestalg SHA-256 -sigalg SHA256withRSA \
    "$bundle" "$ANDROID_KEY_ALIAS" >/dev/null
  jarsigner -verify "$bundle" | grep -F 'jar verified' >/dev/null
  ;;
verify-android)
  google-play tracks get --package-name "$PACKAGE" --track "$TRACK" --json |
    jq -er --arg code "$BUILD_NUMBER" --arg track "$TRACK" '
      select(.track == $track) | .releases[] |
      select(.versionCodes | map(tostring) | index($code)) |
      [$track, $code, .status] | @tsv'
  ;;
profiles)
  keychain initialize
  app-store-connect fetch-signing-files "$PACKAGE" --type IOS_APP_STORE \
    --certificate-key @env:CERTIFICATE_PRIVATE_KEY --create
  keychain add-certificates
  # Restrict profile selection to the generated app, excluding Flutter and Pods.
  xcode-project use-profiles --project 'expo/ios/*.xcodeproj' \
    --export-options-plist "$HOME/export_options.plist" \
    --custom-export-options '{"testFlightInternalTestingOnly":true,"manageAppVersionAndBuildNumber":false}'
  ;;
upload-ios)
  shopt -s nullglob
  files=(expo/ios/build/ipa/*.ipa)
  [[ ${#files[@]} == 1 ]] || {
    echo "Expected one exported IPA" >&2
    exit 1
  }
  same_commit "${files[0]}" 'Payload/*.app/EXConstants.bundle/app.config'
  scratch=$(mktemp -d)
  trap 'rm -rf "$scratch"' EXIT
  unzip -q "${files[0]}" 'Payload/*.app/Info.plist' -d "$scratch"
  plists=("$scratch"/Payload/*.app/Info.plist)
  [[ ${#plists[@]} == 1 ]]
  PATH+=:/usr/libexec
  [[ $(PlistBuddy -c 'Print :CFBundleIdentifier' "${plists[0]}") == "$PACKAGE" ]]
  [[ $(PlistBuddy -c 'Print :CFBundleVersion' "${plists[0]}") == "$BUILD_NUMBER" ]]
  app-store-connect publish --path "${files[0]}"
  ;;
*)
  echo "Unknown Expo publishing step" >&2
  exit 1
  ;;
esac
