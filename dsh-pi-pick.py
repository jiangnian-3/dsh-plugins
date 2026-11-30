#!/usr/bin/env python3
"""dsh-pi-pick: session picker for fan56, customized from SKzrui/DSH-CLI.

Base: dcli's listSessions()/pickSession() (runner/runner.js).
Customizations: all workspaces, bare-UUID sessions, titles from projcache
with fallback to first user message in the session log, arrow-key picker,
execs `dsh --profile pi --resume <id>`.

Usage: python3 ~/dsh-pi-pick.py
  Up/Down move, Enter resumes, q/Esc quits.
"""
import json
import os
import shutil
import subprocess
import sys
import termios
import tty
from pathlib import Path

HOME = Path.home()
SESSIONS = HOME / ".dsh" / "sessions"
PROJCACHE = HOME / ".dsh" / "storages" / "session_projcache" / "sessions"


def time_ago(ms):
    diff = (int(__import__("time").time() * 1000) - ms) / 1000
    if diff < 60:
        return f"{max(1, int(diff))}s"
    if diff < 3600:
        return f"{int(diff // 60)}m"
    if diff < 86400:
        return f"{int(diff // 3600)}h"
    return f"{int(diff // 86400)}d"


def _decompress(path):
    """Decompress a .zstd session log, return text (best effort)."""
    try:
        import zstandard as _z
        d = _z.ZstdDecompressor()
        with open(path, "rb") as f:
            return d.stream_reader(f).read().decode("utf-8", "ignore")
    except Exception:
        pass
    zstd = shutil.which("zstd")
    if zstd:
        try:
            r = subprocess.run([zstd, "-dc", str(path)],
                               capture_output=True, timeout=15)
            return r.stdout.decode("utf-8", "ignore")
        except Exception:
            pass
    return ""


def _extract_text(content):
    """dsh-export.py extract_text: plain text from str or list of blocks."""
    if isinstance(content, str):
        return content
    if isinstance(content, list):
        parts = []
        for b in content:
            if isinstance(b, str):
                parts.append(b)
            elif isinstance(b, dict):
                if isinstance(b.get("text"), str) and b["text"]:
                    parts.append(b["text"])
        return "\n".join(parts)
    return ""


def _first_user_text(session_dir):
    """First user message text from the session log (title fallback).
    Uses dsh-export.py's proven message_from_event logic; scans every
    *.zstd / *.jsonl file in the dir instead of guessing the filename."""
    try:
        files = [p for p in session_dir.iterdir() if p.is_file()]
    except Exception:
        return ""
    # prefer v4 zstd logs, then any jsonl/zstd
    def rank(p):
        n = p.name
        if n.endswith(".jsonl.zstd"):
            return 0
        if n.endswith(".zstd"):
            return 1
        if n.endswith(".jsonl"):
            return 2
        return 3
    files.sort(key=rank)
    for p in files:
        if rank(p) > 2:
            continue
        try:
            text = p.read_text(encoding="utf-8", errors="ignore") if p.name.endswith(".jsonl") else _decompress(p)
        except Exception:
            continue
        if not text:
            continue
        for line in text.splitlines():
            line = line.strip()
            if not line.startswith("{"):
                continue
            try:
                ev = json.loads(line)
            except Exception:
                continue
            if not isinstance(ev, dict):
                continue
            candidates = [ev]
            for key in ("message", "data", "event", "payload"):
                if isinstance(ev.get(key), dict):
                    candidates.append(ev[key])
            for obj in candidates:
                if obj.get("role") == "user" and "content" in obj:
                    content = " ".join(_extract_text(obj.get("content")).split())
                    if content:
                        return content[:40]
        # first log file had no user message; try the next file
    return ""


def list_sessions():
    """dcli listSessions(), extended: all workspaces + bare UUIDs + titles."""
    out = []
    if not SESSIONS.is_dir():
        return out
    for ws in SESSIONS.iterdir():
        if not ws.is_dir():
            continue
        for s in ws.iterdir():
            if not s.is_dir():
                continue
            sid = s.name
            uuid = sid[8:] if sid.startswith("session-") else sid
            try:
                newest = max(p.stat().st_mtime for p in s.iterdir()) * 1000
            except Exception:
                try:
                    newest = s.stat().st_mtime * 1000
                except Exception:
                    continue
            if newest <= 0:
                continue
            title = ""
            cache = PROJCACHE / f"session-{uuid}.json"
            try:
                data = json.loads(cache.read_text())
                title = data.get("record", {}).get("rows", {}).get("title", {}).get("val", "") or ""
            except Exception:
                pass
            if not title:
                title = _first_user_text(s)
            empty = not title
            out.append({"id": sid, "mtime": newest, "title": title, "ws": ws.name, "empty": empty})
    # real sessions first (newest first), empty sessions last
    out.sort(key=lambda x: (x["empty"], -x["mtime"]))
    return out


def read_key(fd):
    c = os.read(fd, 1)
    if c == b"\x1b":
        try:
            c2 = os.read(fd, 1)
            if c2 == b"[":
                c3 = os.read(fd, 1)
                if c3 == b"A":
                    return "up"
                if c3 == b"B":
                    return "down"
                return "esc"
            return "esc"
        except OSError:
            return "esc"
    if c in (b"\r", b"\n"):
        return "enter"
    if c in (b"q", b"Q"):
        return "quit"
    if c == b"\x03":
        return "quit"
    return "other"


def main():
    sessions = list_sessions()
    if not sessions:
        print("No sessions found under ~/.dsh/sessions/")
        return 1
    sel = 0
    fd = sys.stdin.fileno()
    old = termios.tcgetattr(fd)
    try:
        tty.setraw(fd)
        # terminal height for a scrolling window
        try:
            rows = shutil.get_terminal_size().lines
        except Exception:
            rows = 24
        page = max(5, rows - 3)
        while True:
            # scrolling window around selection
            start = 0
            if len(sessions) > page:
                start = min(max(0, sel - page // 2), len(sessions) - page)
            sys.stdout.write("\x1b[2J\x1b[H")
            sys.stdout.write(f"Pick a session ({len(sessions)} total, Up/Down, Enter = resume, q = quit)\r\n\r\n")
            for i in range(start, min(start + page, len(sessions))):
                s = sessions[i]
                label = s["title"] if s["title"] else "(empty - no user message)"
                line = f"  {time_ago(s['mtime']):>4}  {label}  [{s['id'][:13]}...]"
                if i == sel:
                    sys.stdout.write("\x1b[7m" + line + "\x1b[0m\r\n")
                else:
                    sys.stdout.write(line + "\r\n")
            sys.stdout.flush()
            key = read_key(fd)
            if key == "up":
                sel = (sel - 1) % len(sessions)
            elif key == "down":
                sel = (sel + 1) % len(sessions)
            elif key == "enter":
                break
            elif key == "quit":
                return 0
    finally:
        termios.tcsetattr(fd, termios.TCSADRAIN, old)
        sys.stdout.write("\x1b[2J\x1b[H")
        sys.stdout.flush()
    s = sessions[sel]
    print(f"Resuming: {s['title'] or s['id']} [{s['id']}]")
    os.execvp("dsh", ["dsh", "--profile", "pi", "--resume", s["id"]])
    return 0


if __name__ == "__main__":
    sys.exit(main())
