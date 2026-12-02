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
