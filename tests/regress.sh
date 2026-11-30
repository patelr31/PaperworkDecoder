#!/bin/bash
# Runs every test set through the app in the simulator (sequentially) and saves results to tests/results/.
U="$1"; TOK="$2"; ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"; mkdir -p tests/results
run() { # name mode dir forceCloud
  SKIP_BUILD=1 TEST_MODE="$2" TEST_DIR="$ROOT/$3" tests/run.sh "$U" "$TOK" "${4:-0}" >/dev/null 2>&1
  cp tests/last-run.jsonl "tests/results/$1.jsonl"; echo "done $1 ($(grep -c '"file"' tests/results/$1.jsonl) results)"
}
run med-base medical tests/medical
run med-qa1 medical tests/qa/medical
run med-qa2 medical tests/qa/round2/medical
run let-base letters tests/inputs
run let-qa1 letters tests/qa/letters
run let-qa2 letters tests/qa/round2/letters
run let-qa1-cloud letters tests/qa/letters 1
run bills bills tests/bills
run files-med medical tests/files
echo ALL_DONE
