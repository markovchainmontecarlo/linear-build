#!/bin/sh
# Publish check: pass only when the publisher's recorded readback shows every
# authorized destination holding the approved commit recorded by finalize, and
# an authorized PR meeting the assignment's base, state and required-check
# criteria. The finalization scope creates publish only after finalize passes.
#
# Gas City 1.5.1 runs the check with GC_BEAD_ID set to the publish attempt bead,
# in a sandbox: HOME is the City directory and only Beads and Dolt credentials
# pass through, so neither gh nor Git can authenticate to the remote here. The
# publisher, which holds those credentials, reads the remote back and records
# linear.publish.* on its bead; this check derives the expected values from
# beads, the final report and the local worktree, and compares.
set -eu

fail() {
  echo "publication not delivered: $*" >&2
  exit 1
}

# gc_object <what> <gc arguments>: one JSON object from gc. A gc failure or a result
# that is not an object fails the check; neither establishes any value.
gc_object() {
  what=$1
  shift
  out=$(gc "$@") || fail "cannot read $what"
  printf '%s\n' "$out" | jq -ce 'if type == "array" then .[0] else . end | objects' 2>/dev/null ||
    fail "$what is not a JSON object"
}

# meta <object> <key>: the value as text. `gc bd update --set-metadata k=false`
# stores a JSON boolean, which jq's `//` would turn into "".
meta() {
  printf '%s\n' "$1" | jq -r --arg key "$2" '.metadata[$key] | if . == null then "" else tostring end'
}

full_sha() {
  [ ${#1} -eq 40 ] || return 1
  case $1 in *[!0-9a-f]*) return 1 ;; esac
}

bead=${GC_BEAD_ID:?GC_BEAD_ID is required}
attempt=$(gc_object "attempt $bead" bd show "$bead" --json) || exit 1
root_id=$(meta "$attempt" gc.root_bead_id)
[ -n "$root_id" ] || fail "$bead has no gc.root_bead_id"

root=$(gc_object "root $root_id" bd show "$root_id" --json) || exit 1
push=$(meta "$root" gc.var.push)
open_pr=$(meta "$root" gc.var.open_pr)
report=$(meta "$root" gc.build.final_report_path)
approved=$(meta "$root" linear.approved_sha)
convoy=$(meta "$root" gc.var.convoy_id)

case "$push" in
  true|false) ;;
  *) fail "root gc.var.push must be true or false" ;;
esac
case "$open_pr" in
  true|false) ;;
  *) fail "root gc.var.open_pr must be true or false" ;;
esac

full_sha "$approved" || fail "root linear.approved_sha '$approved' is not a full commit"
[ -n "$report" ] && [ -f "$report" ] || fail "final report '$report' is missing"
grep -Fq "$approved" "$report" || fail "final report does not cite $approved"

[ -n "$convoy" ] || fail "root has no gc.var.convoy_id"
status=$(gc_object "launch convoy $convoy" convoy status "$convoy" --json) || exit 1
request_id=$(printf '%s\n' "$status" |
  jq -r 'if (.children | length) == 1 then .children[0].id // "" else "" end')
[ -n "$request_id" ] || fail "launch convoy $convoy does not hold exactly one request"
request=$(gc_object "request $request_id" bd show "$request_id" --json) || exit 1
work_dir=$(meta "$request" work_dir)
baseline=$(meta "$request" linear.baseline_sha)
base_ref=$(meta "$request" linear.base_ref)
required_checks=$(meta "$request" linear.required_checks)

case "$required_checks" in
  true|false|"") ;;
  *) fail "request $request_id linear.required_checks must be true, false or unset" ;;
esac
full_sha "$baseline" || fail "request $request_id linear.baseline_sha '$baseline' is not a full commit"
[ "$approved" != "$baseline" ] || fail "approved commit equals baseline $baseline"
# git -C on an empty, relative or nested path would inspect another repository.
case "$work_dir" in
  /*) ;;
  *) fail "request $request_id work_dir '$work_dir' is not an absolute path" ;;
esac
top=$(git -C "$work_dir" rev-parse --show-toplevel) || fail "cannot read worktree '$work_dir'"
[ "$(cd "$top" && pwd -P)" = "$(cd "$work_dir" && pwd -P)" ] ||
  fail "work_dir '$work_dir' is not the top of worktree $top"
head=$(git -C "$work_dir" rev-parse HEAD) || fail "cannot read worktree '$work_dir'"
[ "$head" = "$approved" ] || fail "worktree HEAD $head differs from approved $approved"
worktree_status=$(git -C "$work_dir" status --porcelain) || fail "cannot read worktree status for $work_dir"
[ -z "$worktree_status" ] || fail "worktree $work_dir is dirty"

# recorded <key> <expected>: the publisher's readback on this attempt bead.
recorded() {
  got=$(meta "$attempt" "$1")
  [ "$got" = "$2" ] || fail "$bead records $1='$got', not '$2'"
}

if [ "$push" = true ]; then
  recorded linear.publish.remote_head "$approved"
fi
pr_url=
if [ "$open_pr" = true ]; then
  # The PR base is the request's linear.base_ref when set, otherwise the
  # default branch of the worktree's origin, as stock prepare-worktree derives it.
  if [ -z "$base_ref" ]; then
    base_ref=$(git -C "$work_dir" symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null |
      sed 's|^origin/||') || true
    [ -n "$base_ref" ] ||
      fail "request $request_id has no linear.base_ref and $work_dir has no origin/HEAD"
  fi
  # host/owner/repo from the origin URL in any of its https, ssh or scp forms.
  origin=$(git -C "$work_dir" remote get-url origin) || fail "cannot read the origin URL of $work_dir"
  repo=$(printf '%s\n' "$origin" |
    sed -e 's|\.git$||' -e 's|^[a-z+]*://||' -e 's|^[^@/]*@||' -e 's|:|/|')
  pr_url=$(meta "$attempt" linear.publish.pr_url)
  number=${pr_url#"https://$repo/pull/"}
  case "$number" in
    "$pr_url" | "" | *[!0-9]*) fail "$bead records PR URL '$pr_url', not a pull request of $repo" ;;
  esac
  recorded linear.publish.pr_head "$approved"
  recorded linear.publish.pr_base "$base_ref"
  recorded linear.publish.pr_state OPEN
  if [ "$required_checks" = true ]; then
    recorded linear.publish.required_checks pass
  fi
fi

echo "publication delivered $approved (push=$push open_pr=$open_pr${pr_url:+ pr=$pr_url base=$base_ref required_checks=${required_checks:-false}})"
