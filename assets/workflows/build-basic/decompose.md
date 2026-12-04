Use the built-in Gas City `create-beads` decomposition flow.

For the same-session drain, read `work_dir` and `linear.baseline_sha` from the
original request bead: the single member of the launch convoy recorded on the
workflow root as `gc.var.convoy_id` (`gc convoy status <convoy-id> --json`).
Leave `gc.var.convoy_id` unchanged; it keeps the request identity after
`gc.input_convoy_id` moves to the implementation convoy. Verify the supplied
worktree is absolute, differs from the launcher Rig, and is on a branch whose
HEAD is that baseline. Before creating the implementation convoy, bind each work
item with
`gc bd update <id> --set-metadata "work_dir=<path>" --set-metadata "linear.baseline_sha=<sha>"`.
The following `admit` step reads the new convoy, every binding and every item
dependency back before implementation starts. A failed decomposition or
admission ends the workflow before implementation.

On a repair attempt, or after an interrupted create or update, first read the
workflow root, the decomposition artifact, `gc convoy list --json` and the
workflow's items with
`gc ready --metadata-field "gc.root_bead_id=<workflow-root-id>" --status <status> --limit 0 --json`
once for each of `open`, `in_progress`, `blocked` and `closed`. Read the
workflow's decision beads, which carry `linear.workflow_root` instead, with
`gc bd list --metadata-field "linear.workflow_root=<workflow-root-id>" --all --limit 0 --json`;
`gc ready --status blocked` does not return them. Reuse
matching items, decision beads and the matching convoy, and create, bind, link
or record on the root only what is confirmed missing.
A failed read leaves the outcome unresolved; read again before creating
anything. If the second read also fails, create nothing: record the unresolved
read and the next action in the step bead's notes and close with
`gc.outcome=fail`. If a completed read confirms that the request, worktree or a binding is missing or
invalid, record the blocker and the observation in the step bead's notes and
close with `gc.outcome=fail`.

Create task beads or a decomposition artifact from the approved requirements
and implementation plan. Preserve traceability from each work item back to the
relevant acceptance criteria and plan section, and record the implementation convoy
that the `implement` formula will drain. Each work item carries item-level
behavior and its proof. Create no item whose only purpose is whole-assignment
acceptance, pushing or opening a PR: review and finalize own acceptance of the
whole candidate, and publish owns remote delivery.

Create the decomposition artifact at the path recorded on the workflow root
bead as `gc.build.decomposition_path` (fallback
`gc.var.decomposition_path`). The artifact must be Markdown with YAML front
matter, not JSON. Its front matter must declare
`schema: gc.build.decomposition.v1`, the workflow id/formula, the methodology
pack/name, the producer formula/stage/attempt, `status`, and `trace` with
upstream and coverage entries. Include a Markdown coverage table whose
ID/status pairs exactly match `trace.coverage`.
The validator only recognizes a Markdown table with an `ID` column and a
`Status` column. Use this shape:

| ID | Status |
| --- | --- |
| REQ-001 | covered |

Use mapping objects for front matter; do not use scalar shortcuts such as
`workflow: build-basic`. The top-level YAML shape must be:

- `schema: gc.build.decomposition.v1`
- `workflow: {id: <workflow-root-id>, formula: build-basic}`
- `methodology: {pack: gascity, name: build-basic}`
- `producer: {formula: build-basic, stage: decompose, attempt: <positive integer>}`
- `status: approved` or another schema-allowed status
- `trace: {upstream: [...], coverage: [...]}`

Trace front matter must use the validator shape exactly:

- `trace.upstream[]` entries must include `path` and `hash`; do not use
  `id`/`title`/`type` entries as the upstream shape.
- For the requirements and plan artifacts, use their recorded paths and
  scheme-qualified hashes such as `sha256:<digest>` or `git:<revision>`.
- If an upstream entry lists `ids`, every listed id must appear exactly once in
  `trace.coverage` and in the Markdown coverage table with the same status.
- Coverage statuses are not artifact statuses. Use `covered` for satisfied
  requirements; do not use `approved` in `trace.coverage[].status` or the
  Markdown coverage table.

Include the required schema sections:

- Summary
- Selected Downstream Formulas
- Implementation Convoy
- Work Items

Create work-item beads first, then create a new implementation convoy for those
work units. Do not reuse the source or launch convoy from `gc.var.convoy_id`.

The implementation convoy holds only executable work with defined behavior.
Keep every open decision out of it: a requirement listed in the approved plan
review's `design_review.open_decisions`, or any behavior the requirements leave
undefined. For each one, create a decision bead outside the convoy with
`gc bd create "<REQ-ID>: <question>" --type decision --status blocked --metadata '{"linear.workflow_root":"<workflow-root-id>","linear.decision_for":"<REQ-ID>"}'`,
give no work item a dependency on it, and do not invent its behavior. Do not
give a decision bead `gc.root_bead_id` or a parent: workflow finalize closes
every open bead in the root's subtree as `skipped`, and the decision must stay
open after the workflow ends. Record the
decision beads and their requirement IDs on the workflow root with
`--set-metadata "linear.open_decisions=<bead-id,...>"` and
`--set-metadata "linear.unresolved_requirements=<REQ-ID,...>"`. In the artifact,
list them in an `Open Decisions` subsection of Work Items and give their
requirements coverage status `blocked`. If no defined work remains, close with
`gc.outcome=fail`.

Use the convoy creation flow exactly:

1. Create each work item with `gc bd create ...` and capture the returned work-item
   bead IDs. Do not use `gc bd create --root-bead`; `--root-bead` is not a
   create flag. Attach the workflow root relationship with metadata such as
   `gc.root_bead_id=<workflow-root-id>`. Create the items in plan order and
   give each item after the first `--deps <previous-item-id>`. The drain runs
   convoy members in dependency order; items without dependencies that were
   created in the same second run in bead-ID order. List the items in the
   artifact's Work Items section in the same order.
2. Create and link the implementation convoy in one command:
   `gc convoy create <name> <work-item-id...> --json`.
3. Parse `<implementation-convoy-id>` from that JSON response, then verify the
   convoy with `gc convoy list --json`.

Do not create an empty convoy. Do not call `gc convoy add` for newly-created beads.
The freshly-created IDs may not be visible to that path yet. Do not call `gc bd show <implementation-convoy-id>`.
Convoy IDs are not bd issue IDs.

Record the decomposition output on the workflow root bead with
`gc bd update "<workflow-root-id>" --set-metadata "gc.build.decomposition_path=<absolute path>"`.
Do not use `gc bd update --metadata 'key=value'`; `--metadata` only accepts a JSON
object.

Then set both `gc.input_convoy_id=<implementation-convoy-id>` and
`gc.build.implementation_convoy_id=<implementation-convoy-id>` on the workflow
root bead with a quoted command like:

`gc bd update "<workflow-root-id>" --set-metadata "gc.input_convoy_id=<implementation-convoy-id>" --set-metadata "gc.build.implementation_convoy_id=<implementation-convoy-id>"`

before closing, verify both metadata fields exist on the workflow root and point
to the new implementation convoy.
Before closing this step, set the claimed step outcome with
`gc bd update "<claimed-step-id>" --set-metadata "gc.outcome=pass"`, then close
with `gc bd close "<claimed-step-id>" --reason "<concise reason>"`. Do not pass
`--metadata` or `--set-metadata` to `gc bd close`.

Artifact validation: this stage is gated by the pack-owned `build-artifact-valid.sh` check, which validates the artifact recorded at `gc.build.decomposition_path` (fallback `gc.var.decomposition_path`) against schema `gc.build.decomposition.v1`. On repair attempts (`gc.attempt` greater than 1), read the validator errors from `gc.attempt_log` on the validation loop control bead (the dependent of this step bead) and repair the artifact in place instead of rewriting it. Two bounded repair attempts follow the first failure; exhausting them closes this stage with `gc.outcome=fail` and machine-readable validation errors that block downstream stages. Never ask questions in headless mode; record unresolved ambiguity inside the artifact.
