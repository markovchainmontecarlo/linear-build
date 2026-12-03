# AGENTS.md

This repository is a Gas City pack; its root is the pack root.
[README.md](README.md) explains the pack, supported setup, evidence and
[how to extend a remedy](README.md#extending-a-remedy).
[docs/SETUP.md](docs/SETUP.md) owns installation and operating commands.
[docs/issues.csv](docs/issues.csv) owns individual problems, upstream references,
local remedies, activation and evidence limits.

- Keep native Gas City layout and names. Prompts under `assets/workflows/` replace their
  upstream counterparts as whole files; when changing the upstream pin, compare each one
  with its new upstream version.
- Run `bash tests/run.sh` after changing a script or check; it needs `sh`, `jq` and `git`.
- Keep tracked content portable: generic fixtures, no machine paths, private URLs or
  credentials.
- Distinguish source findings, offline checks, disposable controller observations and live
  provider evidence. Keep each issue's evidence and limits in its CSV record.
