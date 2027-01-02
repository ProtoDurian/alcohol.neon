#!/usr/bin/env bash
set -euo pipefail

run_xcode() {
  local mode=$1 log=$2 status=0
  shift 2
  xcodebuild "$@" >"$log" 2>&1 || status=$?
  if ((status != 0)); then
    if [[ $mode == signed ]]; then
      # Signing logs can contain settings and environment variables.
      grep -aE 'error:|The following build commands failed' "$log" >&2 || true
    else
      grep -aE -A 5 'error:|The following build commands failed' "$log" >&2 || true
      tail -n 60 "$log" >&2 || true
    fi
    return "$status"
  fi
}

case "$1" in
bundle | prepare-ios | archive)
  ./scripts/ci/expo-publish.sh guard
  [[ ${BUILD_NUMBER:-} =~ ^[1-9][0-9]*$ ]] || {
    echo "Missing release build number" >&2
    exit 1
  }
  ;;
esac

cd expo
export CI=1 EXPO_NO_TELEMETRY=1
# Nix inherits the runner's PATH. Keep only our shim and directories without Node.
shim=$(dirname "$(command -v node)")
if [[ ! -x "$shim/bun-real" || ! "$shim/bun-real" -ef "$(command -v bun)" ]]; then
  echo "❌ Expected the Bun shim first in PATH, found $shim/node" >&2
  exit 1
fi
IFS=: read -ra directories <<<"$PATH"
PATH=$shim
for directory in "${directories[@]}"; do
  if [[ -n $directory && ! -e "$directory/node" ]]; then
    PATH+=":$directory"
  elif [[ -n $directory && $directory != "$shim" ]]; then
    echo "📝 Removed $directory from PATH"
  fi
done
export PATH NODE_BINARY="$shim/node"
echo "📝 Node command: $NODE_BINARY"
node -e 'if (!process.versions.bun || process.versions.bun !== "1.4.5") process.exit(1); console.log("Bun", process.versions.bun, process.execPath)'

if [[ $1 != archive ]]; then
  bun install --frozen-lockfile
fi
if [[ $1 == bundle || $1 == prepare-ios ]]; then
  # Only the disposable runner's copy of the Expo config gets a store number.
  config=$(jq --arg n "$BUILD_NUMBER" '.expo.android.versionCode = ($n | tonumber) | .expo.ios.buildNumber = $n' app.json)
  printf '%s\n' "$config" >app.json
fi
case "$1" in
checks)
  bun run check
  bun run lint
  bun test
  bun run unused
  ;;
android | bundle)
  export NODE_ENV=production
  proof_dir=$(mktemp -d)
  kotlinc modules/measure/android/src/main/java/trial/measure/Frames.kt \
    modules/measure/test/Proof.kt -include-runtime -d "$proof_dir/proof.jar"
  java -jar "$proof_dir/proof.jar"
  bunx --bun expo prebuild --platform android --no-install
  cd android
  if [[ $1 == bundle ]]; then
    ./gradlew --no-daemon --max-workers=4 bundleRelease -PreactNativeArchitectures=arm64-v8a
    exit 0
  fi
  # Replace the template's shared debug key with a fresh key on each runner.
  if [[ ${GITHUB_ACTIONS:-} == true ]]; then
    key_dir=$(mktemp -d)
    keytool -genkeypair -keystore "$key_dir/debug.keystore" -alias androiddebugkey \
      -storepass android -keypass android -keyalg RSA -keysize 2048 -validity 365 \
      -dname 'CN=Android Debug,O=Android,C=US'
    mv "$key_dir/debug.keystore" app/debug.keystore
  fi
  ./gradlew --no-daemon --max-workers=4 assembleRelease -PreactNativeArchitectures=arm64-v8a
  "$ANDROID_HOME/build-tools/37.0.0/apksigner" verify app/build/outputs/apk/release/app-release.apk
  wc -c app/build/outputs/apk/release/app-release.apk
  ;;
ios | prepare-ios | archive)
  export NODE_ENV=production
  if [[ $1 != archive ]]; then
    bunx --bun expo prebuild --platform ios --no-install
    cd ios
    printf 'export NODE_BINARY="%s"\n' "$NODE_BINARY" >.xcode.env
    pod install
    # CocoaPods can generate a local override from process.argv[0].
    cp .xcode.env .xcode.env.local
  else
    cd ios
  fi
  shopt -s nullglob
  workspaces=(*.xcworkspace)
  schemes=(*.xcodeproj/xcshareddata/xcschemes/*.xcscheme)
  if [[ ${#workspaces[@]} != 1 || ${#schemes[@]} != 1 ]]; then
    echo "Expected exactly one Expo workspace and one shared app scheme" >&2
    exit 1
  fi
  scheme=$(basename "${schemes[0]}" .xcscheme)
  xcode_args=(-workspace "${workspaces[0]}" -scheme "$scheme" -configuration Release -destination 'generic/platform=iOS')
  if [[ $1 == prepare-ios ]]; then
    exit 0
  fi
  if [[ $1 == archive ]]; then
    run_xcode signed "$(mktemp)" "${xcode_args[@]}" -archivePath "$PWD/build/Pichu.xcarchive" archive
    run_xcode signed "$(mktemp)" -exportArchive -archivePath "$PWD/build/Pichu.xcarchive" \
      -exportPath "$PWD/build/ipa" -exportOptionsPlist "$HOME/export_options.plist"
    exit 0
  fi
  build_log=${EXPO_XCODE_LOG:-$(mktemp)}
  run_xcode unsigned "$build_log" "${xcode_args[@]}" CODE_SIGNING_ALLOWED=NO build
  for module in Measure Puppet; do
    echo "📝 Checking Swift compilation of ${module}Module.swift"
    grep -aEq "SwiftCompile .*${module}Module\.swift.*target .${module}." "$build_log" || {
      echo "Missing Swift compilation of ${module}Module.swift" >&2
      exit 1
    }
  done
  ;;
*)
  echo "❌ Expected checks, android, ios, bundle, prepare-ios or archive" >&2
  exit 1
  ;;
esac
