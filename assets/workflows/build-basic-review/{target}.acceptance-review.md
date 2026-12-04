Run the starter factory acceptance review lane.

Record the exact candidate SHA in the lane report. Match Git HEAD to the review
context before assessing it. On mismatch, report an iterate finding. Leave
source and frozen checks untouched.

Review runs before publication. Judge the exact candidate's behavior and its
test evidence. No PR exists yet: publish creates it and verifies its URL, base,
state and checks. Do not report a missing PR or PR status as a finding or as
missing evidence, and do not `iterate` on it. When a criterion names PR
delivery, record it in the report as assigned to publish and assess the rest of
the criterion.

For each acceptance criterion, take its wording from the original request named
in the review context, not from a paraphrase. Name the observation that would
distinguish correct behavior from plausible but incorrect behavior, then audit
whether the cited test's setup and assertions establish that observation. A
test that passes while asserting the wrong expectation proves nothing. Report
product defects separately from missing evidence.

This lane is read-only in the shared worktree. Inspect source, artifacts and
the proof results recorded in the review context: item summaries and the
`## Repair Results` the apply step records there. A repair result recorded for
the candidate SHA under review is evidence for its check; one recorded for
another SHA is not. The test evidence lane runs
concurrently and is the only lane that installs dependencies or runs checks in
the worktree during review, so its results for this round may not exist yet.
Do not install dependencies or run test suites here. Report a criterion that no
recorded result establishes as missing evidence for the repair pass.

Review the implementation against the requirements, acceptance criteria,
implementation plan, decomposition, and task summaries. Focus on correctness:
did the factory build the requested behavior, and did it avoid out-of-scope
changes?

Read the review context first and evaluate the implementation source
anchor/worktree recorded there. The launcher rig root is not the review target
for build-basic; it may still contain the original fixture until publish. Do not
mark acceptance as `iterate` merely because the root checkout is unchanged when
the recorded source anchor/worktree implements the requested behavior and its
recorded proof results pass.

Before inspecting files, read `gc.build.code_review_context_path` from the
workflow root bead and use its `## Implementation Worktrees` section as the
authority for code under review. `gc.work_dir` is the launcher rig root, not
the implementation worktree. Do not inspect or edit the launcher checkout when
deciding whether the implementation passes. Resolve every relative source path
from the review context against the listed implementation worktree, run
`cd "$WORKTREE"`, and verify `pwd -P` equals that worktree before reading
source. If the context is missing a usable implementation worktree, write an
iterate finding against review setup instead of reviewing the launcher
checkout.

Contract: `gc.work_dir` is the launcher rig root, not the implementation worktree.

Write findings under the build artifact root. Required findings must include
the relevant requirement or task reference plus the file, command, or artifact
that proves the issue.

Close with `gc.outcome=pass`,
`code_review.acceptance_verdict=approve|iterate`, and
`code_review.output_path=<acceptance review report path>`.

Use explicit close metadata so the review loop can detect the lane result:

```bash
gc bd update "$CLAIMED_BEAD_ID" \
  --set-metadata 'gc.outcome=pass' \
  --set-metadata 'code_review.acceptance_verdict=approve' \
  --set-metadata 'code_review.output_path=<acceptance review report path>'
gc bd close "$CLAIMED_BEAD_ID" --reason 'Build-basic acceptance review approved.'
```

If you find required fixes, set
`code_review.acceptance_verdict=iterate` instead of `approve` and explain the
smallest required fix in the report and close reason.

Do not set `code_review.verdict` or `code_review.report_path`; synthesis and
fix application own the final review verdict.

Do not invoke provider-native subagents. You are the starter factory acceptance
review lane.
