# linear-build

A Gas City pack that overrides the `gascity` pack's `build-basic` workflow so one
request runs as an ordered, gated delivery:

- Preparation fails closed. Requirements, plan, plan review, decomposition and an `admit`
  readback run in one scope, and implementation is created only after that scope passes.
- Implementation items run in plan order in one shared worktree and commit their work.
- Review findings are repaired, committed and reviewed again before finalization.
- Finalization fails closed. A failed finalize creates no publish step.
- Publication is tied to the approved commit. The publish check accepts only a clean
  worktree, remote branch and PR head at the exact SHA that finalization approved.

The pack also carries workarounds for Gas City 1.5.1 claim and pool-demand defects. Each
workaround names the upstream change that retires it.

Supported setup: Gas City 1.5.1 with the `gascity` pack at gascity-packs commit
[`5bf643c`](https://github.com/gastownhall/gascity-packs/commit/5bf643ca55bd20f080994cc31414ee4596015a0c)
(registry release 0.1.7). The pack requires `sh`, `jq` and `git` on the host.

[docs/SETUP.md](docs/SETUP.md) covers City and Rig configuration, the claim workarounds,
headless dispatch and verification.

## Imports

The pack replaces the ordinary Rig roles import. Its `pack.toml` imports the upstream
roles at the same commit as the City pack:

```toml
[imports.upstream]
source = "https://github.com/gastownhall/gascity-packs.git//gascity/roles"
version = "sha:5bf643ca55bd20f080994cc31414ee4596015a0c"
```

Import the City-scoped `gascity` pack at that commit and this repository as the Rig's
`gc` import. Both imports use the binding name `gc`, so formula targets such as
`gc.run-operator` resolve in the Rig.

```toml
# City pack.toml
[imports.gc]
source = "https://github.com/gastownhall/gascity-packs/tree/main/gascity"
version = "sha:5bf643ca55bd20f080994cc31414ee4596015a0c"

# city.toml
[[rigs]]
name = "project"

[rigs.imports.gc]
source = "/absolute/path/to/linear-build"
```

`packs.lock` must record `5bf643ca55bd20f080994cc31414ee4596015a0c` for both the City pack
and the pack's `upstream` roles. When you change the upstream pin, update both imports
together and compare every prompt override with its new upstream counterpart (see
[Contents](#contents)).

## Contents

- `formulas/build-basic.formula.toml` overrides the stock formula. Prepare,
  requirements, plan, plan review, decompose and `admit` run in one preparation scope
  whose members abort the scope on failure. The scope's completion fanout bonds
  `build-basic-delivery` from the implementation convoy that `admit` records, so a failed
  preparation creates no implementation. The scope body carries `gc.execution_routed_to`
  and `gc.execution_rig_context`, which 1.5.1 needs to route the fanout.
- `formulas/build-basic-delivery.formula.toml` holds implementation, summary, review
  and finalize, with the stock checks. Summary uses the pinned build-base prompt.
  Finalize is the only member of a finalization scope whose completion fanout bonds
  `formulas/build-basic-publish.formula.toml`, so a failed finalize creates no publish
  step or helper.
- `assets/scripts/checks/plan-review-approved.sh` gates plan review on
  `design_review.verdict=approved`, with three attempts. A failed read or non-JSON result
  fails the check.
- `assets/scripts/checks/publication-delivered.sh` gates publish. It requires:
  - a final report naming the root's full `linear.approved_sha`
  - a clean worktree at that SHA that differs from the request baseline
  - when push or PR creation is authorized, the publisher's `linear.publish.*` readback
    showing the remote branch and PR head at that SHA and the PR open on its base in the
    origin repository
  - when the request sets `linear.required_checks=true`, a readback showing passing
    required checks

  A failed or non-object Gas City read fails the check. `push` and `open_pr` are read
  correctly whether stored as strings or JSON booleans. Gas City runs gate scripts with
  `HOME` set to the City and passes no remote credentials, so the publisher reads the
  remote and the check compares its record.
- `assets/workflows/build-basic/`, `build-basic-review/` and `publish/` hold full step
  prompts. Gas City replaces an asset as a unit, so carry forward the current artifact
  and closure contracts when updating the upstream pin. `decompose.md` and `admit.md`
  recover open decision beads on retry through `linear.workflow_root`; those beads stay
  outside the workflow subtree.
- `template-fragments/linear-claim-wait.template.md` is appended to every pack role. It
  tells an agent that a command which yields before exiting still owns its effect, and to
  poll that command instead of treating it as no work or repeating it.
- `scripts/linear-work-query.sh` and `scripts/linear-watch-roots.sh` are operator
  workarounds for 1.5.1 claim and pool-demand defects. The query treats only parsed past
  RFC 3339 `defer_until` values as due. Install them as described in
  [docs/SETUP.md](docs/SETUP.md#filter-claims-with-a-city-local-work_query).
- `tests/run.sh` checks the four scripts offline against fixture Gas City state
  (`tests/fake-gc`) and disposable Git repositories.

## Issue remedies

The upstream item names the change that retires a local remedy. "Retire when" names the
evidence required before removing it.

| Issue | Local remedy and owner | Upstream item | Retire when |
| --- | --- | --- | --- |
| Workers claim expanded workflow roots | `linear-work-query.sh` as City-local `work_query` (operator) | [gascity#6932](https://github.com/gastownhall/gascity/issues/6932), [#6461](https://github.com/gastownhall/gascity/issues/6461), [#7436](https://github.com/gastownhall/gascity/issues/7436); [PR #6934](https://github.com/gastownhall/gascity/pull/6934) | The installed release never returns an expanded outer root, drain-item root or scope latch from a claim, and root-only workflows stay claimable |
| Expanded roots create cold-pool demand | `linear-watch-roots.sh` on a dedicated Rig (launcher) | [gascity#6932](https://github.com/gastownhall/gascity/issues/6932); [PR #6934](https://github.com/gastownhall/gascity/pull/6934) | Expanded roots produce no pool demand with zero sessions, and executable steps still wake workers |
| Delayed claim read as no work | Claim-wait role fragment (pack) | [gascity#6748](https://github.com/gastownhall/gascity/issues/6748) | The backstop does not drain a session whose claim is recorded and whose command is still running |
| `work_query` rejected in `[[patches.agent]]` | City-local copy of the upstream roles (operator) | To file | A pack patch can set `work_query` |
| Root `gc.work_dir` missing | Launcher sets and reads it back after `gc sling` (procedure) | To file | `gc sling` sets root `gc.work_dir`, or stock assets derive it |
| Implementation after failed preparation | Preparation scope, `admit`, delivery fanout (pack formula) | To file: outcome-aware dependencies | A step whose dependency closed `fail` is not released, including decompose → implement and finalize → publish |
| Scope bodies carry no route | Route keys on the scope body (pack formula) | To file | Scope bodies carry a route usable for dynamic fragments |
| Plan review has no executable gate | `plan-review-approved.sh` with in-step correction (pack) | None | Stock build-basic gates plan review on its verdict |
| Publication not tied to the approved SHA | `publication-delivered.sh`, finalize and publish prompts (pack) | None | Stock build-basic checks the delivered head against the approved SHA |
| Implementation left uncommitted | `implement-same-session.md` local commits; publish check rejects head = baseline (pack) | None | Stock assets commit each item and record the head |
| Work items run in bead-ID order | `--deps` chaining in `decompose.md`, readback in `admit` (pack) | None | Stock decomposition orders items |
| Requirements from the formula root | Request lookup from the launch convoy (pack prompts) | None | Stock assets resolve the request from the convoy |
| Shared-supervisor restarts | Separate `GC_HOME` per City ([setup](docs/SETUP.md#create-the-city)) (operator) | [gascity#6798](https://github.com/gastownhall/gascity/issues/6798), [#6120](https://github.com/gastownhall/gascity/issues/6120) | Lifecycle commands for one City do not restart the supervisor serving another |
| Publish retired before delivery | Delivery fanout keeps publish inside the run (pack formula) | [gascity#9325](https://github.com/gastownhall/gascity/issues/9325) | Publish and finalize are not retired while the launch convoy is open |
| Passed child shown as skipped | Read child outcomes (operator) | To file | Source-item closure reflects the child outcome |
| Stranded publish helper beads | Operator cleanup | To file after trace | No publish helper beads remain open after root close |

## Evidence and limitations

Each claim below is labelled by its source:

- **Offline**: `tests/run.sh` in this repository.
- **Disposable City**: a City created with `gc init --no-start` under its own `GC_HOME`,
  with no supervisor or provider. Configuration was inspected with `gc import`,
  `gc config`, `gc prime` and `gc formula show`. Controller scenarios dispatched real
  `gc sling` runs into embedded Beads stores, a deterministic script closed the agent
  steps, every control bead was processed by `gc convoy control <bead-id>`, and pushes
  went to a local bare repository.
- **Live**: a supervisor-driven run with a real provider. None has been run from this
  repository.

| Claim | Source | Observed |
| --- | --- | --- |
| Claim query candidate selection, watcher guards, plan-review gate, publish gate including exact-SHA accept and reject | Offline | 54 passed, 0 failed |
| Imports resolve `gascity` and the pack's upstream roles to `5bf643c` | Disposable City | `gc import install` and `gc import check` OK; `packs.lock` records both |
| Implementation-worker cap and claim-wait fragment | Disposable City | `gc config explain` shows `max_active_sessions = 1`; `gc prime --strict project/gc.implementation-worker` renders the fragment |
| Formula structure and check paths | Disposable City | Preparation members abort the scope; preparation fanout bonds `build-basic-delivery`; finalization fanout bonds `build-basic-publish`; every check resolves to an existing absolute path in stock assets or this pack |
| `work_query` cannot be set by a pack patch | Disposable City | `gc config show` fails with `unknown field "patches.agent.work_query"` |
| City-local `work_query` | Disposable City | `gc config show --validate` passes and both roles read back `work_query` |
| Passing path | Disposable City | Root `pass`; publish check passed; the remote branch equals the approved SHA, which differs from the baseline |
| Plan review not approved | Disposable City | `plan-review-approved.sh` rejected three `iterate` attempts; scope `fail`, `admit` skipped, no delivery beads |
| Admit readback failure | Disposable City | `admit` `fail`, scope `fail`, no delivery beads |
| Finalize failure | Disposable City | Finalize check failed three attempts; no publish beads; nothing pushed |
| Exact-SHA mismatch | Disposable City | `publication-delivered.sh` rejected three attempts with "worktree HEAD … differs from approved …"; root `fail` |

Limitations:

- The formula gates have not run under a supervisor. Live pool claims, the watcher's
  effect on pool demand and the claim-wait fragment on a real yielded command are
  unexercised.
- The publish check compares the publisher's recorded readback; it cannot read the remote
  itself. Readback against a real GitHub PR is unexercised.
- The publish check runs after the publisher's push. It fails the run on a mismatch but
  does not undo a push that already happened.
- Request lookup, worktree binding, review-context checks and observation of uncertain
  effects remain agent instructions. Verify them in run evidence.
- In the disposable runs, request beads stay open after the root closes, and a member
  scope-check bead can read `pass` while its scope failed. Read the scope and root
  outcomes.

## Before public release

- Confirm the redistribution terms for the step prompts derived from
  [gastownhall/gascity-packs](https://github.com/gastownhall/gascity-packs), which has no
  license for `gascity/` at `5bf643c`.
- Choose a license for this repository.
