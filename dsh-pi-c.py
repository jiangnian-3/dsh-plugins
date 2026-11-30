#!/usr/bin/env python3
"""dsh-pi-c: `dsh pi -c` — resume the most recent session in the CURRENT
directory (fan56). Customized from SKzrui/DSH-CLI's `-c`/`--continue`:
dcli's listSessions() + projectKey() find the newest session in the
current directory's workspace; here the selection execs
`dsh --profile pi --resume <id>` into fan56 instead of dcli's own runner.

Usage: python3 ~/dsh-pi-c.py
  No args: resume newest session in the current directory.
  If the current directory has no sessions, falls back to the newest
  session across all workspaces (and says so).
"""
import os
import re
import sys
from pathlib import Path

HOME = Path.home()
SESSIONS = HOME / ".dsh" / "sessions"


def project_key(cwd):
    """dcli projectKey(): encode a cwd into a workspace dir name."""
    readable = ""
    sep_run = False
    for ch in cwd:
        if ch in "/\\:":
            if not sep_run:
                readable += "-"
            sep_run = True
        elif ch != "~" and re.match(r"[A-Za-z0-9._-]", ch):
            readable += ch
            sep_run = False
        else:
            readable += "~" + format(ord(ch), "04X")
            sep_run = False
    core = re.sub(r"^-+", "", readable) or "root"
    return f"--{core[:251]}--"


def newest_in(ws_dir):
    """Newest session (id, mtime) in a workspace dir, or None."""
    if not ws_dir.is_dir():
        return None
    best = None
    for s in ws_dir.iterdir():
        if not s.is_dir():
            continue
        try:
            mtime = max(p.stat().st_mtime for p in s.iterdir())
        except Exception:
            try:
                mtime = s.stat().st_mtime
            except Exception:
                continue
        if best is None or mtime > best[1]:
            best = (s.name, mtime)
    return best


def main():
    cwd = os.getcwd()
    key = project_key(cwd)
    ws_dir = SESSIONS / key
    picked = newest_in(ws_dir)
    fallback = False
    if picked is None:
        # fall back to the newest session across all workspaces
        for ws in SESSIONS.iterdir() if SESSIONS.is_dir() else []:
            if not ws.is_dir():
                continue
            cand = newest_in(ws)
            if cand and (picked is None or cand[1] > picked[1]):
                picked = cand
        fallback = True
    if picked is None:
        print("No sessions found under ~/.dsh/sessions/")
        return 1
    sid, _ = picked
    if fallback:
        print(f"No sessions in {cwd}; using newest overall: [{sid}]")
    else:
        print(f"Resuming newest in {cwd}: [{sid}]")
    os.execvp("dsh", ["dsh", "--profile", "pi", "--resume", sid])
    return 0


if __name__ == "__main__":
    sys.exit(main())
