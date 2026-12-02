{{ define "linear-claim-wait" -}}
A command that yields before exit still owns its effect. This covers claims,
`gc bd` metadata updates, item and convoy creation, checks, repairs, push and PR
creation. Retain the command session ID and poll that same session for up to
five minutes. Empty output or a missing exit code while the command runs means
pending. If the wait expires or the session is lost, report the outcome as
unresolved, not as failed. Before repeating the command, observe its effect:
read the claim, bead metadata, convoy members, Git state, remote ref or PR.
Repeat only an effect that is confirmed absent. Leave claim state untouched
while a claim result is unresolved. When you cannot settle an outcome, record
the session and bead IDs, the last observation and the next available action
in the step bead's notes before closing, so the next owner can check first.
{{ end -}}
