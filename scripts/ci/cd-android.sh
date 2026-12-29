#!/usr/bin/env bash
set -euo pipefail

# Builds the donor AAB — one raichu release build whose compiled payload is
# landscape-agnostic (bundle-id-as-marker); the per-landscape publish jobs
# re-badge it via scripts/ci/publish-android.sh. Debug-signed on purpose: this
# job holds no secrets, and stamping re-signs with the upload key. Runs inside
# `nix develop .#build-android`. See docs/github-actions-release.md.
#
# Env:
#   GITHUB_REF_TYPE / GITHUB_REF_NAME version name = tag (v1.2.3 -> 1.2.3) on a tag build
#
# Output: build/app/outputs/bundle/raichuRelease/*.aab (+ R8 mapping), and
# build/app/outputs/landscapes/<landscape>/{AndroidManifest.pb,resources.pb,res.crc}

# GRADLE_USER_HOME is the only properties scope that reaches the flutter_tools included
# build (its KGP 2.0.x has a daemon-startup race, KT-69929 — in-process avoids the daemon
# entirely), and it overrides the project's dev-sized -Xmx8G, which doesn't fit the 8 GB
# runner. Full story: docs/github-actions-release.md.
mkdir -p "$HOME/.gradle"
if ! grep -q "kotlin.compiler.execution.strategy" "$HOME/.gradle/gradle.properties" 2>/dev/null; then
  cat >>"$HOME/.gradle/gradle.properties" <<'EOF'
kotlin.compiler.execution.strategy=in-process
org.gradle.jvmargs=-Xmx4g -XX:MaxMetaspaceSize=1g -XX:ReservedCodeCacheSize=320m
EOF
fi
if ! grep -q "org.gradle.caching" "$HOME/.gradle/gradle.properties" 2>/dev/null; then
  echo "org.gradle.caching=true" >>"$HOME/.gradle/gradle.properties"
fi

flutter pub get

# The donor's version fields are placeholders that stamping replaces per
# landscape — build with constants so the manifest → resources → R8 task
# chain stays release-invariant and the Gradle build cache hits across
# releases (varying versionName re-keyed it all).
flutter build appbundle --release --flavor raichu --build-number=1 --build-name=1.0.0

# Each landscape's own compiled manifest and resource table, as aapt2 links
# them for a real build of that flavor (Gradle's bundle-resources task only:
# no Dart, no R8), staged with the donor. The stamp ships each landscape's own
# manifest, so flavor-only entries can't be lost; its doctor checks the donor's
# own landscape's staged manifest is byte-identical to the donor's.
LANDSCAPES=$(yq '.landscapes[].name' lpsm.yaml)
[ -n "$LANDSCAPES" ] || {
  echo "cd-android: no landscapes in lpsm.yaml" >&2
  exit 1
}
tasks=()
for l in $LANDSCAPES; do tasks+=(":app:bundle${l^}ReleaseResources"); done
(cd android && ./gradlew --project-cache-dir=../build/gradle-project-cache "${tasks[@]}")
for l in $LANDSCAPES; do
  ap=$(find "build/app/intermediates/linked_resources_for_bundle_proto_format/${l}Release" -name '*.ap_' | head -1)
  [ -n "$ap" ] || {
    echo "cd-android: no linked resources for $l" >&2
    exit 1
  }
  mkdir -p "build/app/outputs/landscapes/$l"
  unzip -p "$ap" AndroidManifest.xml >"build/app/outputs/landscapes/$l/AndroidManifest.pb"
  unzip -p "$ap" resources.pb >"build/app/outputs/landscapes/$l/resources.pb"
  unzip -v "$ap" | awk '$8 ~ /^res\// { print $7, $8 }' >"build/app/outputs/landscapes/$l/res.crc"
done
