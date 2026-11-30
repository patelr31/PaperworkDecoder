#!/bin/bash
# Usage: tests/run.sh <simulator-udid> <appcheck-debug-token-file> [force-cloud 0|1] [ask-followup 0|1]
# Env: TEST_DIR (inputs folder), TEST_MODE=letters|medical, TEST_NO_CONSENT=1, SKIP_BUILD=1
# Builds, launches the app with TEST_DIR=tests/inputs and prints one JSON line per input.
set -e
U="$1"; TOK="$2"; FC="${3:-0}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
[ "${SKIP_BUILD:-0}" = "1" ] || xcodebuild -project PaperworkDecoder.xcodeproj -scheme PaperworkDecoder -destination "id=$U" -derivedDataPath build -skipMacroValidation build 2>&1 | grep -E "error:|BUILD (SUCCEEDED|FAILED)"
xcrun simctl install "$U" build/Build/Products/Debug-iphonesimulator/PaperworkDecoder.app
RUN=$RANDOM$RANDOM
SIMCTL_CHILD_TEST_RUN="$RUN" SIMCTL_CHILD_TEST_DIR="${TEST_DIR:-$ROOT/tests/inputs}" SIMCTL_CHILD_TEST_MODE="${TEST_MODE:-letters}" SIMCTL_CHILD_TEST_NO_CONSENT="${TEST_NO_CONSENT:-0}" SIMCTL_CHILD_TEST_FORCE_CLOUD="$FC" SIMCTL_CHILD_TEST_ASK="${4:-0}" SIMCTL_CHILD_FIRAAppCheckDebugToken="$(cat "$TOK")" \
  xcrun simctl launch --terminate-running-process "$U" dev.paperworkdecoder.app >/dev/null
for i in $(seq 1 100); do
  sleep 4
  OUT=$(xcrun simctl spawn "$U" log show --last 10m --info --predicate 'subsystem == "dev.paperworkdecoder"' --style compact 2>/dev/null | grep -F "TEST[$RUN]" || true)
  echo "$OUT" | grep -q "\] done" && break
done
echo "$OUT" | sed -E "s/^.*TEST\[[0-9]+\] (result )?//" > tests/last-run.jsonl
cat tests/last-run.jsonl
