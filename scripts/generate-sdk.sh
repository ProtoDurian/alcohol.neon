#!/usr/bin/env bash
#
# Regenerate the zinc Dart DTOs from its OpenAPI spec.
#
# MODELS-ONLY: swagger_parser also emits Retrofit/dio REST clients, but we keep
# our own ApiClient (Result<T>/Problem, lazy bearer), so the generated clients
# are deleted here and dio/retrofit never enter our dependency tree. The DTOs are
# standalone json_serializable classes; build_runner generates their *.g.dart.
#
# Usage: ./scripts/generate-sdk.sh [SPEC_URL]   (run from repo root)
#        or: pls generate:sdk  /  task generate:sdk
set -euo pipefail

SPEC_URL="${1:-https://api.zinc.alcohol.pichu.cluster.atomi.cloud/swagger/v1/swagger.json}"
SPEC_FILE="openapi/zinc.swagger.json"
OUT="lib/generated/zinc"

echo "==> Fetching zinc OpenAPI spec"
echo "    $SPEC_URL"
mkdir -p openapi
if curl -sS -f -m 30 "$SPEC_URL" -o "$SPEC_FILE.tmp"; then
  mv "$SPEC_FILE.tmp" "$SPEC_FILE"
  echo "    updated $SPEC_FILE"
else
  rm -f "$SPEC_FILE.tmp"
  echo "    WARN: fetch failed — falling back to committed $SPEC_FILE"
fi

# zinc marks HabitOverviewHabitRes.sortOrder required, but zinc from before
# alcohol.zinc#97 (still on some landscapes) doesn't send it, and every neon
# release ships to all three. Keep it optional so those overviews still decode;
# Today turns reorder off when it's missing. canUndo (alcohol.zinc#118) is the
# same: an older zinc sends none, and Today then offers no undo. firstDay
# (alcohol.zinc#132) too: without it, past days list every habit as before.
# paused (habits) and suspendedByPlan (proof bindings) are newer than the
# zinc 1.51.0 on pikachu and raichu, which send neither. pictureKey
# (alcohol.zinc#133) is newer still: without it, a habit shows the picture its
# name suggests. VisitDayRes.vacation (alcohol.zinc 1.65.1) is newer too:
# without it, no visit day shows as a vacation.
echo "==> Making fields an older zinc doesn't send optional"
jq '.components.schemas.HabitOverviewHabitRes.required |= map(select(. != "sortOrder" and . != "canUndo" and . != "firstDay" and . != "paused" and . != "pictureKey"))
  | .components.schemas.HabitVersionRes.required |= map(select(. != "pictureKey"))
  | .components.schemas.HabitRes.required |= map(select(. != "pictureKey"))
  | .components.schemas.ProofBindingRes.required |= map(select(. != "suspendedByPlan"))
  | .components.schemas.VisitDayRes.required |= map(select(. != "vacation"))' \
  "$SPEC_FILE" >"$SPEC_FILE.tmp"
mv "$SPEC_FILE.tmp" "$SPEC_FILE"

# PlanRes.vacationMaxDays (plan limits) is new too: an older zinc sends none,
# and the vacation calendar then sets no length limit (zinc still enforces it).
# freezePolicy (on plans and the protection balance) is the same: without it
# the app shows the numbers only and promises no earning rules.
echo "==> Making PlanRes.vacationMaxDays and both freezePolicy fields optional"
jq '.components.schemas.PlanRes.required |= map(select(. != "vacationMaxDays" and . != "freezePolicy"))
  | .components.schemas.ProtectionBalanceRes.required |= map(select(. != "freezePolicy"))' \
  "$SPEC_FILE" >"$SPEC_FILE.tmp"
mv "$SPEC_FILE.tmp" "$SPEC_FILE"

# Store billing (alcohol.zinc#140) added hasAccess, autoRenew and supportRequired
# to SubscriptionRes. An older zinc sends none; the app then reads the plan from
# tier and status as before.
echo "==> Making the store billing fields on SubscriptionRes optional"
jq '.components.schemas.SubscriptionRes.required |= map(select(. != "hasAccess" and . != "autoRenew" and . != "supportRequired"))' \
  "$SPEC_FILE" >"$SPEC_FILE.tmp"
mv "$SPEC_FILE.tmp" "$SPEC_FILE"

# Any field zinc makes required after its model first shipped stays optional:
# installed apps meet older zinc (a landscape behind, or a rollback), and one
# missing required field fails the whole response. openapi/zinc.required.json
# holds each model's required fields as they first reached this script; a
# model's list never grows, and a new model's list is recorded as it is.
REQUIRED="openapi/zinc.required.json"
[ -f "$REQUIRED" ] || echo '{}' >"$REQUIRED"
echo "==> Keeping fields zinc made required later optional ($REQUIRED)"
jq -r --slurpfile base "$REQUIRED" '.components.schemas | to_entries[]
  | .key as $k | ($base[0][$k]) as $b
  | select($b != null) | (.value.required // [])[] | select(. as $f | $b | index($f) | not)
  | "    optional: \($k).\(.)"' "$SPEC_FILE"
jq --slurpfile base "$REQUIRED" '.components.schemas |= with_entries(
    .key as $k | ($base[0][$k]) as $b
    | if $b == null or .value.required == null then .
      else .value.required |= map(select(. as $f | $b | index($f))) end)' \
  "$SPEC_FILE" >"$SPEC_FILE.tmp"
mv "$SPEC_FILE.tmp" "$SPEC_FILE"
jq --slurpfile spec "$SPEC_FILE" -S 'reduce ($spec[0].components.schemas | to_entries[]) as $e (.;
    if has($e.key) then . else .[$e.key] = (($e.value.required // []) | sort) end)' \
  "$REQUIRED" >"$REQUIRED.tmp"
mv "$REQUIRED.tmp" "$REQUIRED"

echo "==> Generating DTOs (swagger_parser)"
rm -rf "$OUT"
flutter pub run swagger_parser

echo "==> Dropping generated REST clients (we use our own ApiClient)"
rm -rf "$OUT/clients"

# The zinc spec's AirwallexEvent declares duplicate snake+camel properties
# (account_id AND accountId, created_at AND createdAt) which collapse to the same
# Dart field and won't compile. These are server-to-server payment-webhook types
# the app never deserializes (nothing we call references them), so prune them.
echo "==> Pruning unused Airwallex webhook models (spec duplicate-property quirk)"
rm -f "$OUT"/models/airwallex_event*.dart

echo "==> Rewriting export barrel (models only)"
{
  echo "// GENERATED — do not edit by hand. Models-only barrel."
  echo "// The Retrofit/dio clients swagger_parser emits are dropped; see scripts/generate-sdk.sh."
  echo "// Regenerate with: pls generate:sdk"
  for f in "$OUT"/models/*.dart; do
    [ -f "$f" ] || continue
    case "$f" in *.g.dart) continue ;; esac
    echo "export 'models/$(basename "$f")';"
  done
} >"$OUT/export.dart"

echo "==> build_runner (json_serializable *.g.dart)"
flutter pub run build_runner build

echo "==> Done. DTOs in $OUT/models, barrel at $OUT/export.dart"
