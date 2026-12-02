#!/bin/sh
# Offline checks for the linear-build scripts against fixture Gas City state and
# disposable Git repositories. Requires sh, jq and git. Run from any directory.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
pack=$(dirname "$here")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin"
cp "$here/fake-gc" "$tmp/bin/gc"
chmod +x "$tmp/bin/gc"
PATH="$tmp/bin:$PATH"
GIT_AUTHOR_NAME=fixture GIT_AUTHOR_EMAIL=fixture@example.invalid
GIT_COMMITTER_NAME=fixture GIT_COMMITTER_EMAIL=fixture@example.invalid
export PATH GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL
unset GC_SESSION_ID GC_SESSION_NAME GC_ALIAS GC_SESSION_ORIGIN GC_BEAD_ID 2>/dev/null || true

failed=0
count=0
fixture() {
  count=$((count + 1))
  FIX="$tmp/fix$count"
  mkdir "$FIX"
  export FIX
}
passed=0
ok() { printf 'ok   %s\n' "$1"; passed=$((passed + 1)); }
bad() { printf 'FAIL %s\n' "$1"; failed=$((failed + 1)); }

# --- work query: expanded roots never become claim candidates ----------------
query() { "$pack/scripts/linear-work-query.sh" gc.run-operator | jq -c 'map(.id)'; }
expect_query() {
  name=$1 want=$2
  got=$(query 2>"$FIX/stderr") || { bad "$name (exit $?: $(cat "$FIX/stderr"))"; return; }
  if [ "$got" = "$want" ]; then ok "$name"; else bad "$name: got $got, want $want"; fi
}
outer='{"id":"outer","status":"open","metadata":{"gc.kind":"workflow","gc.workflow_expanded":"true","gc.routed_to":"gc.run-operator"}}'
drain='{"id":"item-root","status":"open","metadata":{"gc.kind":"workflow","gc.workflow_expanded":"true","gc.routed_to":"gc.run-operator"}}'
step='{"id":"step","status":"open","metadata":{"gc.kind":"task","gc.routed_to":"gc.run-operator"}}'
fresh='{"id":"fresh-root","status":"open","metadata":{"gc.kind":"workflow","gc.routed_to":"gc.run-operator"}}'
rootonly='{"id":"root-only","status":"open","metadata":{"gc.kind":"workflow","gc.run_target":"gc.run-operator"}}'

fixture
printf '[%s,%s,%s]\n' "$outer" "$drain" "$step" >"$FIX/ready-routed.json"
expect_query "query excludes expanded outer and drain-item roots, keeps the step" '["step"]'

fixture
printf '[%s,%s]\n' \
  '{"id":"outer","status":"in_progress","assignee":"s1","metadata":{"gc.kind":"workflow","gc.workflow_expanded":"true"}}' \
  '{"id":"cont","status":"in_progress","assignee":"s1","metadata":{"gc.kind":"task"}}' >"$FIX/ready-assigned-in-progress.json"
printf '[%s]\n' "$step" >"$FIX/ready-routed.json"
export GC_SESSION_ID=s1
expect_query "query returns the assigned continuation first, never an assigned expanded root" '["cont"]'

fixture
printf '[%s]\n' '{"id":"outer","status":"in_progress","assignee":"s1","metadata":{"gc.kind":"workflow","gc.workflow_expanded":"true"}}' \
  >"$FIX/ready-assigned-in-progress.json"
printf '[%s]\n' "$step" >"$FIX/ready-routed.json"
expect_query "query skips an expanded root left assigned after a restart" '["step"]'
unset GC_SESSION_ID

fixture
printf '[%s]\n' "$fresh" >"$FIX/ready-routed.json"
expect_query "query keeps an unexpanded routed workflow root claimable" '["fresh-root"]'

fixture
printf '[%s]\n' "$outer" >"$FIX/ready-routed.json"
printf '[%s,%s]\n' "$rootonly" \
  '{"id":"old-root","status":"open","metadata":{"gc.kind":"workflow","gc.workflow_expanded":"true","gc.run_target":"gc.run-operator"}}' \
  >"$FIX/ready-run-target.json"
expect_query "query falls back to a root-only workflow and excludes expanded run_target roots" '["root-only"]'

fixture
printf '[%s,%s]\n' "$outer" "$drain" >"$FIX/ready-routed.json"
expect_query "query offers nothing when only expanded roots are routed" '[]'

# defer_until: Z and numeric offsets parse; an unparsable value is not due.
fixture
hour_ago=$(jq -nr 'now - 3600 | strftime("%Y-%m-%dT%H:%M:%S")')
deferred() { printf '{"id":"%s","status":"open","defer_until":"%s","metadata":{"gc.kind":"task","gc.routed_to":"gc.run-operator"}}' "$1" "$2"; }
printf '[%s,%s,%s,%s,%s,%s,%s]\n' \
  "$(deferred past-z 2000-01-01T00:00:00Z)" \
  "$(deferred future-z 2099-01-01T00:00:00.5Z)" \
  "$(deferred past-offset 2000-01-01T00:00:00.123456-05:00)" \
  "$(deferred future-offset 2099-01-01T00:00:00+00:00)" \
  "$(deferred east "$hour_ago+05:00")" \
  "$(deferred west "$hour_ago-05:00")" \
  "$(deferred garbage soon)" >"$FIX/ready-routed.json"
expect_query "query treats only parsed past defer_until values as due, applying the offset" '["past-z","past-offset","east"]'

# --- watcher: unroutes expanded roots with guarded updates -------------------
fixture
printf '0\n' >"$FIX/bead-outer.seq"
printf '%s\n' '{"id":"outer","status":"open"}' >"$FIX/bead-outer.0.json"
printf '%s\n' '{"id":"outer","status":"closed"}' >"$FIX/bead-outer.json"
printf '[%s,%s,%s]\n' "$outer" "$step" \
  '{"id":"taken","status":"in_progress","assignee":"w","metadata":{"gc.kind":"workflow","gc.workflow_expanded":"true","gc.routed_to":"gc.run-operator"}}' \
  >"$FIX/list.json"
if out=$("$pack/scripts/linear-watch-roots.sh" /city project outer 2>&1) &&
  printf '%s\n' "$out" | grep -q 'unrouted outer (was gc.run-operator)' &&
  grep -qx -- "--city /city --rig project bd update outer --if-status open --if-assignee  --status in_progress --unset-metadata gc.routed_to" "$FIX/gc.log" &&
  [ "$(grep -c 'bd update' "$FIX/gc.log")" -eq 1 ]; then
  ok "watcher unroutes only the unassigned expanded root and exits when the root closes"
else
  bad "watcher: $out; $(cat "$FIX/gc.log")"
fi

fixture
printf '0\n' >"$FIX/bead-outer.seq"
printf '%s\n' '{"id":"outer","status":"open"}' >"$FIX/bead-outer.0.json"
printf '%s\n' '{"id":"outer","status":"closed"}' >"$FIX/bead-outer.json"
printf '[%s]\n' "$outer" >"$FIX/list.json"
printf '13\n' >"$FIX/update-exit"
if "$pack/scripts/linear-watch-roots.sh" /city project outer >/dev/null 2>&1; then
  ok "watcher tolerates a lost race (guard exit 13)"
else
  bad "watcher exited on a stale guard"
fi

# --- plan-review check --------------------------------------------------------
# expect_plan_review <name> <metadata members> pass | fail <reason>
expect_plan_review() {
  name=$1 want=$3 reason=${4:-}
  fixture
  printf '{"id":"PR1","metadata":{%s}}\n' "$2" >"$FIX/bead-PR1.json"
  if GC_BEAD_ID=PR1 "$pack/assets/scripts/checks/plan-review-approved.sh" >"$FIX/out" 2>&1; then got=pass; else got=fail; fi
  if [ "$got" != "$want" ]; then
    bad "$name: got $got: $(cat "$FIX/out")"
  elif [ "$want" = fail ] && ! grep -Fq -- "$reason" "$FIX/out"; then
    bad "$name: reason '$reason' missing from: $(cat "$FIX/out")"
  else
    ok "$name"
  fi
}
expect_plan_review "plan-review check passes an approved verdict" '"design_review.verdict":"approved"' pass
expect_plan_review "plan-review check fails an iterate verdict" '"design_review.verdict":"iterate"' fail "verdict 'iterate'"
expect_plan_review "plan-review check fails a missing verdict" '"gc.outcome":"pass"' fail "verdict ''"
fixture
if GC_BEAD_ID=PR1 "$pack/assets/scripts/checks/plan-review-approved.sh" >"$FIX/out" 2>&1; then
  bad "plan-review check passed an unreadable bead"
elif grep -Fq "cannot read PR1" "$FIX/out"; then
  ok "plan-review check fails when the attempt bead cannot be read"
else
  bad "plan-review unreadable bead: $(cat "$FIX/out")"
fi

# --- publication check --------------------------------------------------------
# publication <push> <open_pr>: build a fixture with a worktree on branch feature
# at the approved commit, an origin with a default branch, Gas City state, and
# the publisher's matching readback on the attempt bead.
publication() {
  fixture
  git init -q --bare "$FIX/remote.git"
  git clone -q "$FIX/remote.git" "$FIX/wt" 2>/dev/null
  git -C "$FIX/wt" commit -q --allow-empty -m baseline
  git -C "$FIX/wt" push -q origin HEAD:refs/heads/main
  git -C "$FIX/wt" remote set-head origin main
  git -C "$FIX/wt" remote set-url origin https://github.com/example/app.git
  baseline=$(git -C "$FIX/wt" rev-parse HEAD)
  git -C "$FIX/wt" checkout -q -b feature
  git -C "$FIX/wt" commit -q --allow-empty -m change
  approved=$(git -C "$FIX/wt" rev-parse HEAD)
  printf 'approved_sha: %s\n' "$approved" >"$FIX/factory-run.md"
  wd=$FIX/wt
  root "$1" "$2" "$approved"
  printf '%s\n' '{"convoy":{"id":"C"},"children":[{"id":"Q","status":"open"}]}' >"$FIX/convoy-C.json"
  request false
  readback "\"linear.publish.remote_head\":\"$approved\",\"linear.publish.pr_url\":\"https://github.com/example/app/pull/7\",\"linear.publish.pr_head\":\"$approved\",\"linear.publish.pr_base\":\"main\",\"linear.publish.pr_state\":\"OPEN\""
}
# readback <metadata members>: the publisher's recorded observations.
readback() {
  printf '{"id":"P1","metadata":{"gc.root_bead_id":"R","gc.step_id":"delivery.publish","gc.attempt":"1"%s}}\n' \
    "${1:+,$1}" >"$FIX/bead-P1.json"
}
# record <key> <value>: replace one readback value.
record() {
  jq -c --arg k "$1" --arg v "$2" '.metadata[$k] = $v' "$FIX/bead-P1.json" >"$FIX/p1" && mv "$FIX/p1" "$FIX/bead-P1.json"
}
# request <required_checks> [base_ref]: the request bead with work_dir $wd and
# $baseline. The documented dispatch sets no base_ref.
request() {
  printf '{"id":"Q","metadata":{"work_dir":"%s","linear.baseline_sha":"%s","linear.required_checks":"%s"%s}}\n' \
    "$wd" "$baseline" "$1" "${2:+,\"linear.base_ref\":\"$2\"}" >"$FIX/bead-Q.json"
}
root() {
  printf '{"id":"R","metadata":{"gc.var.push":"%s","gc.var.open_pr":"%s","gc.var.convoy_id":"C","gc.build.final_report_path":"%s","linear.approved_sha":"%s"}}\n' \
    "$1" "$2" "$FIX/factory-run.md" "$3" >"$FIX/bead-R.json"
}
publish_check() { GC_BEAD_ID=P1 "$pack/assets/scripts/checks/publication-delivered.sh" >"$FIX/out" 2>&1; }
# expect_publish <name> pass | <name> fail <reason>: a failure must report <reason>.
expect_publish() {
  name=$1 want=$2 reason=${3:-}
  if publish_check; then got=pass; else got=fail; fi
  if [ "$got" != "$want" ]; then
    bad "$name: got $got: $(cat "$FIX/out")"
  elif [ "$want" = fail ] && ! grep -Fq -- "$reason" "$FIX/out"; then
    bad "$name: reason '$reason' missing from: $(cat "$FIX/out")"
  else
    ok "$name"
  fi
}

publication true true
expect_publish "publish check passes readback of the approved SHA on the remote branch and PR" pass

publication false false
readback ""
expect_publish "publish check passes a no-publish run on the local approved head" pass

publication true true
root "" true "$approved"
expect_publish "publish check fails without an explicit push setting" fail "root gc.var.push must be true or false"

publication true true
root true "" "$approved"
expect_publish "publish check fails without an explicit PR setting" fail "root gc.var.open_pr must be true or false"

publication true true
printf 'invalid index\n' >"$FIX/wt/.git/index"
expect_publish "publish check fails when Git cannot read worktree status" fail "cannot read worktree status"

publication true false
record linear.publish.remote_head "$baseline"
expect_publish "publish check fails a stale remote head" fail "records linear.publish.remote_head='$baseline'"

publication true false
readback ""
expect_publish "publish check fails an authorized push without remote readback" fail "records linear.publish.remote_head=''"

publication true true
record linear.publish.pr_head "$baseline"
expect_publish "publish check fails a stale PR head" fail "records linear.publish.pr_head='$baseline'"

publication true true
record linear.publish.pr_base release
expect_publish "publish check fails a matching PR head on the wrong base" fail "records linear.publish.pr_base='release', not 'main'"

publication true true
record linear.publish.pr_base release
request false release
expect_publish "publish check passes a PR on the base named by linear.base_ref" pass

publication true true
git -C "$FIX/wt" remote set-head origin -d
expect_publish "publish check fails without linear.base_ref or origin/HEAD" fail "has no linear.base_ref"

publication true true
record linear.publish.pr_state CLOSED
expect_publish "publish check fails a closed PR with a matching head" fail "pr_state='CLOSED'"

publication true true
record linear.publish.pr_state MERGED
expect_publish "publish check fails a merged PR with a matching head" fail "pr_state='MERGED'"

publication true true
record linear.publish.pr_url https://github.com/other/fork/pull/7
expect_publish "publish check fails a PR URL outside the repository" fail "not a pull request of github.com/example/app"

publication true true
git -C "$FIX/wt" remote set-url origin git@github.com:example/app.git
expect_publish "publish check matches the PR URL to an scp-form origin" pass

publication true true
record linear.publish.pr_url ""
expect_publish "publish check fails when no PR is recorded" fail "records PR URL ''"

publication true true
request true
record linear.publish.required_checks fail
expect_publish "publish check fails failing required checks" fail "required_checks='fail'"

publication true true
request true
expect_publish "publish check fails required checks without a recorded result" fail "required_checks=''"

publication true true
request true
record linear.publish.required_checks pass
expect_publish "publish check passes required checks recorded as passing" pass

publication true true
record linear.publish.required_checks fail
expect_publish "publish check ignores checks the assignment does not require" pass

publication true false
jq -c '.metadata["gc.var.open_pr"] = false' "$FIX/bead-R.json" >"$FIX/r" && mv "$FIX/r" "$FIX/bead-R.json"
expect_publish "publish check reads open_pr stored as a JSON boolean false" pass

publication true true
request True
expect_publish "publish check fails an unrecognized linear.required_checks value" fail "linear.required_checks must be true, false or unset"

publication false false
git -C "$FIX/wt" reset -q --hard "$baseline"
root false false "$baseline"
printf 'approved_sha: %s\n' "$baseline" >"$FIX/factory-run.md"
expect_publish "publish check fails when the approved head equals the baseline" fail "approved commit equals baseline"

publication true true
rm "$FIX/factory-run.md"
expect_publish "publish check fails without a final report" fail "final report"

publication false false
printf 'x\n' >"$FIX/wt/untracked"
expect_publish "publish check fails a dirty worktree" fail "is dirty"

publication true true
git -C "$FIX/wt" commit -q --allow-empty -m unpublished
expect_publish "publish check fails when the worktree has commits beyond the approved SHA" fail "differs from approved"

# Missing or failed observations establish nothing.
publication true true
touch "$FIX/bead-Q.fail"
expect_publish "publish check rejects request JSON from a failed read" fail "cannot read request Q"

publication true true
rm "$FIX/bead-Q.json"
expect_publish "publish check fails when the request cannot be read" fail "cannot read request Q"

publication true true
printf '[]\n' >"$FIX/bead-R.json"
expect_publish "publish check fails when the root read returns no object" fail "root R is not a JSON object"

publication true true
rm "$FIX/convoy-C.json"
expect_publish "publish check fails when the launch convoy cannot be read" fail "cannot read launch convoy C"

publication true true
printf '%s\n' '{"convoy":{"id":"C"},"children":[{"id":"Q"},{"id":"Q2"}]}' >"$FIX/convoy-C.json"
expect_publish "publish check fails a launch convoy with two requests" fail "does not hold exactly one request"

publication true true
root true true ""
expect_publish "publish check fails without root linear.approved_sha" fail "root linear.approved_sha '' is not a full commit"

publication true true
root true true "$(printf '%s' "$approved" | cut -c1-12)"
expect_publish "publish check fails an abbreviated root linear.approved_sha" fail "is not a full commit"

publication true true
baseline=
request false
expect_publish "publish check fails a request without linear.baseline_sha" fail "linear.baseline_sha '' is not a full commit"

publication true true
baseline=main
request false
expect_publish "publish check fails a symbolic linear.baseline_sha" fail "linear.baseline_sha 'main' is not a full commit"

publication true true
wd=
request false
if (cd "$FIX/wt" && publish_check); then got=pass; else got=fail; fi
if [ "$got" = fail ] && grep -Fq "work_dir '' is not an absolute path" "$FIX/out"; then
  ok "publish check fails an empty work_dir even from inside the candidate worktree"
else
  bad "empty work_dir from the candidate worktree: got $got: $(cat "$FIX/out")"
fi

publication true true
wd=wt
request false
if (cd "$FIX" && publish_check); then got=pass; else got=fail; fi
if [ "$got" = fail ] && grep -Fq "work_dir 'wt' is not an absolute path" "$FIX/out"; then
  ok "publish check fails a relative work_dir"
else
  bad "relative work_dir: got $got: $(cat "$FIX/out")"
fi

publication true true
mkdir "$FIX/wt/sub"
wd=$FIX/wt/sub
request false
expect_publish "publish check fails a work_dir nested inside another worktree" fail "is not the top of worktree"

publication true true
record linear.publish.pr_url https://github.com/example/app/pull/7abc
expect_publish "publish check fails a PR URL with a non-numeric suffix" fail "not a pull request of github.com/example/app"

publication true true
record linear.publish.pr_url https://github.com/example/app/pull/7/files
expect_publish "publish check fails a PR URL with a trailing path" fail "not a pull request of github.com/example/app"

publication true true
printf 'approved_sha: %s\n' "$baseline" >"$FIX/factory-run.md"
expect_publish "publish check fails when the final report omits the approved commit" fail "final report does not cite"

printf '%s passed, %s failed\n' "$passed" "$failed"
[ "$failed" -eq 0 ]
