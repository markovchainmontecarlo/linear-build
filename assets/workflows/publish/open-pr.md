Gas City makes this step ready when push closes, whatever its outcome. Before
any PR change, read the push step's `gc.outcome`: the closed bead with this
step's `gc.root_bead_id` whose `gc.step_ref` ends in `push`, found with
`gc ready --metadata-field "gc.root_bead_id=<root-id>" --status closed --limit 0 --json`.
Unless it is `pass`, create or update no PR: set `gc.outcome=fail` on this step
and close it with a reason naming the push result. A failed read leaves the
outcome unresolved; read again, and change no PR until a completed read shows
`pass`.

If open_pr is {{open_pr}}, create a PR only after push succeeds and sanitized
title/body from final report {{final_report}} pass policy. Use the PR base the
launching publish step names: the request's `linear.base_ref` when set,
otherwise the worktree origin's default branch from
`git symbolic-ref --short refs/remotes/origin/HEAD | sed 's|^origin/||'`.
Inspect existing PRs for the branch and reuse the matching PR when present. Read
back the resulting PR head and base and require them to equal the approved SHA
and that base. Record its URL, base and observed SHA.
