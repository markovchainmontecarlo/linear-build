Gas City makes this step ready when preflight closes, whatever its outcome.
Before any remote change, read the preflight step's `gc.outcome`: the closed
bead with this step's `gc.root_bead_id` whose `gc.step_ref` ends in
`preflight`, found with
`gc ready --metadata-field "gc.root_bead_id=<root-id>" --status closed --limit 0 --json`.
Unless it is `pass`, make no remote change: set `gc.outcome=fail` on this step
and close it with a reason naming the preflight result. A failed read leaves
the outcome unresolved; read again, and make no remote change until a completed
read shows `pass`.

This claimed helper step owns the feature-branch push. The outer publisher that
launched this helper may remain active while it waits for the result. If push is
authorized and another worker may already have attempted it, confirm that
operation has settled and read the remote ref before proceeding. If the ref
already points to the approved SHA, record the verified result and proceed to PR
creation if authorized.

If push is {{push}}, push the exact approved SHA using create-if-absent or an
expected-object-id update only. Fail closed if the remote cannot enforce atomic
or lease-checked semantics. After pushing, read the remote ref back and require it
to equal the approved SHA before handing off to PR creation.
