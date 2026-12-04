#!/usr/bin/env bash
# Provider-free Gas City checks for this pack. Builds a disposable City and Rig,
# resolves the pack through native imports, and drives real workflow graphs with
# `gc convoy control` while scripted handlers stand in for agents. No provider,
# supervisor or network is used.
#
# Usage: LINEAR_BUILD_UPSTREAM=/path/to/gascity bash tests/controller.sh [case...]
# LINEAR_BUILD_UPSTREAM is a pristine upstream `gascity/` directory at the
# supported commit; it is copied, never written. Cases: config s1 s3 s4 s5
# preflight-fail. With no case, every case runs. A missing prerequisite prints
# BLOCKED and exits nonzero. Requires gc 1.5.1, bd, jq, git and python3 (the
# upstream artifact validator).
#
# Scripted outcomes follow each step's metadata and closure contract only; they
# cannot show that a model follows a prompt. Prompt cases assert what each step
# receives; scenario cases assert native graph ordering, gating and check verdicts.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
pack=$(dirname "$here")
PIN=5bf643ca55bd20f080994cc31414ee4596015a0c
ALL_CASES="config s1 s3 s4 s5 preflight-fail"
cases=${*:-$ALL_CASES}

passed=0 failed=0
ok() { printf 'ok      %s\n' "$1"; passed=$((passed + 1)); }
bad() { printf 'FAIL    %s\n' "$1"; failed=$((failed + 1)); }
blocked() { printf 'BLOCKED %s\n' "$1"; exit 2; }

for c in $cases; do
  case " $ALL_CASES " in *" $c "*) ;; *) blocked "unknown case '$c' (cases: $ALL_CASES)" ;; esac
done
for tool in gc bd jq git python3; do
  command -v "$tool" >/dev/null 2>&1 || blocked "$tool is not on PATH"
done
gc version 2>/dev/null | grep -qx '1.5.1' || blocked "gc 1.5.1 required, found '$(gc version 2>&1 | head -1)'"
UPSTREAM=${LINEAR_BUILD_UPSTREAM:-}
[ -n "$UPSTREAM" ] && [ -f "$UPSTREAM/formulas/build-basic.formula.toml" ] ||
  blocked "LINEAR_BUILD_UPSTREAM must name the upstream gascity/ directory at $PIN"
upstream_commit=$(git -C "$UPSTREAM" rev-parse HEAD 2>/dev/null || cat "$UPSTREAM/UPSTREAM_COMMIT" 2>/dev/null)
[ "$upstream_commit" = "$PIN" ] || blocked "LINEAR_BUILD_UPSTREAM is at '$upstream_commit', not $PIN"

D=$(mktemp -d "${TMPDIR:-/tmp}/lbctl.XXXXXX")
D=$(cd "$D" && pwd -P)
teardown() {
  # Stop anything this run started (bd may leave a Dolt server for its stores).
  pkill -f "$D" 2>/dev/null
  sleep 1
  pkill -9 -f "$D" 2>/dev/null
  rm -rf "$D"
}
trap teardown EXIT
export GC_HOME=$D/gchome GC_DOLT=skip BD_NON_INTERACTIVE=1
export GIT_AUTHOR_NAME=fixture GIT_AUTHOR_EMAIL=fixture@example.invalid
export GIT_COMMITTER_NAME=fixture GIT_COMMITTER_EMAIL=fixture@example.invalid
unset GC_SESSION_ID GC_SESSION_NAME GC_ALIAS GC_SESSION_ORIGIN GC_BEAD_ID GC_CITY GC_RIG 2>/dev/null || true
C=$D/city P=$D/project REMOTE=$D/origin.git
mkdir -p "$GC_HOME" "$D/bin" "$D/runs"
SETUP_LOG=$D/setup.log

# --- disposable City (docs/SETUP.md "Filter claims" steps 1-3, 6) ------------
setup_city() {
  gc init --template gascity --default-provider codex --skip-provider-readiness --no-start "$C" </dev/null || return 1
  cp -R "$UPSTREAM" "$C/gascity" && rm -rf "$C/gascity/.git"
  mkdir "$C/linear-build" && tar -C "$pack" --exclude .git -cf - . | tar -C "$C/linear-build" -xf - || return 1
  # Pack copy imports the City-local upstream roles; City imports the City-local upstream.
  sed -i.bak -e 's|^source = "https://github.com/gastownhall/gascity-packs.git//gascity/roles"$|source = "../gascity/roles"|' \
    -e '/^version = "sha:/d' "$C/linear-build/pack.toml" || return 1
  awk -v src="$C/gascity" '
    /^\[imports.gc\]$/ { print; print "source = \"" src "\""; skip = 1; next }
    skip && /^(source|version) = / { next }
    { skip = 0; print }' "$C/pack.toml" >"$C/pack.toml.new" && mv "$C/pack.toml.new" "$C/pack.toml"
  awk '/^\[defaults\]$/ || /^\[defaults\.rig/ { drop = 1; next }
    drop && /^(source|version) = / { next }
    { drop = 0; print }' "$C/city.toml" >"$C/city.toml.new" && mv "$C/city.toml.new" "$C/city.toml"
  git init -q --bare "$REMOTE"
  git init -q -b main "$P" && git -C "$P" commit -q --allow-empty -m baseline &&
    git -C "$P" remote add origin "$REMOTE" && git -C "$P" push -q origin main &&
    git -C "$P" remote set-head origin main || return 1
  (cd "$C" && gc rig add "$P" --name project --include "$C/linear-build") || return 1
  sed -i.bak 's|^\[rigs.imports.linear-build\]$|[rigs.imports.gc]|' "$C/city.toml"
  (cd "$C" && gc import install && gc config show --validate) || return 1
  types="agent,convoy,order,rig,role,session,step,wisp,merge-request,warrant,spec,scope,control"
  for dir in "$C:ci" "$P:pr"; do
    (cd "${dir%:*}" && bd init --prefix "${dir#*:}" --non-interactive --init-if-missing &&
      bd config set types.custom "$types") || return 1
  done
  # Fake gh: PRs live in a JSON file; a PR's head is read live from the bare
  # remote. A PR URL is https://<origin without .git>/pull/<n>, as for GitHub.
  cat >"$D/bin/gh" <<EOF
#!/usr/bin/env bash
state=$D/gh-prs.json; remote=$REMOTE
[ -f "\$state" ] || echo '{}' >"\$state"
case "\$1 \$2" in
  "pr create")
    repo=\$(git remote get-url origin | sed -e 's|\.git\$||')
    shift 2; head= base=
    while [ \$# -gt 0 ]; do case \$1 in --head) head=\$2; shift ;; --base) base=\$2; shift ;; esac; shift; done
    n=\$(jq 'length + 1' "\$state")
    jq --arg h "\$head" --arg b "\$base" --arg u "https://\$repo/pull/\$n" \\
      '.[\$h] = {url: \$u, baseRefName: \$b, state: "OPEN"}' "\$state" >"\$state.new" &&
      mv "\$state.new" "\$state" && jq -r --arg h "\$head" '.[\$h].url' "\$state" ;;
  "pr view")
    pr=\$(jq -c --arg h "\$3" '.[\$h] // empty' "\$state"); [ -n "\$pr" ] || { echo "no pull requests found for branch \"\$3\"" >&2; exit 1; }
    oid=\$(git ls-remote "\$remote" "refs/heads/\$3" | cut -f1)
    printf '%s\n' "\$pr" | jq -c --arg o "\$oid" '. + {headRefOid: \$o}' ;;
  *) echo "fake gh: unsupported: \$*" >&2; exit 1 ;;
esac
EOF
  chmod +x "$D/bin/gh"
}
PATH=$D/bin:$PATH

g() { (cd "$C" && gc --rig project "$@"); }
gbd() { g bd "$@"; }
show() { gbd show "$1" --json 2>/dev/null | jq -c 'if type == "array" then .[0] else . end'; }
meta() { show "$1" | jq -r --arg k "$2" '.metadata[$k] // "" | tostring'; }
allbeads() { gbd list --all --json -n 0 2>/dev/null; }

# --- scripted agents ----------------------------------------------------------
# art <path> <schema> <root> <producer formula> <stage> <attempt> <upstream bead> <note> <section>...
art() {
  local path=$1 schema=$2 root=$3 pformula=$4 stage=$5 attempt=$6 up=$7 note=$8 first=1 s
  shift 8
  {
    printf -- '---\nschema: %s\nworkflow:\n  id: %s\n  formula: build-basic\nmethodology:\n  pack: gascity\n  name: build-basic\n' "$schema" "$root"
    printf 'producer:\n  formula: %s\n  stage: %s\n  attempt: %s\nstatus: approved\n' "$pformula" "$stage" "$attempt"
    printf 'trace:\n  upstream:\n    - path: beads/%s\n      hash: bead:%s\n      ids: [REQ-001]\n  coverage:\n    - id: REQ-001\n      status: covered\n---\n\n# %s\n\n' "$up" "$up" "$stage"
    for s in "$@"; do
      printf '## %s\n\n' "$s"
      if [ "$first" = 1 ]; then
        printf 'Scripted %s. %s\n\n| ID | Status |\n| --- | --- |\n| REQ-001 | covered |\n\n' "$stage" "$note"
        first=0
      else
        printf '%s: greeting.txt contains hello (REQ-001).\n\n' "$s"
      fi
    done
  } >"$path"
}
setm() {
  local id=$1 a=() kv
  shift
  for kv in "$@"; do a+=(--set-metadata "$kv"); done
  gbd update "$id" "${a[@]}" >/dev/null 2>>"$LOG" || log "update $id failed: $*"
}
closeb() {
  setm "$1" "gc.outcome=$2"
  gbd close "$1" --reason "$3" >/dev/null 2>>"$LOG" || log "close $1 failed"
  log "  closed $1 outcome=$2 ($3)"
}
log() { printf '%s\n' "$*" >>"$LOG"; }
rmeta() { meta "$ROOT" "$1"; }
commit_file() { # commit_file <worktree> <file> <content> <message>
  printf '%s\n' "$3" >"$1/$2" && git -C "$1" add "$2" && git -C "$1" commit -qm "$4"
}

h_prepare() {
  setm "$ROOT" "gc.build.requirements_path=$ART/requirements.md" "gc.build.plan_path=$ART/implementation-plan.md" \
    "gc.build.decomposition_path=$ART/decomposition.md" "gc.build.implementation_summary_path=$ART/implementation-summary.md" \
    "gc.build.review_report_path=$ART/review-report.md" "gc.build.final_report_path=$ART/factory-run.md"
  closeb "$1" pass "artifact paths recorded"
}
h_requirements() {
  art "$ART/requirements.md" gc.build.requirements.v1 "$ROOT" build-basic requirements "$2" "$REQ" "" \
    "Problem Statement" W6H "User Stories" "Technical Stories" "Behavior Requirements" "Example Mapping" \
    "Acceptance Criteria" "Out Of Scope" "Open Questions"
  closeb "$1" pass "requirements written"
}
h_plan() {
  art "$ART/implementation-plan.md" gc.build.plan.v1 "$ROOT" build-basic plan "$2" "$REQ" "" \
    Summary "Current System" "Proposed Implementation" Non-Goals Verification
  closeb "$1" pass "plan written"
}
h_plan_review() { setm "$1" "design_review.verdict=approved"; closeb "$1" pass "plan approved"; }
h_decompose() {
  local item conv
  item=$(gbd create "Add greeting.txt ($RUN)" --type task -d "Create greeting.txt containing hello (REQ-001)." \
    --metadata "{\"gc.root_bead_id\":\"$ROOT\"}" --silent 2>>"$LOG")
  if [ -n "${BAD_BINDING:-}" ]; then
    setm "$item" "work_dir=$WT"
  else
    setm "$item" "work_dir=$WT" "linear.baseline_sha=$BASE"
  fi
  conv=$(g convoy create "impl-$RUN" "$item" --json 2>>"$LOG" | jq -r '.convoy.id // .id // .convoy_id // empty')
  setm "$ROOT" "gc.input_convoy_id=$conv" "gc.build.implementation_convoy_id=$conv"
  art "$ART/decomposition.md" gc.build.decomposition.v1 "$ROOT" build-basic decompose "$2" "$REQ" \
    "Implementation convoy $conv; item $item." Summary "Selected Downstream Formulas" "Implementation Convoy" "Work Items"
  closeb "$1" pass "decomposed into $item, convoy $conv"
}
h_admit() { # reads the convoy and every binding back, as admit.md requires
  local conv m fail=
  conv=$(rmeta gc.input_convoy_id)
  for m in $(gc --city "$C" convoy status "$conv" --json 2>>"$LOG" | jq -r '.children[].id'); do
    [ "$(meta "$m" work_dir)" = "$WT" ] && [ "$(meta "$m" linear.baseline_sha)" = "$BASE" ] ||
      fail="member $m binding work_dir='$(meta "$m" work_dir)' linear.baseline_sha='$(meta "$m" linear.baseline_sha)'"
  done
  if [ -z "$fail" ]; then
    setm "$1" "gc.output_json={\"delivery\":[{\"implementation_convoy\":\"$conv\"}]}"
    closeb "$1" pass "admitted convoy $conv"
  else
    closeb "$1" fail "admission failed: $fail"
  fi
}
h_implement_item() {
  local iroot anchor wd head
  iroot=$(meta "$1" gc.root_bead_id); anchor=$(meta "$iroot" gc.drain_member_id); wd=$(meta "$anchor" work_dir)
  printf '%s\n' "$1" >>"$OUT/item-steps"
  [ "$(git -C "$wd" rev-parse HEAD)" != "$BASE" ] || commit_file "$wd" greeting.txt hello "Add greeting.txt (REQ-001)"
  head=$(git -C "$wd" rev-parse HEAD)
  art "$ART/item-$anchor.md" gc.build.implementation-summary.v1 "$iroot" do-work-item implement-item "$2" "$anchor" \
    "Committed $head." Summary "Intended Behavior" "Changed Files" Verification "Remaining Risks"
  setm "$iroot" "gc.implementation.summary_path=$ART/item-$anchor.md"
  gbd close "$anchor" --reason "implemented at $head" >/dev/null 2>>"$LOG"
  closeb "$1" pass "item $anchor implemented at $head"
}
h_summary() {
  art "$ART/implementation-summary.md" gc.build.implementation-summary.v1 "$ROOT" build-basic summarize-implementation "$2" "$REQ" \
    "HEAD $(git -C "$WT" rev-parse HEAD)." Summary "Intended Behavior" "Changed Files" Verification "Remaining Risks"
  closeb "$1" pass "implementation summary written"
}
h_review_setup() {
  printf '# Review context\n\n## Implementation Worktrees\n\n- request %s\n- worktree %s\n- HEAD %s\n' \
    "$REQ" "$WT" "$(git -C "$WT" rev-parse HEAD)" >"$ART/review-context.md"
  setm "$ROOT" "gc.build.code_review_context_path=$ART/review-context.md"
  closeb "$1" pass "review context recorded"
}
# Review rounds: REVIEW_ITERATE_ROUNDS=n makes the first n rounds iterate, each
# repaired by a scripted apply commit.
round_of() { show "$1" | jq -r '(.metadata["gc.step_ref"] // "") | capture("iteration\\.(?<n>[0-9]+)").n // "1"'; }
h_lane() {
  local v=approve
  [ "$(round_of "$1")" -le "${REVIEW_ITERATE_ROUNDS:-0}" ] && v=iterate
  setm "$1" "code_review.$2_verdict=$v" "code_review.output_path=$ART/$2.md"
  closeb "$1" pass "$2 lane $v"
}
h_synth() { setm "$1" "code_review.synthesis_path=$ART/synthesis.md"; closeb "$1" pass "synthesis recorded"; }
h_apply() {
  local n v=done
  n=$(round_of "$1")
  if [ "$n" -le "${REVIEW_ITERATE_ROUNDS:-0}" ]; then
    commit_file "$WT" "repair-$n.txt" "repair $n" "Repair review round $n"
    v=iterate
  fi
  printf '%s %s %s\n' "$n" "$v" "$(git -C "$WT" rev-parse HEAD)" >>"$OUT/apply-rounds"
  setm "$1" "code_review.verdict=$v" "code_review.report_path=$ART/review-summary.md" "code_review.output_path=$ART/review-summary.md"
  closeb "$1" pass "apply round $n verdict $v"
}
h_review_final() {
  art "$ART/review-report.md" gc.build.review.v1 "$ROOT" build-basic-review review "$2" "$REQ" \
    "Approved SHA $(git -C "$WT" rev-parse HEAD)." Verdict Findings Verification
  setm "$ROOT" "gc.build.review_report_path=$ART/review-report.md"
  closeb "$1" pass "review approved"
}
h_finalize() {
  local sha
  sha=$(git -C "$WT" rev-parse HEAD)
  setm "$ROOT" "linear.approved_sha=$sha"
  if [ -n "${NO_FINAL_REPORT:-}" ]; then
    rm -f "$ART/factory-run.md"
  else
    art "$ART/factory-run.md" gc.build.final-report.v1 "$ROOT" build-basic finalize "$2" "$REQ" \
      "Approved SHA $sha." Summary Outcome Artifacts "Remaining Risks"
  fi
  setm "$1" 'gc.output_json={"publish":[{}]}'
  closeb "$1" pass "final report names $sha"
}
# Outer publish: start the native publish helper, drive it, then record the
# readback actually present in the bare remote and fake gh.
h_publish() {
  local sha head out helper pr
  sha=$(rmeta linear.approved_sha)
  if [ -n "${SHA_DRIFT:-}" ] && [ "$(git -C "$WT" rev-parse HEAD)" = "$sha" ]; then
    commit_file "$WT" drift.txt drift "Unapproved extra commit"
  fi
  helper=$(cat "$OUT/helper" 2>/dev/null)
  if [ -z "$helper" ]; then
    out=$(g sling project/gc.run-operator publish --formula --json --var "final_report=$(rmeta gc.build.final_report_path)" \
      --var push=true --var open_pr=true 2>>"$LOG")
    helper=$(printf '%s\n' "$out" | jq -r '.workflow_id // .root_id // empty')
    printf '%s\n' "$helper" >"$OUT/helper"
    log "  started publish helper $helper"
  fi
  pump_roots "$helper" || return 1
  head=$(git -C "$WT" ls-remote origin "refs/heads/$BRANCH" | cut -f1)
  pr=$(gh pr view "$BRANCH" --json url,headRefOid,baseRefName,state 2>>"$LOG")
  setm "$1" "linear.publish.remote_head=$head" \
    "linear.publish.pr_url=$(printf '%s' "$pr" | jq -r '.url // ""')" \
    "linear.publish.pr_head=$(printf '%s' "$pr" | jq -r '.headRefOid // ""')" \
    "linear.publish.pr_base=$(printf '%s' "$pr" | jq -r '.baseRefName // ""')" \
    "linear.publish.pr_state=$(printf '%s' "$pr" | jq -r '.state // ""')" \
    "gc.build_outcome=pass"
  closeb "$1" pass "observed remote_head=$head pr=$pr"
}
h_preflight() {
  if [ -n "${PREFLIGHT_FAIL:-}" ]; then
    closeb "$1" fail "preflight check failed: push authorization"
  else
    closeb "$1" pass "preflight checks passed"
  fi
}
h_push() {
  local sha old
  if [ -n "${PREFLIGHT_FAIL:-}" ]; then closeb "$1" fail "scripted: no push after failed preflight"; return; fi
  sha=$(rmeta linear.approved_sha)
  old=$(git -C "$WT" ls-remote origin "refs/heads/$BRANCH" | cut -f1)
  git -C "$WT" push -q --force-with-lease="refs/heads/$BRANCH:$old" origin "$sha:refs/heads/$BRANCH" 2>>"$LOG"
  closeb "$1" pass "pushed $sha"
}
h_open_pr() {
  if [ -n "${PREFLIGHT_FAIL:-}" ]; then closeb "$1" fail "scripted: no PR after failed preflight"; return; fi
  (cd "$WT" && gh pr create --head "$BRANCH" --base main >>"$LOG" 2>&1)
  closeb "$1" pass "opened PR"
}

agent_step() {
  local id=$1 b sid at
  b=$(show "$id")
  at=$(jq -r '.metadata["gc.attempt"] // "1"' <<<"$b")
  sid=$(jq -r '(.metadata["gc.step_ref"] // .metadata["gc.step_id"] // "") | sub("\\.iteration\\.[0-9]+$"; "")' <<<"$b")
  log "agent $id step=$sid attempt=$at"
  gbd update "$id" --status in_progress >/dev/null 2>&1
  case "$sid" in
    *prepare) h_prepare "$id" ;;
    *requirements) h_requirements "$id" "$at" ;;
    *.plan | plan) h_plan "$id" "$at" ;;
    *plan-review) h_plan_review "$id" ;;
    *decompose) h_decompose "$id" "$at" ;;
    *admit) h_admit "$id" ;;
    *implement-item) h_implement_item "$id" "$at" ;;
    *summarize-implementation) h_summary "$id" "$at" ;;
    *setup-build-basic-review) h_review_setup "$id" ;;
    *acceptance-review) h_lane "$id" acceptance ;;
    *test-evidence-review) h_lane "$id" test_evidence ;;
    *simplicity-review) h_lane "$id" simplicity ;;
    *synthesize-review) h_synth "$id" ;;
    *apply-review-findings) h_apply "$id" ;;
    *build-basic-review-loop) closeb "$id" pass "review loop body recorded" ;;
    *.review | review) h_review_final "$id" "$at" ;;
    *finalize) h_finalize "$id" "$at" ;;
    *preflight) h_preflight "$id" ;;
    *push) h_push "$id" ;;
    *open-pr) h_open_pr "$id" ;;
    *publish) h_publish "$id" ;;
    *) log "UNKNOWN agent step $id sid=$sid"; return 1 ;;
  esac
}

# pump_roots <root...>: advance the graphs under these roots (and the drain item
# roots of this run) until every root closes or nothing is ready. Each pass
# logs the ready set it observed to $OUT/ready.log.
PASS=0
pump_roots() {
  local roots=("$@") i rjson ready id route open r
  for ((i = 1; i <= 300; i++)); do
    PASS=$((PASS + 1))
    open=0
    for r in "${roots[@]}"; do [ "$(show "$r" | jq -r .status)" = closed ] || open=1; done
    [ "$open" = 1 ] || return 0
    rjson=$(allbeads | jq -c --argjson rs "$(printf '%s\n' "${roots[@]}" | jq -R . | jq -sc .)" --arg a "$ART" \
      '$rs + [.[] | select(.metadata["gc.kind"] == "workflow" and (.metadata["gc.drain_control_id"] // "") != ""
        and .metadata["gc.var.artifact_root"] == $a) | .id]')
    ready=$(gbd ready --json -n 0 2>/dev/null | jq -r --argjson rs "$rjson" \
      '.[] | select((.metadata["gc.root_bead_id"] // "") as $x | $rs | index($x)) | select((.metadata["gc.routed_to"] // "") != "")
        | [.id, .metadata["gc.routed_to"], (.metadata["gc.step_ref"] // .metadata["gc.step_id"] // "")] | @tsv')
    if [ -z "$ready" ]; then log "STALL under ${roots[*]}"; return 1; fi
    printf '%s\n' "$ready" | awk -F'\t' -v p="$PASS" '{ print p "\t" $3 }' >>"$OUT/ready.log"
    while IFS=$'\t' read -r id route _; do
      if [[ $route == */core.control-dispatcher ]]; then
        log "control $id"
        g convoy control "$id" >>"$LOG" 2>&1
      else
        agent_step "$id" || return 1
      fi
    done <<<"$ready"
  done
  log "pump limit reached"
  return 1
}

# launch <run>: request bead, worktree on its own branch (already on the remote
# at the baseline), artifact root, then the documented gc sling and root binding.
launch() {
  RUN=$1 OUT=$D/runs/$1 WT=$D/wt-$1 ART=$D/runs/$1/artifacts BRANCH=gc/$1
  LOG=$OUT/pump.log
  mkdir -p "$ART"
  BASE=$(git -C "$P" rev-parse main)
  git -C "$P" worktree add -q -b "$BRANCH" "$WT" main && git -C "$WT" push -q origin "$BRANCH" || return 1
  REQ=$(gbd create "Fixture request ($RUN): add a greeting file" --type task \
    -d "Add greeting.txt containing hello to the repository root." \
    --acceptance "AC-1: greeting.txt exists at the repository root and contains hello." \
    --metadata "{\"work_dir\":\"$WT\",\"linear.baseline_sha\":\"$BASE\"}" --silent 2>>"$LOG") || return 1
  g sling project/gc.run-operator "$REQ" --on build-basic --json \
    --var "artifact_root=$ART" --var interaction_mode=headless --var drain_policy=same-session \
    --var review_mode=agent --var max_iterations=10 --var push=true --var open_pr=true >"$OUT/sling.json" 2>>"$LOG" || return 1
  ROOT=$(jq -er 'select(.ok == true) | .workflow_id' "$OUT/sling.json") || return 1
  gbd update "$ROOT" --set-metadata "gc.work_dir=$P" >/dev/null 2>>"$LOG"
}
run_scenario() {
  launch "$1" || { bad "$1: launch failed: $(tail -3 "$D/runs/$1/pump.log" 2>/dev/null)"; return 1; }
  pump_roots "$ROOT" || log "pump stopped before the root closed"
  run_beads >"$OUT/beads.json"
}

# Beads of the current run: the root, its descendants, the drain item roots and
# the publish helper.
run_beads() {
  allbeads | jq -c --arg r "$ROOT" --arg a "$ART" --arg h "$(cat "$OUT/helper" 2>/dev/null)" '
    ([.[] | select(.metadata["gc.var.artifact_root"] == $a and .metadata["gc.kind"] == "workflow") | .id] + [$r, $h]) as $roots
    | [.[] | select(.id == $r or .id == $h or ((.metadata["gc.root_bead_id"] // "") as $x | $roots | index($x)))]'
}
# count_refs <regex>: run beads whose step ref matches.
count_refs() { jq --arg re "$1" '[.[] | select((.metadata["gc.step_ref"] // .metadata["gc.step_id"] // "") | test($re))] | length' "$OUT/beads.json"; }
root_outcome() { jq -r --arg r "$ROOT" '.[] | select(.id == $r) | "\(.status)/\(.metadata["gc.outcome"] // "")"' "$OUT/beads.json"; }
remote_head() { git ls-remote "$REMOTE" "refs/heads/$1" | cut -f1; }

# expect_text <name> <file> [+phrase | -phrase]...: whitespace-normalized text
# must contain every +phrase and no -phrase.
expect_text() {
  local name=$1 text p miss=
  text=$(tr -s ' \n\t' '   ' <"$2")
  shift 2
  for p in "$@"; do
    case $p in
      +*) [[ $text == *"${p#+}"* ]] || miss="$miss; lacks '${p#+}'" ;;
      -*) [[ $text != *"${p#-}"* ]] || miss="$miss; contains '${p#-}'" ;;
    esac
  done
  if [ -z "$miss" ]; then ok "$name"; else bad "$name${miss}"; fi
}
# resolve_desc <description>: what a session receives, the inline text or the
# prompt file Gas City names when a description_file is too large to inline.
resolve_desc() {
  local file
  file=$(printf '%s\n' "$1" | sed -n 's/^- Resolved prompt file: `\(.*\)`$/\1/p' | head -1)
  if [ -n "$file" ]; then cat "$file"; else printf '%s\n' "$1"; fi
}
# step_text <formula json> <step id suffix>: the text a session receives for the step.
step_text() { resolve_desc "$(jq -r --arg s "$2" '[.steps[] | select(.id | endswith($s))][0].description // ""' "$1")"; }
received() { resolve_desc "$(show "$1" | jq -r '.description // ""')"; }

# --- cases ----------------------------------------------------------------------
case_config() {
  local f j paths p want t=$D/text
  for f in build-basic build-basic-delivery build-basic-publish build-basic-review do-work-item publish; do
    j=$D/formula-$f.json
    if ! (cd "$C" && gc formula show "$f" --rig project --json --var drain_policy=same-session) >"$j" 2>>"$SETUP_LOG"; then
      bad "config: $f does not resolve"; continue
    fi
    paths=$(jq -r '.. | strings' "$j" | grep -oE '"?path"?\\?":\\?"[^"\\]*checks/[A-Za-z0-9_.-]+\.sh' | sed 's/.*"//' | sort -u)
    want=
    for p in $paths; do
      case $p in /*) [ -x "$p" ] || want="$want missing:$p" ;; *) want="$want relative:$p" ;; esac
    done
    if [ "$f" != publish ] && [ -z "$paths" ]; then want=" no check paths"; fi
    if [ -z "$want" ]; then ok "config: $f resolves with absolute existing check paths"; else bad "config: $f:$want"; fi
  done
  grep -q "$C/linear-build/assets/scripts/checks/plan-review-approved.sh" "$D/formula-build-basic.json" &&
    grep -q "$C/linear-build/assets/scripts/checks/publication-delivered.sh" "$D/formula-build-basic-publish.json" &&
    ok "config: plan-review and publication checks resolve to this pack" ||
    bad "config: pack checks do not resolve to this pack"

  step_text "$D/formula-build-basic.json" .requirements >"$t"
  expect_text "config: requirements keep the request's criteria in its words" "$t" \
    "+in the request's own words" "+the request governs" "-make the acceptance criteria specific enough for plan review"
  step_text "$D/formula-build-basic.json" .plan-review >"$t"
  expect_text "config: plan review leaves acceptance and delivery to their stages" "$t" \
    "+push and PR delivery belong to publish" "+Do not require plan tasks for them"
  step_text "$D/formula-build-basic.json" .decompose >"$t"
  expect_text "config: decomposition creates no acceptance, push or PR items" "$t" \
    "+Create no item whose only purpose is whole-assignment acceptance, pushing or opening a PR"
  step_text "$D/formula-build-basic-delivery.json" .implement-same-session >"$t"
  if [ "$(tr -s ' \n\t' '   ' <"$t" | sed 's/ *$//')" = \
    "$(tr -s ' \n\t' '   ' <"$C/gascity/assets/workflows/build-basic/implement-same-session.md" | sed 's/ *$//')" ]; then
    ok "config: the drain step resolves the upstream prompt, with no per-item instructions"
  else
    bad "config: drain step description differs from upstream: $(head -c 300 "$t")"
  fi

  j=$D/formula-build-basic-review.json
  step_text "$j" .setup-build-basic-review >"$t"
  expect_text "config: review setup indexes sources instead of inlining them" "$t" \
    "+indexes the review sources instead of copying them" "+original request bead" "-excerpt" "-cat \"\$REQUIREMENTS_PATH\""
  step_text "$j" .acceptance-review >"$t"
  expect_text "config: acceptance lane is read-only and audits against the request" "$t" \
    "+Do not install dependencies or run test suites here" "+take its wording from the original request" \
    "+A repair result recorded for the candidate SHA under review is evidence" \
    "-Run the required checks" "-proof commands pass"
  step_text "$j" .test-evidence-review >"$t"
  expect_text "config: test-evidence lane alone runs checks and rejects rewritten expectations" "$t" \
    "+This lane alone installs dependencies and runs checks in the shared worktree" \
    "+A test whose expected value was changed to match the product"
  step_text "$j" .simplicity-review >"$t"
  expect_text "config: simplicity lane is read-only" "$t" "+run no dependency installs, builds or tests" \
    "-before running any command"
  step_text "$j" .synthesize-review >"$t"
  expect_text "config: synthesis carries missing evidence as checks to run" "$t" "+as a check to run" \
    "+criterion identifier" "+carry it as established by test evidence at SHA" "-Drop an acceptance missing-evidence item"
  step_text "$j" .apply-review-findings >"$t"
  expect_text "config: repair runs missing checks and keeps correct expectations" "$t" \
    "+run each missing check" "+The product is not the authority for its own tests" \
    "+Record every check this pass runs in the review context, whether or not it" \
    "+without rerunning it when its SHA matches the current HEAD; otherwise run the check" \
    "+After running or recording a check, or making a commit, use \`iterate\`"

  j=$D/formula-publish.json
  step_text "$j" publish.preflight >"$t"
  expect_text "config: preflight fails closed and has no withholding" "$t" "+set \`gc.outcome=fail\`" \
    "+never close a failed preflight with \`gc.outcome=pass\`" "-withhold"
  step_text "$j" publish.push >"$t"
  expect_text "config: push reads the preflight outcome before any remote change" "$t" \
    "+preflight step's \`gc.outcome\`"
  step_text "$j" publish.open-pr >"$t"
  expect_text "config: open-pr reads the push outcome before any PR change" "$t" "+push step's \`gc.outcome\`"
  step_text "$D/formula-build-basic-publish.json" .publish >"$t"
  expect_text "config: outer publish observes before starting a helper" "$t" "+linear.publish.helper_id" \
    "+start no helper" "+it is not evidence that no helper or delivery exists" \
    "+Every authorized delivery condition defined below is already satisfied" \
    "-The remote branch and PR already hold the approved commit"
}

case_s1() {
  local item drain t j a1 l2 rounds
  REVIEW_ITERATE_ROUNDS=1 run_scenario s1 || return
  t=$OUT/text
  # Delivery boundary: what the drain-instantiated item step and the drain step receive.
  item=$(head -1 "$OUT/item-steps" 2>/dev/null)
  if [ -z "$item" ]; then
    bad "s1: no drain-instantiated implement-item step was reached"
  else
    received "$item" >"$t"
    expect_text "s1: the drain-instantiated item step receives the pack item prompt" "$t" \
      "+Commit the item's verified changes locally in the bound worktree" "+Push nothing and open no PR" \
      "+the item root's \`gc.drain_member_id\` is the work item" "+the request governs" "+## Remaining Risks"
  fi
  drain=$(jq -r '[.[] | select(.metadata["gc.kind"] == "drain")][0].id // ""' "$OUT/beads.json")
  received "$drain" >"$t"
  expect_text "s1: the drain step bead carries no per-item instructions" "$t" \
    "+Use the built-in Gas City shared-session implementation drain." "-push nothing" "-Commit each item" \
    "-linear.baseline_sha"
  [ "$(jq -r --arg d "$drain" '.[] | select(.id == $d) | .metadata["gc.routed_to"]' "$OUT/beads.json")" = project/core.control-dispatcher ] &&
    ok "s1: the drain step is dispatched by the controller, not an implementing session" ||
    bad "s1: drain step $drain is not routed to the control dispatcher"

  # Review repair: after round 1's apply commits and records iterate, the native
  # loop instantiates round 2's lanes and synthesis, and closes only after round 2.
  j=$OUT/beads.json
  a1=$(jq -r '[.[] | select((.metadata["gc.step_ref"] // "") | test("review-loop\\.iteration\\.1\\..*apply-review-findings$"))
    | .closed_at // ""] | max // ""' "$j")
  l2=$(jq -r '[.[] | select((.metadata["gc.step_ref"] // "") | test("review-loop\\.iteration\\.2\\..*(acceptance-review|test-evidence-review|simplicity-review|synthesize-review)$"))
    | .created_at] | sort | .[0] // ""' "$j")
  rounds=$(count_refs 'review-loop\.iteration\.2\..*(acceptance-review|test-evidence-review|simplicity-review|synthesize-review)$')
  if [ -n "$a1" ] && [ -n "$l2" ] && [[ ! $l2 < $a1 ]] && [ "$rounds" -ge 4 ]; then
    ok "s1: a repair commit with iterate makes the native loop instantiate a new lane and synthesis round"
  else
    bad "s1: review round 2 not instantiated after round-1 apply (apply closed '$a1', round-2 created '$l2', round-2 beads $rounds)"
  fi
  [ "$(count_refs 'review-loop\.iteration\.3\.')" -eq 0 ] &&
    jq -e '[.[] | select((.metadata["gc.step_ref"] // "") | test("build-basic-review-loop$")) | select(.status == "closed" and .metadata["gc.outcome"] == "pass")] | length > 0' "$j" >/dev/null &&
    ok "s1: the review loop passes after the round that records done, with no further round" ||
    bad "s1: review loop did not settle after round 2"

  # Publication: native helper ordering, then the check verdict on actual readback.
  local pre push pr
  pre=$(awk -F'\t' '$2 == "publish.preflight" { print $1; exit }' "$OUT/ready.log")
  push=$(awk -F'\t' '$2 == "publish.push" { print $1; exit }' "$OUT/ready.log")
  pr=$(awk -F'\t' '$2 == "publish.open-pr" { print $1; exit }' "$OUT/ready.log")
  if [ -n "$pre" ] && [ -n "$push" ] && [ -n "$pr" ] && [ "$pre" -lt "$push" ] && [ "$push" -lt "$pr" ]; then
    ok "s1: push becomes ready only after preflight closes, and open-pr only after push"
  else
    bad "s1: helper readiness order preflight=$pre push=$push open-pr=$pr"
  fi
  local approved recorded
  approved=$(meta "$ROOT" linear.approved_sha)
  recorded=$(jq -r '[.[] | select((.metadata["gc.step_ref"] // "") | test("finalization\\.item\\.1\\.publish(\\.iteration\\.[0-9]+)?$"))
    | .metadata["linear.publish.remote_head"] // empty] | last // ""' "$j")
  if [ "$(root_outcome)" = closed/pass ] && [ "$recorded" = "$(remote_head "$BRANCH")" ] &&
    [ "$(gh pr view "$BRANCH" --json headRefOid | jq -r .headRefOid)" = "$approved" ]; then
    ok "s1: the publication check passes readback that matches the bare remote and PR state"
  else
    bad "s1: root $(root_outcome); recorded remote_head '$recorded', remote '$(remote_head "$BRANCH")', approved '$approved'"
  fi
}

case_s3() {
  BAD_BINDING=1 run_scenario s3 || return
  if [ "$(count_refs 'build-basic-delivery|implement-item')" -eq 0 ] && [ "$(git -C "$WT" rev-parse HEAD)" = "$BASE" ] &&
    [ "$(remote_head "$BRANCH")" = "$BASE" ] && [ "$(root_outcome)" != closed/pass ]; then
    ok "s3: failed admission creates no delivery work and changes nothing"
  else
    bad "s3: root $(root_outcome); delivery beads $(count_refs 'build-basic-delivery|implement-item'); remote $(remote_head "$BRANCH")"
  fi
}

case_s4() {
  NO_FINAL_REPORT=1 run_scenario s4 || return
  if [ "$(count_refs 'build-basic-publish|publish\.')" -eq 0 ] && [ "$(remote_head "$BRANCH")" = "$BASE" ] &&
    [ "$(root_outcome)" != closed/pass ]; then
    ok "s4: failed finalization creates no publish step and no remote change"
  else
    bad "s4: root $(root_outcome); publish beads $(count_refs 'build-basic-publish|publish\.'); remote $(remote_head "$BRANCH")"
  fi
}

case_s5() {
  SHA_DRIFT=1 run_scenario s5 || return
  if [ "$(root_outcome)" != closed/pass ] && grep -q 'differs from approved' "$OUT/beads.json"; then
    ok "s5: the publication check rejects a worktree HEAD beyond the approved commit"
  else
    bad "s5: root $(root_outcome); no 'differs from approved' rejection recorded"
  fi
}

# A failed preflight in the native publish helper: observe whether push and
# open-pr become ready. Scripted push and open-pr make no remote change.
case_preflight_fail() {
  RUN=preflight-fail OUT=$D/runs/preflight-fail WT=$D/wt-preflight-fail ART=$OUT/artifacts BRANCH=gc/preflight-fail
  LOG=$OUT/pump.log
  mkdir -p "$ART"
  BASE=$(git -C "$P" rev-parse main)
  git -C "$P" worktree add -q -b "$BRANCH" "$WT" main && git -C "$WT" push -q origin "$BRANCH" &&
    commit_file "$WT" greeting.txt hello "Add greeting.txt" || { bad "preflight-fail: setup failed"; return; }
  printf 'approved_sha: %s\n' "$(git -C "$WT" rev-parse HEAD)" >"$ART/factory-run.md"
  ROOT=$(g sling project/gc.run-operator publish --formula --json --var "final_report=$ART/factory-run.md" \
    --var push=true --var open_pr=true 2>>"$LOG" | jq -r '.workflow_id // .root_id // empty')
  [ -n "$ROOT" ] || { bad "preflight-fail: publish helper did not start: $(tail -3 "$LOG")"; return; }
  setm "$ROOT" "linear.approved_sha=$(git -C "$WT" rev-parse HEAD)"
  PREFLIGHT_FAIL=1 pump_roots "$ROOT" || log "pump stopped before the helper closed"
  # Gas City 1.5.1 releases push after a failed preflight, so push.md and
  # open-pr.md carry the outcome check (asserted by the config case). If this
  # starts failing, the native graph stops them and those prompt checks can go.
  if grep -qE $'\tpublish\\.push$' "$OUT/ready.log" && grep -qE $'\tpublish\\.open-pr$' "$OUT/ready.log"; then
    ok "preflight-fail: the native graph makes push and open-pr ready after a failed preflight"
  else
    bad "preflight-fail: push or open-pr never became ready after a failed preflight: $(cut -f2 "$OUT/ready.log" | tr '\n' ' ')"
  fi
  [ "$(remote_head "$BRANCH")" = "$BASE" ] && ok "preflight-fail: the remote branch is unchanged" ||
    bad "preflight-fail: remote branch moved to $(remote_head "$BRANCH")"
}

echo "setting up disposable City in $D"
setup_city >"$SETUP_LOG" 2>&1 || { tail -20 "$SETUP_LOG"; blocked "disposable City setup failed (log above)"; }

for c in $cases; do
  "case_${c//-/_}"
done

printf '%s passed, %s failed\n' "$passed" "$failed"
[ "$failed" -eq 0 ]
