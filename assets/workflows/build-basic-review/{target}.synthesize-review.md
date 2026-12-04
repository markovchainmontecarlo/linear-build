Synthesize the build-basic starter factory review.

Reconcile the lane reports against one candidate SHA. Carry the reviewed SHA,
concrete defects, and missing evidence into the synthesis. Treat missing or
mismatched SHAs as required evidence findings.

Review runs before publication. Judge the exact candidate's behavior and its
test evidence. No PR exists yet: publish creates it and verifies its URL, base,
state and checks. Do not report a missing PR or PR status as a finding or as
missing evidence, and do not `iterate` on it. When a criterion names PR
delivery, record it in the report as assigned to publish and assess the rest of
the criterion.

Read the acceptance, test evidence, and simplicity review reports. Deduplicate
findings, preserve the source review lane and the request's criterion
identifier for each finding, and classify each item as required fix, missing
evidence, or residual risk. Carry each missing-evidence item to the fix lane as
a check to run, with its command and criterion. When the same round's test
evidence results already establish an acceptance missing-evidence item, carry it
as established by test evidence at SHA `<sha>`: `<command>` → `<result>`, so
the fix lane can record that result where acceptance reads it.

Also read `gc.build.code_review_context_path` from the workflow root bead. When
you carry a finding forward, include the source anchor and implementation
worktree from the context's `## Implementation Worktrees` section. If a finding
cites only a relative filename, resolve that filename relative to the
implementation worktree, never the launcher checkout. Required fixes must be
specific enough for the fix lane to act without guessing which worktree owns the
file.

Contract: `gc.work_dir` is the launcher rig root, not the implementation worktree.

Write one starter review synthesis under the build artifact root. The synthesis
must be short enough for a first-time factory user to scan, but concrete enough
for the fix lane to act without another planning pass.

Close with `gc.outcome=pass`,
`code_review.synthesis_path=<starter review synthesis path>`, and
`code_review.output_path=<starter review synthesis path>`.

Do not invoke provider-native subagents. Synthesis happens in this Gas City
fan-in lane.
