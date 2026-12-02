# AGENTS.md

This repository is a Gas City pack; its root is the pack root. [README.md](README.md)
describes the pack, its upstream pin, issue remedies and evidence.
[docs/SETUP.md](docs/SETUP.md) owns City setup, the claim workarounds, dispatch and
verification.

- Keep native Gas City layout and names. Prompts under `assets/workflows/` replace their
  upstream counterparts as whole files; when changing the upstream pin, compare each one
  with its new upstream version.
- Run `bash tests/run.sh` after changing a script or check; it needs `sh`, `jq` and `git`.
- Keep tracked content portable: generic fixtures, no machine paths, private URLs or
  credentials.
- Label claims in the README's evidence table by source: offline, disposable City, or
  live.
