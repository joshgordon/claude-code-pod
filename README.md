# claude-code-pod

Container image for running Claude Code in Remote Control server mode
(`claude remote-control`) in a Kubernetes cluster. The manifests that run it
live in flux-cd under `clusters/cobbler/claude-code/`.

## What's in it

- Debian (`node:24-bookworm-slim`) with Claude Code from npm, pinned by
  `CLAUDE_CODE_VERSION`
- kubectl (kept within one minor of the cluster) and the flux CLI, both
  checked against their published SHA-256 sums
- git, curl, jq, dig, ripgrep, python3, and tini as PID 1
- `entrypoint.py`: waits until Claude Code is signed in and
  `~/.claude-pod-ready` exists, then runs `claude remote-control` in
  `~/workspace` with the container's arguments. Until then it prints the
  setup steps every 5 minutes instead of crash-looping.

It runs as uid 1000 (`node`) and expects `$HOME` (`/home/node`) on a
persistent volume, `/tmp` writable, and `DISABLE_UPDATES=1`: updates come
from a new image, not from Claude Code itself.

## Builds

`.github/workflows/build.yml` builds amd64 and arm64:

- pull requests: build only
- `main`: push `ghcr.io/joshgordon/claude-code-pod` tagged with the Claude
  Code version, `latest` and `sha-<commit>`

Renovate bumps the `# renovate:` ARGs (Claude Code, flux) and the base
image. kubectl is left out on purpose, so it stays on the cluster's minor.

The image holds no secrets. The cluster pulls it without credentials as
long as the GHCR package is public; check its visibility in the package
settings after the first build.

Local build:

```
podman build -t ghcr.io/joshgordon/claude-code-pod:dev .
```
