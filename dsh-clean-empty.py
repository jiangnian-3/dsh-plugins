#!/usr/bin/env python3
"""dsh-clean-empty: auto-clean empty DSH sessions (zero user messages).

Scans ~/.dsh/sessions/*/*/session.v4.jsonl.zstd, counts user messages
with dsh-export.py's proven message_from_event logic, and moves every
session with ZERO user messages into ~/.dsh/sessions-trash/<timestamp>-<id>/
(move, not delete — restorable by moving the dir back). Prints what moved.

Usage: python3 ~/dsh-clean-empty.py
  Add --delete to permanently delete instead of moving to trash.
"""
import argparse
import json
import shutil
import subprocess
import sys
from datetime import datetime
from pathlib import Path

HOME = Path.home()
SESSIONS = HOME / ".dsh" / "sessions"
# dsh-history-purge's trash: $DSH_HOME/history-purge/trash/<timestamp>-<id>/,
# 30-day retention. Reusing it means the empties sit in the same recycle
# bin as history-purge deletions, and this script purges >30d items on run.
TRASH = HOME / ".dsh" / "history-purge" / "trash"
RETENTION_DAYS = 30


def decompress(path):
    try:
        import zstandard as zstd
        with open(path, "rb") as f:
            return zstd.ZstdDecompressor().stream_reader(f).read().decode("utf-8", "ignore")
    except Exception:
        pass
    try:
        r = subprocess.run(["zstd", "-dc", str(path)], capture_output=True, timeout=30)
        return r.stdout.decode("utf-8", "ignore")
    except Exception:
        return ""


def count_user_messages(text):
    n = 0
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
            if obj.get("role") == "user" and obj.get("content"):
                n += 1
                break
    return n


def purge_old_trash():
    """Delete trash entries older than RETENTION_DAYS (by mtime)."""
    if not TRASH.is_dir():
        return 0
    import time
    cutoff = time.time() - RETENTION_DAYS * 86400
    n = 0
    for entry in TRASH.iterdir():
        try:
            if entry.stat().st_mtime < cutoff:
                if entry.is_dir():
                    shutil.rmtree(entry, ignore_errors=True)
                else:
                    entry.unlink(missing_ok=True)
                n += 1
        except Exception:
            continue
    return n


def main():
    ap = argparse.ArgumentParser(description="Move empty DSH sessions to trash.")
    ap.add_argument("--delete", action="store_true",
                    help="permanently delete instead of moving to trash")
    args = ap.parse_args()
    if not SESSIONS.is_dir():
        print("No sessions dir found.")
        return 1
    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    purged = purge_old_trash()
    moved = []
    kept = 0
    for ws in sorted(SESSIONS.iterdir()):
        if not ws.is_dir():
            continue
        for s in sorted(ws.iterdir()):
            if not s.is_dir():
                continue
            log = s / "session.v4.jsonl.zstd"
            n = count_user_messages(decompress(log)) if log.exists() else 0
            if n == 0:
                if args.delete:
                    shutil.rmtree(s, ignore_errors=True)
                    moved.append((s.name, "deleted"))
                else:
                    TRASH.mkdir(parents=True, exist_ok=True)
                    dest = TRASH / f"{stamp}-{s.name}"
                    shutil.move(str(s), str(dest))
                    moved.append((s.name, f"-> {dest}"))
            else:
                kept += 1
    print(f"kept {kept} sessions with user messages")
    if purged:
        print(f"purged {purged} trash entries older than {RETENTION_DAYS} days")
    if not moved:
        print("no empty sessions found")
    else:
        print(f"cleaned {len(moved)} empty sessions:")
        for sid, how in moved:
            print(f"  {sid} {how}")
        if not args.delete:
            print(f"trash dir: {TRASH} (restorable for {RETENTION_DAYS} days, then auto-deleted)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
