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
| Preparation | Requirements that keep the request's stated criteria in its words, a plan, explicit plan-review approval, ordered task decomposition with item-level work only, and a readback of worktree and task bindings. A failed preparation creates no implementation work. |
| Implementation | Execute items in dependency order on the shared worktree against the original request, and commit each item's verified changes. |
| Review and repair | Acceptance, simplicity and test-evidence reviewers inspect one candidate commit against the original request, through an index of its sources. Only test evidence runs checks in the shared worktree while the lanes run; the repair pass runs missing checks afterwards. Repair commits go back through review. |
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
| [assets/workflows/](assets/workflows/) | Full step prompts, including request lookup, ordering, decisions, the shared-drain item step, review and publication |
| [assets/scripts/checks/](assets/scripts/checks/) | Executable plan-approval and publication checks |
| [scripts/](scripts/) | Operator-installed claim query and root watcher |
| [template-fragments/](template-fragments/) | Instructions shared by the patched roles |
| [tests/](tests/) | Offline script checks and the provider-free controller suite |

The City imports the upstream pack, and its Rig imports Linear Build under the same
`gc` binding. Both upstream imports must resolve to `5bf643c`. See
[the import procedure](docs/SETUP.md#import-the-pack).

Gas City replaces prompt assets as whole files. When changing the upstream pin, compare
each override with its new upstream counterpart and preserve the required artifact and
closure contracts.

## Evidence and limits

The offline suite (`tests/run.sh`) checks claim eligibility, watcher guards, plan approval,
publication flags, failed reads, worktree binding and remote/PR readback using fixtures and
disposable Git repositories.

The controller suite (`tests/controller.sh`) builds a disposable City from City-local
upstream and pack copies with embedded Beads stores, a local bare remote and a fake `gh`.
It drives the real workflow graphs with `gc convoy control` while scripted handlers stand in
for agents. [Setup](docs/SETUP.md#verify) gives the commands and expected results. The suite
establishes three kinds of evidence:

- **Prompt routing.** Every formula resolves with absolute, existing check paths, and each
  step receives this pack's prompt. The drain-instantiated item step receives the pack item
  prompt. The drain step, which the controller dispatches without a session, carries no
  per-item instructions.
- **Native graph behavior.** A repair commit recorded as `iterate` makes the review loop run
  a new lane and synthesis round. Failed admission creates no delivery work, and failed
  finalization creates no publish step. The publish helper makes push ready only after
  preflight closes, and open-pr only after push. Gas City 1.5.1 also makes push and open-pr
  ready after a failed preflight, so their prompts read the earlier step's outcome.
- **Effects.** The publication check passes readback that matches the bare remote and PR
  state, and rejects a worktree HEAD beyond the approved commit.

Scripted outcomes cannot show that a model follows a prompt. These results establish nothing
about agent judgment, speed or accuracy. Live qualification with a provider and supervisor
remains open.

- Live pool claims, the watcher's effect on cold-pool demand, and agent behavior on yielded
  commands remain unverified. The watcher polls and cannot prevent every claim race.
- The publication check trusts remote readback recorded by the publisher because Gas City's
  check sandbox lacks remote credentials. Real GitHub PR readback remains unverified.
- The publication check runs after push and cannot undo a push that already happened.
- Request lookup, criterion preservation, stage ownership, item commits, review-lane
  ownership of the shared worktree, test-expectation authority, bindings, review-context
  checks and observation before retry remain agent instructions. Inspect their run evidence.
- Trusting the Rig's hooks in Codex is the native prerequisite for the 1.5.1 startup-dialog
  race; it has not been verified live, and no prompt fixes the race.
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
