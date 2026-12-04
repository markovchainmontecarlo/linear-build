# AGENTS.md

This repository is a Gas City pack; its root is the pack root.
[README.md](README.md) explains the pack, supported setup, evidence and
[how to extend a remedy](README.md#extending-a-remedy).
[docs/SETUP.md](docs/SETUP.md) owns installation and operating commands.
[docs/issues.csv](docs/issues.csv) records demonstrated Gas City and Build Basic
problems addressed here, their current remedies, activation and evidence limits.

- Keep native Gas City layout and names. Prompts under `assets/workflows/` replace their
  upstream counterparts as whole files; when changing the upstream pin, compare each one
  with its new upstream version.
- Run `bash tests/run.sh` after changing a script or check; it needs `sh`, `jq` and `git`.
  Run `tests/controller.sh` ([Setup: Verify](docs/SETUP.md#verify)) after changing a
  prompt, formula or pack setting.
- Keep tracked content portable: generic fixtures, no machine paths, private URLs or
  credentials.
- Distinguish source findings, offline checks, disposable controller observations and live
  provider evidence. Keep each upstream remedy's evidence and limits in its CSV record.
- Keep fixed Linear Build defects and unsupported issue observations out of the catalog.
  Git owns local defect history.
