Use the built-in Gas City `design-review` flow.

Run a plan review against the implementation plan. Treat required changes as blockers for decomposition; update the plan or capture the unresolved findings before closing this step.

When a required correction can be resolved from the existing requirements and repository
evidence, update the implementation plan in place within this review step. Preserve its
artifact schema and traceability. Recheck the changed plan against the specific finding
before recording it as resolved. On a repeated attempt (`gc.attempt` greater than 1),
read the previous attempt's findings and the current plan, and resolve what remains.

Include a lightweight implementation readiness pass before decomposition:

- requirements traceability: every major plan task maps to acceptance criteria
- task boundaries: each task can become a clear implementation bead
- test commands: the plan names the focused proof commands or test strategy
- risk: risky files, migrations, public interfaces, and rollback concerns are
  explicit enough for an implementer

Plan tasks carry item-level behavior and its proof. Whole-assignment acceptance
belongs to the later review and finalize stages, and push and PR delivery
belong to publish. Do not require plan tasks for them or treat their absence as
a finding.

If you write a plan-readiness note, record it on the workflow root as
`gc.build.plan_review_report_path=<path>`. Do not write or overwrite
`gc.build.review_report_path`; that key is reserved for the later
build-basic implementation review artifact.

This step is gated by the pack-owned `plan-review-approved.sh` check, which reads
`design_review.verdict` from this attempt bead. Decomposition starts only after it
passes; three failed attempts end the workflow before implementation.

When all required findings are resolved, record the verdict and outcome on the
claimed step:
`gc bd update "<claimed-step-id>" --set-metadata "design_review.verdict=approved" --set-metadata "gc.outcome=pass"`.

A requirement whose behavior is undefined and cannot be settled from the
requirements and repository evidence is an open decision, not a plan defect,
when the plan keeps it out of every task and no defined task depends on it.
Approve such a plan so the defined work proceeds. Record each open decision's
requirement ID, question and next action in the plan-readiness note, and list
the requirement IDs on the claimed step as
`--set-metadata "design_review.open_decisions=<REQ-ID,...>"` alongside the
approved verdict. Decomposition keeps those requirements out of implementation.

If a required finding remains unresolved, or an open decision leaves no defined
work, record the blocker and the next action in the
plan-readiness note and the step notes, then
`gc bd update "<claimed-step-id>" --set-metadata "design_review.verdict=iterate" --set-metadata "gc.outcome=fail"`.

Then close with `gc bd close "<claimed-step-id>" --reason "<concise reason>"`.
Do not pass `--metadata` or `--set-metadata` to `gc bd close`.
