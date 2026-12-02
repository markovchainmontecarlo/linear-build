#!/bin/sh
# Use a dedicated Rig with only one active assignment.
set -eu
city=${1:?expected City directory}
rig=${2:?expected Rig name}
root=${3:?expected outer workflow root ID}

rig_bd() {
  gc --city "$city" --rig "$rig" bd "$@"
}

while :; do
  state=$(rig_bd show "$root" --json)
  status=$(printf '%s\n' "$state" | jq -er '
    (if type == "array" then .[0] else . end).status')
  [ "$status" != closed ] || exit 0

  rows=$(rig_bd list --status open,in_progress --include-ephemeral --limit 0 --json)
  roots=$(printf '%s\n' "$rows" | jq -er '
    map(select(.metadata["gc.kind"] == "workflow"
      and .metadata["gc.workflow_expanded"] == "true"
      and (.metadata["gc.routed_to"] // "") != ""
      and (.assignee // "") == ""))
    | map([.id, .status, .metadata["gc.routed_to"]] | @tsv) | join("\n")')
  while IFS="$(printf '\t')" read -r id observed route; do
    [ -n "$id" ] || continue
    if rig_bd update "$id" --if-status "$observed" --if-assignee '' \
      --status in_progress --unset-metadata gc.routed_to; then
      printf '%s unrouted %s (was %s)\n' "$(date -u +%FT%TZ)" "$id" "$route"
    else
      result=$?
      [ "$result" -eq 13 ] || exit "$result"
    fi
  done <<ROWS
$roots
ROWS
  sleep 2
done
