#!/usr/bin/env python3
"""Export a DSH session to a .txt file WITHOUT involving the model.
Reads ~/.dsh/sessions/<workspace>/session-<uuid>/session.v4.jsonl.zstd,
decompresses (zstd), extracts user/assistant text, writes a .txt file.

Usage (in Termux):
  python3 ~/dsh-export.py --clipboard                 # latest session, whole conversation -> clipboard
  python3 ~/dsh-export.py --clipboard --last 1        # latest session, last 1 message -> clipboard
  python3 ~/dsh-export.py --clipboard --save --last 1 # ... and also save a .txt file
  python3 ~/dsh-export.py --session <id> --clipboard  # a specific session (uuid prefix)
  python3 ~/dsh-export.py --out ~/a.txt --save        # write to a chosen path

Default is clipboard only; a .txt file is written only with --save.
Needs zstd: `pkg install zstd` OR `pip install zstandard` (one of them).
For --clipboard: `termux-clipboard-set` (Termux:API) or a terminal that
understands OSC 52.

The session file is written with a delay after the assistant finishes a
turn, so if the last message is from the user the reply may not be in
the file yet. The script waits (up to 15 s) for an assistant message to
become last before exporting, so /dc 1 copies the reply, not the prompt.
Use --no-wait to skip that.
"""
import argparse
import base64
import contextlib
import datetime
import glob
import io
import json
import os
import re
import subprocess
import sys
import time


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


def find_latest_session(cwd=None):
    """Newest session, preferring the current directory's workspace.

    The script runs as a child of the TUI, so os.getcwd() is the directory
    the user launched `dsh pi` from — the same workspace dsh-pi-c uses.
    A global latest-by-mtime can pick a session from another workspace
    (another conversation); scoping to this workspace first prevents that.
    Falls back to the global newest when this workspace has no sessions.
    """
    root = os.path.expanduser("~/.dsh/sessions")
    ws_dir = os.path.join(root, project_key(cwd or os.getcwd()))
    candidates = []
    if os.path.isdir(ws_dir):
        candidates = glob.glob(
            os.path.join(ws_dir, "session-*/session.v4.jsonl.zstd")
        )
    if not candidates:
        candidates = glob.glob(
            os.path.join(root, "*/session-*/session.v4.jsonl.zstd")
        )
    if not candidates:
        return None
    return max(candidates, key=os.path.getmtime)


def find_session_by_id(sid):
    pattern = os.path.expanduser(
        "~/.dsh/sessions/*/session-%s/session.v4.jsonl.zstd" % sid
    )
    files = glob.glob(pattern)
    if not files:
        pattern2 = os.path.expanduser(
            "~/.dsh/sessions/*/*%s*/session.v4.jsonl.zstd" % sid
        )
        files = glob.glob(pattern2)
    return files[0] if files else None


def decompress(path):
    # Try python zstandard first, then the zstd CLI.
    try:
        import zstandard as zstd

        with open(path, "rb") as f:
            dctx = zstd.ZstdDecompressor()
            return dctx.stream_reader(f).read().decode("utf-8", errors="replace")
    except ImportError:
        pass
    except Exception as e:
        print("zstandard module failed: %s" % e, file=sys.stderr)
    try:
        out = subprocess.run(["zstd", "-dc", path], capture_output=True, check=True)
        return out.stdout.decode("utf-8", errors="replace")
    except FileNotFoundError:
        print(
            "ERROR: neither python 'zstandard' nor the 'zstd' command is available.",
            file=sys.stderr,
        )
        print(
            "Install one:  pkg install zstd   OR   pip install zstandard",
            file=sys.stderr,
        )
        sys.exit(1)
    except subprocess.CalledProcessError:
        # Let the caller decide: a truncated file mid-write looks the same
        # as a corrupt file. The caller retries briefly, then reports.
        raise


def extract_text(content):
    """Extract plain text from a message content (str or list of blocks)."""
    if isinstance(content, str):
        return content
    if isinstance(content, list):
        parts = []
        for b in content:
            if isinstance(b, str):
                parts.append(b)
            elif isinstance(b, dict):
                if b.get("type") == "reasoning":
                    continue  # model thinking, not the reply text
                if isinstance(b.get("text"), str) and b["text"]:
                    parts.append(b["text"])
                elif b.get("type") == "tool_use":
                    parts.append(
                        "[调用工具: %s]"
                        % (b.get("name") or b.get("tool") or "?")
                    )
        return "\n".join(parts)
    return ""


def message_from_event(ev):
    """Return (role, text, ts) if this event is a chat message, else None."""
    if not isinstance(ev, dict):
        return None
    candidates = [ev]
    for key in ("message", "data", "event", "payload"):
        if isinstance(ev.get(key), dict):
            candidates.append(ev[key])
    # Assistant events nest the message one level deeper: data.message
    # (user events put it at message). Include those too.
    for key in ("message", "data", "event", "payload"):
        sub = ev.get(key)
        if isinstance(sub, dict) and isinstance(sub.get("message"), dict):
            candidates.append(sub["message"])
    for obj in candidates:
        role = obj.get("role")
        if role in ("user", "assistant") and "content" in obj:
            text = extract_text(obj.get("content"))
            if text.strip():
                # Skip auto-generated compaction checkpoints injected as
                # user messages; they are not real conversation turns.
                if text.lstrip().startswith(
                    "This is an automatically generated checkpoint"
                ) or "<compacted-summary>" in text:
                    continue
                ts = (
                    obj.get("timestamp")
                    or obj.get("createdAt")
                    or ev.get("timestamp")
                    or ev.get("createdAt")
                    or ""
                )
                return (role, text, ts)
    return None


def read_messages(path):
    """Decompress the session file and extract (role, text, ts) messages."""
    text = decompress(path)
    messages = []
    for line in text.splitlines():
        line = line.strip()
        if not line:
            continue
        try:
            ev = json.loads(line)
        except Exception:
            continue
        m = message_from_event(ev)
        if m:
            messages.append(m)
    return messages


def wait_for_reply(path, messages, timeout=15.0, interval=0.5, settle=5.0):
    """If the last message is from the user, the assistant's reply may not
    be persisted yet (DSH writes the session file with a delay after the
    turn ends). Poll until an assistant message becomes last, the file
    stops changing for `settle` seconds, or `timeout` elapses.
    Returns the (possibly updated) message list.
    """
    if not messages or messages[-1][0] != "user":
        return messages

    def fingerprint():
        try:
            st = os.stat(path)
            return (st.st_mtime_ns, st.st_size)
        except OSError:
            return None

    last_fp = fingerprint()
    unchanged_for = 0.0
    start = time.monotonic()
    while time.monotonic() - start < timeout:
        time.sleep(interval)
        cur_fp = fingerprint()
        if cur_fp != last_fp:
            last_fp = cur_fp
            unchanged_for = 0.0
            try:
                with contextlib.redirect_stderr(io.StringIO()):
                    fresh = read_messages(path)
            except BaseException:
                continue
            if fresh:
                messages = fresh
                if messages[-1][0] == "assistant":
                    return messages
        else:
            unchanged_for += interval
            if unchanged_for >= settle and time.monotonic() - start >= settle:
                break
    return messages


def copy_to_clipboard(text):
    """Copy text to the Termux clipboard. Returns the method used, or None."""
    # termux-clipboard-set (Termux:API) first.
    try:
        p = subprocess.run(
            ["termux-clipboard-set"],
            input=text.encode("utf-8"),
            capture_output=True,
            timeout=10,
        )
        if p.returncode == 0:
            return "termux-clipboard-set"
    except FileNotFoundError:
        pass
    except Exception:
        pass
    # Fallback: OSC 52 straight to the terminal.
    try:
        b64 = base64.b64encode(text.encode("utf-8")).decode("ascii")
        seq = "\x1b]52;c;%s\x07" % b64
        with open("/dev/tty", "w") as tty:
            tty.write(seq)
            tty.flush()
        return "osc52"
    except Exception:
        return None


def main():
    ap = argparse.ArgumentParser(
        description="Export a DSH session to .txt without the model."
    )
    ap.add_argument(
        "--last",
        type=int,
        default=0,
        help="export only the last N messages (0 = whole session)",
    )
    ap.add_argument(
        "--session",
        default="",
        help="session id (uuid prefix) to export; default = latest",
    )
    ap.add_argument(
        "--out", default="", help="output file; default = ~/dsh-export-<id>-<date>.txt"
    )
    ap.add_argument(
        "--clipboard",
        action="store_true",
        help="copy the exported text to the clipboard",
    )
    ap.add_argument(
        "--save",
        action="store_true",
        help="also save the exported text to a .txt file (default: clipboard only)",
    )
    ap.add_argument(
        "--cwd",
        default="",
        help="workspace directory to prefer; default = current directory",
    )
    ap.add_argument(
        "--no-wait",
        action="store_true",
        help="do not wait for a pending assistant reply to be persisted",
    )
    args = ap.parse_args()

    path = find_session_by_id(args.session) if args.session else find_latest_session(args.cwd or None)
    if not path:
        print(
            "ERROR: no DSH session file found under ~/.dsh/sessions/",
            file=sys.stderr,
        )
        sys.exit(1)
    sid = os.path.basename(os.path.dirname(path)).replace("session-", "", 1)
    print("session:", path)

    messages = None
    last_err = None
    for _attempt in range(6):
        try:
            messages = read_messages(path)
            break
        except SystemExit:
            raise
        except BaseException as e:
            last_err = e
            time.sleep(0.5)
    if messages is None:
        print(
            "ERROR: could not decompress session file %s: %s" % (path, last_err),
            file=sys.stderr,
        )
        sys.exit(1)
    if not args.no_wait:
        messages = wait_for_reply(path, messages)

    if not messages:
        print(
            "ERROR: no user/assistant messages found in this session file.",
            file=sys.stderr,
        )
        print(
            "The v4 event format may differ; decompress a few lines and send them for a fix.",
            file=sys.stderr,
        )
        sys.exit(1)

    if args.last and args.last > 0:
        messages = messages[-args.last :]

    now = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    out = args.out or os.path.expanduser(
        "~/dsh-export-%s-%s.txt" % (sid[:8], now)
    )
    role_name = {"user": "用户", "assistant": "助手"}
    lines = [
        "分享自 DeepSeek Harness",
        "",
        "会话 %s · %s" % (sid, now),
        "",
        "---",
        "",
    ]
    for role, content, ts in messages:
        lines.append("%s · %s" % (role_name.get(role, role), ts if ts else ""))
        lines.append("")
        lines.append(content)
        lines.append("")
        lines.append("---")
        lines.append("")
    if args.save:
        with open(out, "w", encoding="utf-8") as f:
            f.write("\n".join(lines))
        print("wrote %d messages to %s" % (len(messages), out))
    if args.clipboard:
        method = copy_to_clipboard("\n".join(lines))
        if method:
            print("copied %d messages to clipboard via %s" % (len(messages), method))
        else:
            print(
                "WARNING: clipboard copy failed (no termux-clipboard-set, no /dev/tty).",
                file=sys.stderr,
            )


if __name__ == "__main__":
    main()
