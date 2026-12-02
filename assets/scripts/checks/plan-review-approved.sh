#!/bin/sh
# Plan-review check: pass only when this attempt bead records an approved verdict.
# Gas City 1.5.1 runs the check with GC_BEAD_ID set to the attempt bead.
set -eu
bead=${GC_BEAD_ID:?GC_BEAD_ID is required}
fail() { echo "plan review not approved on $bead: $*" >&2; exit 1; }
out=$(gc bd show "$bead" --json) || fail "cannot read $bead"
verdict=$(printf '%s\n' "$out" | jq -r '
  (if type == "array" then .[0] else . end).metadata["design_review.verdict"] // ""') ||
  fail "$bead is not a JSON object"
case "$verdict" in
  approved) echo "plan review approved on $bead" ;;
  *) fail "verdict '${verdict}'" ;;
esac
