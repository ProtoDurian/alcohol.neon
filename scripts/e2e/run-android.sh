#!/usr/bin/env bash
set -euo pipefail

# Runs an integration test on GitHub's Android emulator from an orb or a
# laptop: triggers .github/workflows/android-e2e.yaml, waits for it, and
# downloads its screenshots, recording and logs. See docs/android-e2e.md.
#
# Usage: scripts/e2e/run-android.sh [test file] [--account qa1|qa2|qa3|none]
#          [--peer none|qa1|qa2|qa3] [--ref branch] [--out dir]
# Defaults: integration_test/smoke_test.dart, qa1, no peer, the current
# branch (it must be pushed), out = build/e2e-runs/<run id>.

repo=ProtoDurian/alcohol.neon
test=integration_test/smoke_test.dart
account=qa1
peer=none
ref=$(git rev-parse --abbrev-ref HEAD)
out=''
while [ $# -gt 0 ]; do
  case "$1" in
  --account) account=$2 && shift 2 ;;
  --peer) peer=$2 && shift 2 ;;
  --ref) ref=$2 && shift 2 ;;
  --out) out=$2 && shift 2 ;;
  -*) sed -n '6,12p' "$0" && exit 2 ;;
  *) test=$1 && shift ;;
  esac
done

if [ "$(git ls-remote origin "refs/heads/$ref" | cut -f1)" != "$(git rev-parse HEAD)" ] && [ "$ref" = "$(git rev-parse --abbrev-ref HEAD)" ]; then
  echo "warning: origin/$ref differs from your HEAD; the runner tests what is pushed." >&2
fi

started=$(date -u +%Y-%m-%dT%H:%M:%SZ)
gh workflow run android-e2e.yaml -R "$repo" --ref "$ref" \
  -f test="$test" -f account="$account" -f peer_account="$peer"

# gh workflow run doesn't print the run ID; find the run it just started.
run=''
for _ in $(seq 30); do
  run=$(gh run list -R "$repo" --workflow android-e2e.yaml --branch "$ref" \
    --event workflow_dispatch -L 5 --json databaseId,createdAt \
    --jq "[.[] | select(.createdAt >= \"$started\")] | last | .databaseId // empty")
  [ -n "$run" ] && break
  sleep 2
done
[ -n "$run" ] || { echo "Could not find the run; see https://github.com/$repo/actions" >&2 && exit 1; }
echo "Run: https://github.com/$repo/actions/runs/$run"

status=0
gh run watch "$run" -R "$repo" --exit-status --interval 20 >/dev/null || status=$?

out=${out:-build/e2e-runs/$run}
mkdir -p "$out"
gh run download "$run" -R "$repo" -n android-e2e -D "$out" || echo "No artifacts to download." >&2

echo
gh run view "$run" -R "$repo" --json jobs --jq '.jobs[0].steps[] |
  select(.startedAt != null and .completedAt != null) |
  "\((.completedAt | fromdate) - (.startedAt | fromdate))s\t\(.conclusion)\t\(.name)"'
echo
if [ "$status" = 0 ]; then echo "PASSED"; else echo "FAILED (gh run view $run -R $repo --log-failed)"; fi
echo "Run: https://github.com/$repo/actions/runs/$run"
echo "Artifacts: $out"
find "$out" -type f | sort
exit "$status"
