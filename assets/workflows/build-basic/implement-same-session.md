Use the built-in Gas City shared-session implementation drain.

Drain the approved decomposition in one shared worktree with the inherited
artifact root, context path, implementation target, and iteration limit. Commit
each item's verified changes locally in the bound worktree. The inherited push
and open PR flags authorize only the outer build-basic publish step after
approval; push nothing and open no PR here. Store the implementation summary
path and outcome on the workflow root bead.

Close this step only after implementation reports a clean result or an explicit
failure artifact. A clean result requires a clean worktree whose HEAD differs
from the request's `linear.baseline_sha`; record that HEAD on this step. If the
worktree is dirty or HEAD still equals the baseline, report the implementation
as incomplete with the observed state instead of a clean result.
