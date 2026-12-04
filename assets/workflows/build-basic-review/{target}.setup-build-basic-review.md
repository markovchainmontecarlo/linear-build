Prepare the build-basic starter factory review.

Record the original request ID and exact clean implementation HEAD with the
source anchors and worktree. Verify the root metadata resolves to the readable
context before closing successfully. Read the request ID from the single member
of the launch convoy on `gc.var.convoy_id`. If an input is missing or its
identity does not match, record which identity is missing or mismatched and the
next available action in the review context and the step bead's notes.

Write one review context file under the build artifact root that indexes the
review sources instead of copying them. List each by absolute path or bead ID:
the original request bead, the requirements artifact, implementation plan,
decomposition artifact, implementation summary, each item summary, the exact
candidate SHA, and every proof command with its recorded result and where that
result is recorded. Reviewers and the repair pass read the sources they need in
full from this index; the request's own wording is the authority for its
acceptance criteria. Record the context path on the workflow root as
`gc.build.code_review_context_path`.

The implementation source of truth is the closed source anchor/worktree recorded
by the implementation summary and task evidence. Include the source anchor id,
its `work_dir`, changed files, commit id, and proof commands in the context. The
launcher rig root may remain unchanged until an explicit publish step; do not
present an unchanged root checkout as a review failure when the source
anchor/worktree contains the verified implementation.

The review context must anchor every relative source path to the real
implementation worktree, not the launcher checkout. Read the launcher rig root
from the workflow root bead's `gc.work_dir`; this path is only the factory
launcher root and is not the code under review. Resolve implementation source
anchors from the implementation summary `trace.upstream` entries whose paths are
`beads/<source-anchor-id>`. For each source anchor, run
`gc bd show "<source-anchor-id>" --json`, handle both an object and a one-element
list, and read `metadata.work_dir`. Verify every `work_dir` is an absolute
existing git worktree and is different from the launcher root. If metadata is
missing but `<launcher-root>/worktrees/<source-anchor-id>` exists and is a git
worktree, record that recovered worktree and include a setup warning in the
context. If no implementation worktree can be resolved, close this setup bead
with `gc.outcome=fail` and record the missing source-anchor/worktree evidence.

The context body must include an `## Implementation Worktrees` section before
the source index. For each source anchor include:

- source anchor id
- absolute implementation worktree path
- launcher root path for contrast
- changed files and proof commands from the item or aggregate implementation
  summary

Verify that every indexed path exists and every indexed bead reads back before
closing.

This starter factory intentionally uses only three review lanes so new users can
see fanout/fanin without a large reviewer roster.

Do not invoke provider-native subagents. Gas City graph lanes are the
delegation mechanism.

Close this setup bead with `gc.outcome=pass` only after the review context path
is recorded.
