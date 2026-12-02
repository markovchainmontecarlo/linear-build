If open_pr is {{open_pr}}, create a PR only after push succeeds and sanitized
title/body from final report {{final_report}} pass policy. Use the PR base the
launching publish step names: the request's `linear.base_ref` when set,
otherwise the worktree origin's default branch from
`git symbolic-ref --short refs/remotes/origin/HEAD | sed 's|^origin/||'`.
Inspect existing PRs for the branch and reuse the matching PR when present. Read
back the resulting PR head and base and require them to equal the approved SHA
and that base. Record its URL, base and observed SHA.
