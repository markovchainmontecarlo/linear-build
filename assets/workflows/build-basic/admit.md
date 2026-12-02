Admit the decomposed work to delivery. This step is the last member of the
preparation scope. Passing it starts implementation, review, finalize, and
publish. Failing it ends the workflow before implementation.

Read the workflow root bead (`gc.root_bead_id` on this step). Resolve:

- the launch convoy from `gc.var.convoy_id` and the original request bead as
  its single member (`gc convoy status <launch-convoy-id> --json`);
- `work_dir` and `linear.baseline_sha` from that request bead;
- the implementation convoy from `gc.input_convoy_id`, which decomposition set
  together with `gc.build.implementation_convoy_id`.

Confirm every condition below from current state:

1. The implementation convoy is set, equals
   `gc.build.implementation_convoy_id`, and differs from `gc.var.convoy_id`.
2. `gc convoy status <implementation-convoy-id> --json` lists at least one
   member, and the members are the work items recorded in the decomposition
   artifact at `gc.build.decomposition_path`.
3. Each member, read with `gc bd show <member-id> --json`, carries `work_dir` and
   `linear.baseline_sha` equal to the request bead's values.
4. In the artifact's Work Items order, every member after the first lists the
   previous member under `dependencies`, and the first member depends on no
   other member.
5. `work_dir` is an absolute path to a Git worktree. It is not the launcher
   Rig directory, and `git -C <work_dir> rev-parse HEAD` equals
   `linear.baseline_sha`.
6. Every decision bead in the root's `linear.open_decisions` exists, is
   `blocked`, carries no `gc.root_bead_id` or parent, is not a convoy member,
   and no member depends on it. Each requirement in
   `linear.unresolved_requirements` has coverage status `blocked` in the
   decomposition artifact.

Record each member's ID and its observed dependency in this step's notes.

If every condition holds, record the single delivery item and pass:

`gc bd update "<claimed-step-id>" --set-metadata 'gc.output_json={"delivery":[{"implementation_convoy":"<implementation-convoy-id>"}]}'`

`gc bd update "<claimed-step-id>" --set-metadata "gc.outcome=pass"`

If any condition fails, do not repair it. Record the failed condition with
`gc bd update "<claimed-step-id>" --set-metadata "gc.failure_reason=<condition and observed value>" --set-metadata "gc.outcome=fail"`.
Do not set `gc.output_json`.

Then close with `gc bd close "<claimed-step-id>" --reason "<concise reason>"`. Do
not pass `--metadata` or `--set-metadata` to `gc bd close`. Do not edit source
files, work items, or convoys. Never ask questions in headless mode.
