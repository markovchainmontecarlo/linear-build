Use the built-in Gas City publish flow.

This step exists only after finalize passed: the finalization scope creates it.
The original request bead is the single member of the launch convoy recorded on
the workflow root as `gc.var.convoy_id`. Its PR base is `linear.base_ref` when
set, otherwise the default branch of the worktree's origin:
`git -C <work_dir> symbolic-ref --short refs/remotes/origin/HEAD | sed 's|^origin/||'`.

For authorized publication, verify that the final report, review approval, and
clean implementation worktree identify the same approved commit. The built-in
publish helper's push and PR steps own the remote changes; this step observes
their results and starts at most one helper that can still deliver. Check
retries run this step again in a new session, so observe before acting:

1. Read the helper workflow ID recorded on the workflow root as
   `linear.publish.helper_id`, the remote branch and the PR for the branch.
   When no ID is recorded, or an earlier start returned no receipt or an
   uncertain result, look for an existing publish helper started for this root
   by its vars or parent. A failed read or lookup leaves the state unresolved;
   it is not evidence that no helper or delivery exists.
2. A helper that is still active: wait for it to settle, then continue from
   step 1.
3. Every authorized delivery condition defined below is already satisfied:
   record that readback and start no helper.
4. Any read in step 1 failed: record what remains unresolved in this step's
   notes and close reason, and start no helper.
5. Otherwise, when no helper exists or the only helper settled without
   delivering, start one helper with the PR base above, record its workflow ID
   on the workflow root as `linear.publish.helper_id` before waiting, and wait
   for it to settle.

The pack-owned `publication-delivered.sh` check owns the delivery criteria. It
runs in Gas City's gate sandbox without remote credentials, so it compares the
readback you record on this step bead with the approved commit, the PR base and
the worktree's origin repository. After the helper settles, read the remote
back yourself and record what you observed:

```bash
gc bd update "$CLAIMED_BEAD_ID" \
  --set-metadata "linear.publish.remote_head=$(git -C <work_dir> ls-remote origin refs/heads/<branch> | cut -f1)" \
  --set-metadata 'linear.publish.pr_url=<url>' \
  --set-metadata 'linear.publish.pr_head=<headRefOid>' \
  --set-metadata 'linear.publish.pr_base=<baseRefName>' \
  --set-metadata 'linear.publish.pr_state=<state>' \
  --set-metadata 'linear.publish.required_checks=<pass or fail>'
```

Record `remote_head` when push is authorized and the PR keys when open_pr is
authorized; read them with `gh pr view <branch> --json url,headRefOid,baseRefName,state`.
Record `required_checks` only when the request sets `linear.required_checks=true`,
after `gh pr checks <branch> --required --watch --fail-fast` settles, so pending
checks are waited for rather than read as failed. Record observed values, never
expected ones, and name them in the close reason. Report delivery as unresolved
if required readback is unavailable or mismatched.

Record `gc.build_outcome` from the final report's status: `pass` for a passing
report, `blocked` for `status: blocked`. A blocked report is still published as
authorized. Name each requirement it leaves unresolved, with its open decision
bead, in the PR body when a PR is opened and in this step's close reason.

`gc.outcome` is the workflow step outcome, not the publish mode. Never set
`gc.outcome=noop`. A disabled publish is a successful publish step that keeps
the build outcome. A finalized build-basic result can be an approved worktree
that never mutated the launcher rig root; that is not a publish failure:

```bash
gc bd update "$CLAIMED_BEAD_ID" \
  --set-metadata 'gc.outcome=pass' \
  --set-metadata 'gc.publish_outcome=noop' \
  --set-metadata 'gc.publish_mode=disabled' \
  --set-metadata 'gc.build_outcome=<pass or blocked, from the final report status>' \
  --set-metadata 'gc.final_report=<final report path>' \
  --set-metadata 'gc.artifact_root=<artifact root>'
gc bd close "$CLAIMED_BEAD_ID" --reason 'Publishing disabled; build-basic result <pass or blocked; unresolved requirements and decision beads>.'
```

Close only after the push, PR creation, or no-op publish result is recorded.
