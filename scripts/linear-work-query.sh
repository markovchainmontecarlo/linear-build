#!/bin/sh
# Gas City 1.5.1: preserve assigned-work priority and filter before selecting a candidate.
set -eu
route=${1:?expected qualified role}
eligible() {
  jq -ce '
    # defer_until is a Go time.Time in RFC 3339: Z or a numeric offset, with
    # optional fractional seconds. A value that does not parse is not due.
    def epoch:
      [capture("^(?<t>[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2})(\\.[0-9]+)?(?<z>Z|(?<s>[+-])(?<h>[0-9]{2}):(?<m>[0-9]{2}))$")]
      | if length != 1 then null else .[0]
        | ((.t + "Z") | fromdateiso8601)
          - (if .z == "Z" then 0
             else (if .s == "+" then 1 else -1 end) * ((.h | tonumber) * 3600 + (.m | tonumber) * 60)
             end)
        end;
    def due:
      if . == null or . == "" then true
      else (try epoch catch null) as $t | $t != null and $t <= now
      end;
    if type != "array" then error("expected Gas City candidate array") else
      map(select(
        (.metadata["gc.kind"] != "workflow" or .metadata["gc.workflow_expanded"] != "true")
        and (.status != "closed")
        and (.defer_until | due)
        and (.is_blocked != true)
        and (all(.blocked_by[]?; .status == "closed"))
        and (all(.labels[]?; ascii_downcase | . != "hold:mayor" and . != "hold:external"))
      ))
    end'
}

for identity in "${GC_SESSION_ID:-}" "${GC_SESSION_NAME:-}" "${GC_ALIAS:-}"; do
  [ -n "$identity" ] || continue
  rows=$(gc ready --status in_progress --assignee "$identity" --limit 0 --json)
  candidates=$(printf '%s\n' "$rows" | eligible)
  if [ "$candidates" != '[]' ]; then
    printf '%s\n' "$candidates"
    exit 0
  fi
done

for identity in "${GC_SESSION_ID:-}" "${GC_SESSION_NAME:-}" "${GC_ALIAS:-}"; do
  [ -n "$identity" ] || continue
  rows=$(gc ready --assignee "$identity" --limit 0 --json)
  candidates=$(printf '%s\n' "$rows" | eligible)
  if [ "$candidates" != '[]' ]; then
    printf '%s\n' "$candidates"
    exit 0
  fi
done

case "${GC_SESSION_ORIGIN:-}" in
  ephemeral|'') ;;
  *) if [ "${GC_ALIAS:-}" != "$route" ]; then
       printf '[]\n'
       exit 0
     fi ;;
esac

rows=$(gc ready --metadata-field "gc.routed_to=$route" --unassigned \
  --exclude-type epic --exclude-label hold:mayor --limit 0 --json)
candidates=$(printf '%s\n' "$rows" | eligible)
if [ "$candidates" != '[]' ]; then
  printf '%s\n' "$candidates"
  exit 0
fi

# A root-only workflow can use run_target without routed_to.
rows=$(gc ready --metadata-field "gc.run_target=$route" --unassigned \
  --exclude-type epic --exclude-label hold:mayor --sort oldest --limit 0 --json)
candidates=$(printf '%s\n' "$rows" | eligible)
printf '%s\n' "$candidates" | jq -c '
  map(select(.metadata["gc.kind"] == "workflow" and (.metadata["gc.routed_to"] // "") == ""))'
