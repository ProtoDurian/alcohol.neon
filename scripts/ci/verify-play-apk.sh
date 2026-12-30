#!/usr/bin/env bash
set -euo pipefail

# The Android release gate: tests what a Play install gets. Downloads the APK
# Play generated and signed for a release, and runs tools/linktest on a
# Firebase Test Lab phone with it: the app starts without crashing, every link
# host it claims verifies with Play's signing key, and a shared link on each
# host and path opens the app, not the browser. A direct or upload-key build
# can pass all three and still fail on a Play install (neon #193 shipped so).
#
# Usage: verify-play-apk.sh <package> <version-code>
#
# Env:
#   GOOGLE_PLAY_SERVICE_ACCOUNT_JSON   Play publishing service account
#   Google Cloud credentials for Test Lab (project durian-ci): in CI the
#   google-github-actions/auth step's (keyless); elsewhere set
#   GCP_TEST_LAB_SERVICE_ACCOUNT_JSON to a service account key.
#
# Needs: apkanalyzer and a JDK (nix develop), gcloud, gradle, python3.
# Evidence (screenshots, logcat) lands in build/play-gate/.

PACKAGE=$1
VERSION_CODE=$2
OUT=build/play-gate
PROJECT=durian-ci
rm -rf "$OUT" && mkdir -p "$OUT"

# Its own packages: a nix shell's PYTHONPATH would make pip skip them.
env -u PYTHONPATH python3 -m venv "$OUT/venv"
env -u PYTHONPATH "$OUT/venv/bin/pip" install -q --disable-pip-version-check google-auth requests
"$OUT/venv/bin/python" -I scripts/ci/play-apk.py "$PACKAGE" "$VERSION_CODE" "$OUT/play.apk"

apkanalyzer manifest print "$OUT/play.apk" >"$OUT/manifest.xml"
{
  read -r HOSTS
  read -r URLS
} < <(python3 -I scripts/ci/play_links.py "$OUT/manifest.xml")
echo "hosts: $HOSTS"
echo "urls:  $URLS"

echo "sdk.dir=$ANDROID_HOME" >tools/linktest/local.properties
gradle -q -p tools/linktest assembleDebug assembleDebugAndroidTest
APKS=tools/linktest/app/build/outputs/apk

if [ -n "${GCP_TEST_LAB_SERVICE_ACCOUNT_JSON:-}" ]; then
  KEY=$(mktemp)
  trap 'rm -f "$KEY"' EXIT
  printf '%s' "$GCP_TEST_LAB_SERVICE_ACCOUNT_JSON" >"$KEY"
  gcloud auth activate-service-account --key-file="$KEY" --quiet
fi
gcloud config set project "$PROJECT" --quiet

DIR="play-gate-$PACKAGE-$VERSION_CODE-$(date +%s)"
set +e
# ^|^ makes | the separator, as the lists hold spaces.
gcloud firebase test android run --type instrumentation \
  --app "$APKS/debug/app-debug.apk" --test "$APKS/androidTest/debug/app-debug-androidTest.apk" \
  --additional-apks "$OUT/play.apk" \
  --device model=MediumPhone.arm,version=35,locale=en,orientation=portrait \
  --environment-variables "^|^pkg=$PACKAGE|hosts=$HOSTS|urls=$URLS" \
  --directories-to-pull /sdcard/Download/linktest --timeout 8m \
  --results-dir "$DIR" --quiet 2>&1 | tee "$OUT/testlab.log"
RC=${PIPESTATUS[0]}
set -e

# Evidence from the run's bucket, pass or fail.
BUCKET=$(grep -o 'storage/browser/[^/]*' "$OUT/testlab.log" | head -1 | cut -d/ -f3)
if [ -n "$BUCKET" ]; then
  gcloud storage cp -r "gs://$BUCKET/$DIR/*/artifacts" "$OUT/" --quiet || true
  gcloud storage cp "gs://$BUCKET/$DIR/*/logcat" "$OUT/logcat" --quiet || true
  grep 'LinkTest' "$OUT/logcat" | grep -A3 -E 'get-app-links|Resumed' | tail -20 || true
fi
exit "$RC"
