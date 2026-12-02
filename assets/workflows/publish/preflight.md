Validate auth, token scope, remote, branch names, PR base, collision policy,
protected/default targets, sanitized metadata, final report {{final_report}},
push authorization {{push}}, and open_pr authorization {{open_pr}}.

When GitHub returns HTTP 403 with "Upgrade to GitHub Pro or make this repository
public" from a branch protection or ruleset lookup, record that these settings
are unavailable for the repository's plan and continue. Verify that the head
branch differs from the default branch and the PR base is the intended target.

Resolve the exact approved SHA from the final report and cross-check it against
the implementation worktree and review report. When recovering an interrupted
publication, identify any earlier helper or worker that may have started a push
or PR operation. Confirm that operation has settled and read back the remote
branch and existing PR before authorizing another attempt. The outer publisher
supervising this helper may remain active. If an earlier operation's outcome
remains uncertain, record the unresolved operation and withhold authorization.
