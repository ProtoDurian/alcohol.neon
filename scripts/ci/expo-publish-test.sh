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

# Which commit a build says it is from.
export BUILD_NUMBER=204
git init -q -b feat/made-up
git config user.name Test
git config user.email test@example.com
git config commit.gpgsign false
cp pichu.json expo/app.json
echo one >expo/index.ts
printf '%s\n' /pichu.json /bin/ /called /expo/android/ /expo/ios/ >.gitignore
git add . && git commit -qm made-up
commit=$(git rev-parse HEAD)
stamp() {
  "$guard" stamp 2>/dev/null
  jq -e --arg commit "$1" '.expo.android.versionCode == 204 and .expo.ios.buildNumber == "204" and
    .expo.extra.build.commit == $commit and .expo.extra.build.branch == "feat/made-up" and
    (.expo.extra.build.time | fromdateiso8601) > 0' expo/app.json >/dev/null || {
    echo "$2: not stamped with '$1'" >&2
    exit 1
  }
}
stamp "$commit" "A clean checkout"
stamp "$commit" "The config that the script wrote itself"
echo two >expo/index.ts
stamp '' "A file changed by hand"
git checkout -q expo/index.ts
echo new >expo/new.ts
stamp '' "A new file"
rm expo/new.ts
jq '.expo.name = "Other"' expo/app.json >changed.json
mv changed.json expo/app.json
stamp '' "The config changed by hand"
git checkout -q expo/app.json
echo "Expo build stamp passed"

# The finished apps are read back. The stores' tools are stubs that note their call.
mkdir bin
aab=expo/android/app/build/outputs/bundle/release/app-release.aab
mkdir -p "$(dirname "$aab")" expo/ios/build/ipa
cat >bin/stub <<'STUB'
#!/usr/bin/env bash
echo "${0##*/} $*" >>called
case "$*" in
'dump manifest'*) echo "package=\"$PACKAGE\" android:versionCode=\"$BUILD_NUMBER\"" ;;
'-verify'*) echo 'jar verified' ;;
*CFBundleIdentifier*) echo "$PACKAGE" ;;
*CFBundleVersion*) echo "$BUILD_NUMBER" ;;
esac
STUB
chmod +x bin/stub
for tool in bundletool jarsigner app-store-connect PlistBuddy; do cp bin/stub "bin/$tool"; done
export PATH="$PWD/bin:$PATH" ANDROID_KEYSTORE_BASE64='' ANDROID_KEY_ALIAS=made-up
# Both apps, with the Expo config on stdin or without one.
finish() {
  local config app
  config=$(cat)
  rm -rf bin/app "$aab" expo/ios/build/ipa/app.ipa called
  app=bin/app/Payload/Pichu.app
  mkdir -p bin/app/base/assets bin/app/META-INF "$app/EXConstants.bundle"
  touch bin/app/base/manifest bin/app/META-INF/MANIFEST.MF "$app/Info.plist"
  if [[ -n $config ]]; then
    echo "$config" | tee bin/app/base/assets/app.config >"$app/EXConstants.bundle/app.config"
  fi
  (cd bin/app && zip -qr "$scratch/$aab" base META-INF && zip -qr "$scratch/expo/ios/build/ipa/app.ipa" Payload)
}
stops() {
  local step
  for step in sign-android upload-ios; do
    if "$guard" "$step" >/dev/null 2>&1 || [[ -e called ]]; then
      echo "$step went on with $1" >&2
      exit 1
    fi
  done
}
"$guard" stamp
jq -c .expo expo/app.json | finish
"$guard" sign-android
"$guard" upload-ios
grep -q '^jarsigner -keystore' called
grep -q '^app-store-connect publish' called
jq -c '.expo | .extra.build.commit = "27df809b221036a50603c5a19f9ea844f152cb96"' expo/app.json | finish
stops "another commit"
jq -c '.expo | .extra.build.commit = ""' expo/app.json | finish
stops "a local build"
jq -c '.expo | del(.extra)' expo/app.json | finish
stops "no commit"
finish </dev/null
stops "no config"
echo "Expo finished apps passed"
