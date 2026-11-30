# dsh-dc

`/dc` — export the latest DSH session messages to a `.txt` file from inside
the TUI, without the model running a turn.

- `/dc 1` — last message only
- `/dc 5` — last 5 messages
- `/dc` — whole latest session

## How it works

The plugin only registers the slash command. The export itself is done by
`~/dsh-export.py` (the standalone script), which the command shells out to.
So the export is a plain local command: find the newest
`session.v4.jsonl.zstd`, decompress it, extract user/assistant text, write a
`.txt` file. No model call, no agent turn.

## Requirements

- `~/dsh-export.py` must exist (the export script).
- zstd for decompression: `pkg install zstd` or `pip install zstandard`.

## Install (manual — avoids the `dsh plugin add` link: patch issue)

1. Extract this package so the files land at
   `~/.dsh/profiles/pi/node_modules/dsh-dc/` (real files, not a symlink).
2. Back up pi's package.json, then add `"dsh-dc"` to the `dsh.profile.bundles`
   array in `~/.dsh/profiles/pi/package.json`.
3. Check it loads: `dsh --profile pi --dump-config | grep -i "dsh-dc"`.
   If DSH reports `entry "dsh-dc" not found`, remove the `dsh.bundle.patch`
   line from this package's `package.json` and retry (the command needs no
   patch rows, only the JS entry).
4. Restart the TUI (`dsh pi`), then run `/dc 1`.
