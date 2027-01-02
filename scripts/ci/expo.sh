#!/usr/bin/env bash
set -euo pipefail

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

bun install --frozen-lockfile
case "$1" in
checks)
  bun run check
  bun run lint
  bun test
  bun run unused
  ;;
android)
  export NODE_ENV=production
  proof_dir=$(mktemp -d)
  kotlinc modules/measure/android/src/main/java/trial/measure/Frames.kt \
    modules/measure/test/Proof.kt -include-runtime -d "$proof_dir/proof.jar"
  java -jar "$proof_dir/proof.jar"
  bunx --bun expo prebuild --platform android --no-install
  cd android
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
ios)
  export NODE_ENV=production
  bunx --bun expo prebuild --platform ios --no-install
  cd ios
  printf 'export NODE_BINARY="%s"\n' "$NODE_BINARY" >.xcode.env
  pod install
  # CocoaPods can generate a local override from process.argv[0].
  cp .xcode.env .xcode.env.local
  build_log=$(mktemp)
  xcodebuild -workspace NeonTrial.xcworkspace -scheme NeonTrial -configuration Release \
    -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build | tee "$build_log"
  echo "📝 Swift compilation of modules/measure/ios/MeasureModule.swift"
  grep -E 'SwiftCompile .*MeasureModule\.swift.*target .Measure.' "$build_log"
  ;;
*)
  echo "❌ Expected checks, android or ios" >&2
  exit 1
  ;;
esac
