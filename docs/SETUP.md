# Setup

This guide configures a City and Rig for the linear-build pack on Gas City 1.5.1,
installs the claim workarounds, dispatches a headless run and verifies the result.
[README.md](../README.md) describes the pack and its evidence.

Use one City per project and one Rig per repository. The examples use a Rig named
`project`; substitute your own name and absolute paths.

## What you need to activate

| Remedy | Activation | Instructions |
| --- | --- | --- |
| Formulas, worker cap and claim-wait fragment | Import the pack | [Imports](#import-the-pack), [claim wait](#claim-wait-for-yielded-commands) |
| Claim filter | Configure `work_query` in City-local role definitions | [Filter claims](#filter-claims-with-a-city-local-work_query) |
| Root watcher | Start a process alongside each assignment | [Unroute roots](#unroute-expanded-roots-with-the-launcher-watcher) |
| Supervisor isolation | Set the City's home and, for multiple supervisors, its API port | [Create the City](#create-the-city) |
| Codex hook trust | Trust the Rig root's Gas City hooks in Codex before dispatch | [Create the City](#create-the-city) |
| Worktree and root bindings | Set and read back metadata during dispatch | [Dispatch](#dispatch-headlessly) |

The [issue reference](issues.csv) explains the Gas City and Build Basic behavior
addressed by each current remedy, with its evidence and limits.

## Create the City

On 1.5.1, one supervisor serves every registered City under a `GC_HOME`. `gc start`,
`gc register`, a registering `gc init`, `gc supervisor start|stop|install` and `gc restart`
can restart that supervisor and interrupt every live City it serves
([gascity#6798](https://github.com/gastownhall/gascity/issues/6798),
[gascity#6120](https://github.com/gastownhall/gascity/issues/6120)). Run those commands
only when no other City under that `GC_HOME` is live, or give the new City its own
`GC_HOME`. A separate `GC_HOME` scopes the City registry, supervisor configuration,
runtime socket and launchd label. When several supervisors run on one host, give each a
distinct `port` under `[supervisor]` in its `$GC_HOME/supervisor.toml`; the default is
8372.

`gc init --no-start` creates a City without registering or starting it:

```sh
export GC_HOME=/absolute/path/to/gc-home
gc init --template gascity --default-provider <provider> --no-start /absolute/path/to/city </dev/null
```

Provider settings, credentials and trust prompts belong in `city.toml` and the provider's
own configuration. Resolve every provider startup prompt before dispatch so no headless
session waits on it.

With Codex, `gc start` writes Gas City hooks to `.codex/hooks.json` in the Rig root, and
Codex asks for a review of untrusted hooks when a session starts there. Gas City 1.5.1 can
miss that dialog when Codex draws its composer first; the worker then waits until the idle
backstop's nudge dismisses it
([gascity#6464](https://github.com/gastownhall/gascity/issues/6464); the fix,
[gascity#7663](https://github.com/gastownhall/gascity/pull/7663), is not in 1.5.1).
After `gc start` has written the hooks and before dispatch, start Codex in the Rig root and
trust its hooks in Codex's own hook-review dialog. This is the prerequisite the dialog asks
for; it has not been verified live to prevent parked worker startups. No prompt or pack
setting fixes the race, and the pack does not edit provider configuration.

## Import the pack

`gc init` pins the `gascity` pack to the current upstream commit. Replace that import with
the supported commit, using the binding name `gc`:

```sh
cd /absolute/path/to/city
gc import remove gc
gc import add https://github.com/gastownhall/gascity-packs/tree/main/gascity \
  --version sha:5bf643ca55bd20f080994cc31414ee4596015a0c --name gc
```

A City with the `gascity` registry configured can use `--version 0.1.7`, which resolves to
the same commit.

Clone this repository and pin the checkout to a reviewed commit. Register the Rig with
this pack as its `gc` import:

```sh
gc rig add /absolute/path/to/project --name project --include /absolute/path/to/linear-build
```

`gc rig add` names the import binding after the pack directory. In `city.toml`, rename it to `gc`
and remove any `[defaults.rig.imports.gc]` entry that still points at another roles
commit:

```toml
[[rigs]]
name = "project"

[rigs.imports.gc]
source = "/absolute/path/to/linear-build"
```

`gc import add` promotes a local path inside a Git worktree to a `file://` source locked
to that worktree's `HEAD`. A plain `source` path written in TOML is read as a directory.
You can instead point `source` at a pinned Git source for this repository.

Install and check the imports, then confirm the lock:

```sh
gc import install
gc import check
grep -A2 gascity packs.lock   # both entries: commit = "5bf643ca55bd20f080994cc31414ee4596015a0c"
```

`.gc/site.toml` holds the Rig path, `city.toml` holds provider settings, and `packs.lock`
holds the resolved imports.

## Filter claims with a City-local work_query

On 1.5.1, a worker can claim an expanded workflow root instead of an executable step
([gascity#6932](https://github.com/gastownhall/gascity/issues/6932)).
`scripts/linear-work-query.sh` uses `gc ready` and `jq` to exclude expanded workflow roots
before choosing a tier. It returns assigned work first and leaves root-only workflows
claimable. Container routing stays visible to the pool controller, so the controller can
still wake a worker when an executable step becomes ready. Install the query before any
supervisor restart with live workflow roots.

1.5.1 accepts `work_query` in an agent definition and rejects it in `[[patches.agent]]`
(`unknown field "patches.agent.work_query"`;
[gascity#7673](https://github.com/gastownhall/gascity/issues/7673)). Set it in City-local copies instead:

1. Copy the upstream `gascity/` directory at `5bf643c` into the City, for example as
   `<city>/gascity`. Do not edit the shared pack cache.
2. Copy this repository into the City, for example as `<city>/linear-build`. In the copy's
   `pack.toml`, set `[imports.upstream] source = "../gascity/roles"` and remove its
   `version` line.
3. Point the City `[imports.gc] source` at `<city>/gascity` (no `version`) and the Rig
   `[rigs.imports.gc] source` at `<city>/linear-build`.
4. Add this line to both `gascity/roles/agents/implementation-worker/agent.toml` and
   `gascity/roles/agents/run-operator/agent.toml` in the City-local copy, using the
   absolute path of the copied script:

   ```toml
   work_query = '"/absolute/path/to/city/linear-build/scripts/linear-work-query.sh" "{{.Agent}}"'
   ```

5. Record the upstream commit the copy came from.
6. Run `gc import install` and `gc config show --validate`. Read back `work_query` for both
   roles in `gc config show`, and confirm that
   `gc formula show build-basic --rig project --json` still resolves.

Before relying on the query, check in a disposable Rig that routed expanded roots stay
unclaimed while real steps and assigned continuations can be claimed, with a root-only
workflow as a control.

## Unroute expanded roots with the launcher watcher

On 1.5.1, the controller can count a routed expanded root as worker demand, including when
the pool has zero sessions
([gascity#6932](https://github.com/gastownhall/gascity/issues/6932),
[gascity#6461](https://github.com/gastownhall/gascity/issues/6461)). `scripts/linear-watch-roots.sh` moves an unassigned expanded
root to `in_progress` and removes `gc.routed_to` with guarded updates. A status change alone
would leave a route that the orphan sweep can reopen. Executable steps keep their routes,
and finalization still owns closing the root.

Use a dedicated Rig with one active assignment. Start the watcher immediately after
dispatch, under the same process owner as the launcher, and retain its output. It scans
the Rig store and exits when the outer root closes:

```sh
/absolute/path/to/linear-build/scripts/linear-watch-roots.sh "$city" project "$root"
```

The watcher polls, so a worker can claim a root before the route is removed. Its status
and assignment guards leave a claim that won that race undisturbed. Inspect the bead and
its claim record if a root was already assigned.

Without the watcher, read the final report, review report, item worktree and drain manifest
together. A `pass` root with a `failed` drain is a record inconsistency to report, not a
verified outcome. Verify the candidate commit directly.

## Claim wait for yielded commands

The pack appends `linear-claim-wait` to every role it patches. It tells agents to
observe a command that yields before exiting rather than treating it as no work.
The engine can also drain a quiet session that holds a claim
([gascity#6748](https://github.com/gastownhall/gascity/issues/6748)); the fragment does
not prevent that drain. No setup is needed. Confirm it renders:

```sh
gc prime --strict project/gc.implementation-worker | grep 'still owns its effect'
```

## Dispatch headlessly

Prepare one Git worktree and branch at the starting commit and use it for every
implementation item. Create a request bead describing the task, then bind the worktree and
baseline on it:

```sh
wt=/absolute/path/to/worktree
base=$(git -C "$wt" rev-parse HEAD)
gc bd update "<bead-id>" --set-metadata "work_dir=$wt" --set-metadata "linear.baseline_sha=$base"
```

The PR base is the default branch of the worktree's origin
(`git symbolic-ref --short refs/remotes/origin/HEAD`). Run `git remote set-head origin --auto`
if that ref is missing, or set `linear.base_ref` on the request to target another branch.

Decomposition reads the request from the launch convoy, verifies the shared worktree, and
binds `work_dir` and `linear.baseline_sha` on each implementation item in plan order, each
depending on the previous one. `admit` reads the convoy, every binding and every
dependency back; implementation starts only after it passes. Open decision beads stay
outside the workflow subtree and are recovered on retry through `linear.workflow_root`.

`gc rig list` also lists the City itself as an HQ Rig, so qualify the target and take the
Rig root from the same record. Use a distinct artifact directory outside the delivered
source tree for each attempt:

```sh
rig=$(gc rig list --json | jq -er --arg r project '.rigs[] | select(.name == $r) | .path')
gc sling project/gc.run-operator <bead-id> --on build-basic --json \
  --var artifact_root=/absolute/path/to/evidence/<attempt> \
  --var interaction_mode=headless --var drain_policy=same-session \
  --var review_mode=agent --var max_iterations=10 \
  --var push=true --var open_pr=true >sling.json
root=$(jq -er 'select(.ok == true) | .workflow_id' sling.json)
```

The receipt's `workflow_id` is the build-basic workflow root. When `gc sling` returns no
receipt or an uncertain result, do not dispatch again. Find the root by its
`artifact_root` among `gc.kind=workflow` beads (`gc.graphv2_vars.v1`), and launch a new
attempt only after confirming that none exists.

`gc sling` does not set the root's `gc.work_dir`, which summary and review need. Set it to
the Rig root immediately after dispatch and read back the root and request. If a read
fails or a value differs, reconcile the binding before continuing:

```sh
gc bd update "$root" --set-metadata "gc.work_dir=$rig"
root_json=$(gc bd show "$root" --json) || exit 1
request_json=$(gc bd show "<bead-id>" --json) || exit 1
printf '%s\n' "$root_json" | jq -e --arg rig "$rig" '.[0].metadata["gc.work_dir"] == $rig'
printf '%s\n' "$request_json" | jq -e --arg wt "$wt" --arg base "$base" \
  '.[0].metadata | .work_dir == $wt and ."linear.baseline_sha" == $base'
```

Then start the launcher watcher. Observe progress through `gc bd list --status in_progress`,
`gc bd show <id>`, `gc session logs <session-id>` and the files under `artifact_root`. The
root closes with `gc.outcome`, and the final report (`factory-run.md`) names the candidate
commit. Use a new request bead and a new `artifact_root` for each job.

## Verify

Run the offline suite from the repository root. It needs `sh`, `jq` and `git`:

```sh
bash tests/run.sh   # expect: 54 passed, 0 failed
```

The controller suite resolves the pack in a disposable City and drives the native
workflow graphs with scripted agent outcomes, a local bare remote and a fake `gh`. It needs
Gas City 1.5.1, `bd`, `jq`, `git` and `python3`, and an unmodified upstream `gascity/`
directory at `5bf643c`, which it copies and never writes. It starts no provider or
supervisor, uses no network, and takes about an hour. Name cases to run a subset
(`config s1 s3 s4 s5 preflight-fail`):

```sh
LINEAR_BUILD_UPSTREAM=/absolute/path/to/gascity bash tests/controller.sh   # expect: 33 passed, 0 failed
```

Inspect the resolved configuration from the City directory:

```sh
gc config explain --rig project               # gc.implementation-worker: max_active_sessions = 1
gc prime --strict project/gc.implementation-worker
gc formula show build-basic --rig project --json
gc formula show build-basic-delivery --rig project --json
gc formula show build-basic-publish --rig project --json
```

In the formula output, the preparation members carry `gc.on_fail = abort_scope`, the
preparation fanout bonds `build-basic-delivery`, and the finalization fanout bonds
`build-basic-publish`. Every check path is absolute and exists: `build-artifact-valid.sh`
from the stock pack, and `plan-review-approved.sh` and `publication-delivered.sh` from this
pack.

After a run, verify the delivered result directly. The PR head must equal the root's
`linear.approved_sha`, differ from the request's `linear.baseline_sha`, and contain every
implementation item's commit. Required fixes must be committed and reviewed again before
publication.
