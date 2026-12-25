#!/usr/bin/env python3
"""Start `claude remote-control` once the one-time setup in this pod is done.

The server can't start until Claude Code is signed in to claude.ai and the
working folder is trusted, and both need a person at a terminal. So until
the setup marker exists, this waits and prints what to do, instead of
letting the container crash-loop (which would make `kubectl exec` awkward).

Any arguments are passed on to `claude remote-control`.
"""
import json
import os
import sys
import time
from pathlib import Path

HOME = Path(os.environ.get("HOME", "/home/node"))
WORKDIR = Path(os.environ.get("CLAUDE_POD_WORKDIR", HOME / "workspace"))
CREDENTIALS = HOME / ".claude" / ".credentials.json"
GLOBAL_CONFIG = HOME / ".claude.json"
READY = HOME / ".claude-pod-ready"
REMIND_EVERY = 300  # seconds


def log(msg):
    print(f"[entrypoint] {msg}", flush=True)


def trust_saved():
    """Best effort: Claude Code keeps folder trust in ~/.claude.json."""
    try:
        projects = json.loads(GLOBAL_CONFIG.read_text()).get("projects", {})
    except (OSError, ValueError):
        return False
    return bool(projects.get(str(WORKDIR), {}).get("hasTrustDialogAccepted"))


def setup_done():
    return CREDENTIALS.is_file() and READY.is_file()


def main():
    WORKDIR.mkdir(parents=True, exist_ok=True)

    last = 0.0
    while not setup_done():
        if time.monotonic() - last >= REMIND_EVERY:
            missing = []
            if not CREDENTIALS.is_file():
                missing.append("sign-in")
            if not READY.is_file():
                missing.append(f"marker {READY}")
            log("waiting for one-time setup (missing: " + ", ".join(missing) + ").")
            log("  kubectl -n claude-code exec -it deploy/claude-code -- bash")
            log(f"  cd {WORKDIR} && claude   # /login, accept the trust prompt, then /exit")
            log(f"  touch {READY}")
            last = time.monotonic()
        time.sleep(5)

    if not trust_saved():
        log(f"no saved trust found for {WORKDIR}; if the server asks, answer it with")
        log("  kubectl -n claude-code attach -it deploy/claude-code")

    os.chdir(WORKDIR)
    argv = ["claude", "remote-control", *sys.argv[1:]]
    log("starting: " + " ".join(argv))
    os.execvp(argv[0], argv)


if __name__ == "__main__":
    main()
