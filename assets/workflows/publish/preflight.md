Validate auth, token scope, remote, branch names, PR base, collision policy,
protected/default targets, sanitized metadata, final report {{final_report}},
push authorization {{push}}, and open_pr authorization {{open_pr}}.

When GitHub returns HTTP 403 with "Upgrade to GitHub Pro or make this repository
public" from a branch protection or ruleset lookup, record that these settings
are unavailable for the repository's plan and continue. Verify that the head
branch differs from the default branch and the PR base is the intended target.

Resolve the exact approved SHA from the final report and cross-check it against
the implementation worktree and review report.

When every check passes, close with `gc.outcome=pass`. When any check fails,
set `gc.outcome=fail` on this step and close with a reason that names the failed
check; never close a failed preflight with `gc.outcome=pass`.
