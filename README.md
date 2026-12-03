# Linear Build

Linear Build is a Gas City pack for taking a software request through planning,
ordered implementation, review, repair and optional PR delivery. It extends the
upstream `build-basic` workflow with checks and workarounds for demonstrated problems.

Supported setup: **Gas City 1.5.1** and the upstream `gascity` pack at
[5bf643c](https://github.com/gastownhall/gascity-packs/commit/5bf643ca55bd20f080994cc31414ee4596015a0c)
(registry release 0.1.7). The host needs `sh`, `jq` and `git`.

Follow [Setup](docs/SETUP.md) to install the pack and its operator workarounds.

## How it works

A **City** hosts Gas City's orchestration. A **Rig** binds a repository to its agents.
A **bead** is a stored work record. Formulas connect beads into a workflow.
An **expanded workflow root** is a container whose executable child steps already exist.

The recommended headless setup runs implementation serially in one prepared worktree.
Independent review lanes can run in parallel.

| Stage | What Linear Build requires |
| --- | --- |
| Preparation | Requirements, a plan, explicit plan-review approval, ordered task decomposition, and a readback of worktree and task bindings. A failed preparation creates no implementation work. |
| Implementation | Execute items in dependency order on the shared worktree and commit each item's verified changes. |
| Review and repair | Acceptance, simplicity and test-evidence reviewers inspect one candidate commit. Repair commits go back through review. |
| Finalization | Record the approved commit and remaining requirements. A failed finalization creates no publish step. |
| Publication | When authorized, push and open or update a PR. Check the clean worktree and recorded remote/PR readback against the approved commit. |

The formula retains the upstream separate-session implementation route. Serial shared
implementation requires `drain_policy=same-session`; the implementation role is capped
at one active session. Push and PR creation each default to `false`.

## How the engine workarounds fit

The Gas City engine binary stays stock. Linear Build uses native scopes to create the
next stage only after successful preparation or finalization. Its claim query filters
out expanded roots before a worker selects work. A separate watcher removes routes that
can make those containers appear to need workers. The claim-wait prompt tells agents to
observe a pending command before repeating it.

Importing the pack supplies formulas, role patches and prompt fragments. The claim query
needs City-local configuration, the watcher needs a running process, and the launcher
supplies worktree metadata. [Setup](docs/SETUP.md#what-you-need-to-activate) identifies each
installation step.

The [issue reference](docs/issues.csv) describes Gas City and Build Basic behavior
addressed by Linear Build. Each entry explains the problem, our current remedy, where
it is implemented, how to activate it, the supporting evidence and limits, and when
the remedy can be removed. The problem and remedy are adjacent columns.

Some entries address a defect; others address a configuration limitation or a gap
between native behavior and Build Basic's needs. Each description states the distinction.
Exact causal source locations and GitHub issue matches are identified only where
established. An unknown source location does not replace evidence that the problem
occurred.

`local_source` paths are relative to this repository root. The catalog covers current
upstream remedies. Git retains the history of defects fixed in Linear Build itself.

## Where changes belong

| Location | Responsibility |
| --- | --- |
| [pack.toml](pack.toml) | Pinned upstream roles, worker cap and shared prompt injection |
| [formulas/](formulas/) | Preparation, delivery and publication graph composition |
| [assets/workflows/](assets/workflows/) | Full step prompts, including request lookup, ordering, decisions, review and publication |
| [assets/scripts/checks/](assets/scripts/checks/) | Executable plan-approval and publication checks |
| [scripts/](scripts/) | Operator-installed claim query and root watcher |
| [template-fragments/](template-fragments/) | Instructions shared by the patched roles |

The City imports the upstream pack, and its Rig imports Linear Build under the same
`gc` binding. Both upstream imports must resolve to `5bf643c`. See
[the import procedure](docs/SETUP.md#import-the-pack).

Gas City replaces prompt assets as whole files. When changing the upstream pin, compare
each override with its new upstream counterpart and preserve the required artifact and
closure contracts.

## Evidence and limits

At code revision `c05b686`, the offline suite recorded **54 passed, 0 failed**.
It checks claim eligibility, watcher guards, plan approval, publication flags, failed reads,
worktree binding and remote/PR readback using fixtures and disposable Git repositories.

A disposable City resolved both upstream imports, the one-session cap, rendered claim
fragment, City-local query configuration, formulas and absolute check paths. Controller
scenarios established a passing local-remote delivery, rejection of unapproved plan review
and failed admission before delivery, failed finalization without publication, and
rejection of an approved-SHA mismatch. These scenarios used scripted agent outcomes,
`gc convoy control`, embedded Beads stores and a local bare Git remote.

Live qualification of this extraction with a provider and supervisor remains open.

- Live pool claims, the watcher's effect on cold-pool demand, and agent behavior on yielded
  commands remain unverified. The watcher polls and cannot prevent every claim race.
- The publication check trusts remote readback recorded by the publisher because Gas City's
  check sandbox lacks remote credentials. Real GitHub PR readback remains unverified.
- The publication check runs after push and cannot undo a push that already happened.
- Request lookup, bindings, review-context checks and observation before retry remain
  agent instructions. Inspect their run evidence.
- A request bead can remain open after the root closes. A member check can say `pass`
  while its scope failed. Read scope and root outcomes and verify the delivered candidate.

## Extending a remedy

Establish the affected upstream version and reproduce the observed behavior. Check
native settings, workflow composition and existing remedies before adding another
mechanism. Extend the responsible formula, prompt, check, configuration or setup
procedure and add a focused regression when it can distinguish the failure.

Add an issue-reference entry when a demonstrated Gas City or Build Basic problem has
a current remedy here. State the source, activation, evidence limits and condition
for removing the remedy. Describe configuration limitations and integration requirements
as such. Where an exact cause is unknown, retain the observation that establishes the
problem and the evidence supporting the remedy.

Fix defects in Linear Build through its source and checks; their history belongs in
Git. Keep commands in [Setup](docs/SETUP.md), current upstream remedy records in the CSV,
and this overview focused on how the system works.

## Before public release

- Confirm redistribution terms for prompts derived from
  [gastownhall/gascity-packs](https://github.com/gastownhall/gascity-packs), which has no
  license for `gascity/` at `5bf643c`.
- Choose a license for this repository.
