Apply build-basic starter review findings.

Use `done` only when all three current lanes approve the exact clean HEAD.
If source changes are required, repair and verify them inside the bound worktree,
commit them, and record the new SHA.
Observe Git state and retained effects before repeating an interrupted repair.

Use implementation target {{implementation_target}} for any code changes. Read
the starter review synthesis. If all three review lanes approve, write a no-op
review summary. This step runs after every review lane has closed, so it owns
execution in the shared worktree: run each missing check the synthesis carries
that test evidence has not already established for HEAD.
If required fixes or missing evidence remain, make the smallest focused changes,
run the relevant proof commands, and write the review-fix summary, with each
command and observed result, under the build artifact root.

Record every check this pass runs in the review context, whether or not it
committed. Set the candidate SHA the context names to the current clean HEAD,
and under `## Repair Results` list that SHA with each command and its observed
result. For an item the synthesis carries as established by test evidence, record
that SHA, command and result under `## Repair Results` without rerunning it when
its SHA matches the current HEAD; otherwise run the check. The review lanes read
only the context, so a result recorded only in the review-fix summary does not
reach them. After running or recording a check, or making a
commit, use `iterate` so the loop reviews the current candidate with these
results.

Before changing any test expectation, read the criterion it covers in the
original request named in the review context. The product is not the authority
for its own tests: when a correct test fails, fix the product, and change an
expectation only when the request or a governing artifact shows the expectation
is wrong.

Apply fixes to the implementation source anchor/worktree named in the review
context, not to the launcher rig root. An unchanged root checkout is not itself
a required fix for build-basic; publish owns propagation beyond the source
anchor. If the only reported issue is "implementation exists in the worktree but
not the root checkout" and the source anchor/worktree passes the requirements,
record a no-op fix summary and set `code_review.verdict=done`, provided all
current lane approvals match HEAD.

Before editing or running proof commands, read `gc.build.code_review_context_path`
from the workflow root bead and use its `## Implementation Worktrees` section as
the authority for writable code. `gc.work_dir` is the launcher rig root, not the
implementation worktree. Do not inspect or edit the launcher checkout. Select
the implementation worktree for each finding from the source anchor/worktree
recorded in the review context, run `cd "$WORKTREE"`, and verify `pwd -P` equals
that worktree before making changes. Resolve all relative paths in synthesis
findings against the selected worktree. If a required fix cannot be tied to an
implementation worktree, write an iterate summary explaining the missing
worktree evidence and do not patch the launcher root. If multiple worktrees are
listed and a finding is ambiguous, leave it as iterate until the owning worktree
is explicit.

Contract: `gc.work_dir` is the launcher rig root, not the implementation worktree.

Set `code_review.verdict=done` only when acceptance, test evidence, and
simplicity all approve after this pass. Set `code_review.verdict=iterate` when
required fixes remain or this pass ran or recorded a check or made a commit.

Always close with `gc.outcome=pass`,
`code_review.verdict=done|iterate`,
`code_review.report_path=<starter review summary path>`, and
`code_review.output_path=<starter review summary path>`.

Use the exact claimed bead id when updating metadata. Do not pass freeform notes
or additional positional arguments to `gc bd update`; unquoted words can resolve to
unrelated beads. Use this command shape:

```bash
gc bd update "$CLAIMED_BEAD_ID" \
  --set-metadata 'gc.outcome=pass' \
  --set-metadata 'code_review.verdict=done' \
  --set-metadata 'code_review.report_path=<starter review summary path>' \
  --set-metadata 'code_review.output_path=<starter review summary path>'
gc bd close "$CLAIMED_BEAD_ID" --reason 'Build-basic starter review approved.'
```

Do not invoke provider-native subagents. This starter factory graph lane is the
fix delegation mechanism.
