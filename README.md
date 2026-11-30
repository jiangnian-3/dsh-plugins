# dsh-plugins

Useful DSH plugins and Termux tools built for DeepSeek Harness (fan56 `pi` profile). All DSH plugins are ESM, Node builtins only, no extra dependencies.

## DSH plugins (install into the `pi` profile)

| Plugin | What it does |
|---|---|
| `dsh-kb-match` | `kb_match` tool: search 176 Fujiang KB entries by port / product / CVE / keyword, weighted top 10. |
| `dsh-fujiang-tools` | `pipeline_next` (recon → fingerprint → match → verify → exploit → lateral → report), `campaign_upsert`, `finding_upsert`. Local file state under `~/.dsh/vuln-report/`. |
| `dsh-dc` | `/dc [N]` slash command: export the latest session (or last N messages) to a `.txt` file **and** straight to the clipboard via `termux-clipboard-set` (OSC 52 fallback). Needs `dsh-export.py`. |

Install one (local path, so it lands in both `dependencies` and `bundles`):

```
dsh plugin --profile pi add ./dsh-kb-match
dsh plugin --profile pi add ./dsh-fujiang-tools
dsh plugin --profile pi add ./dsh-dc
```

## Termux scripts

| Script | What it does |
|---|---|
| `dsh-export.py` | Export a DSH session to `.txt` without the model. `--last N`, `--session <id>`, `--clipboard`. Needs `zstd` or python `zstandard`. |
| `dsh-pi-pick.py` | Session picker for fan56: lists all sessions with titles, Up/Down + Enter resumes via `dsh --profile pi --resume <id>`. Customized from SKzrui/DSH-CLI's `listSessions`/`pickSession`. |
| `dsh-pi-c.py` | `dsh pi -c`: resume the newest session in the current directory (dcli `projectKey` workspace mapping, fan56 `--resume`). Falls back to newest overall. |
| `dsh-clean-empty.py` | Move sessions with zero user messages to `~/.dsh/history-purge/trash/` (30-day retention, auto-purged on run). `--delete` permanently deletes instead. |
| `dsh-install-six.sh` | One-click install of six DSH plugins into the `pi` profile (modlens, dsh-session-tools, dsh-skills-anywhere, dsh-kb-match, dsh-fujiang-tools, dsh-dc), sequential with lock handling. |
| `re-install-all.sh` | One-click install of the Web RE / APK RE gap: mitmproxy, frida-tools + objection, android-re-mcp[all], openjdk-17, jadx-headless-mcp, Android RE skill, dsh-security. Logs to `~/re-install-all.log`. |

Shortcut wiring (add to `~/.bashrc`):

```bash
dsh() { if [ "$1" = "pi" ] && [ "$2" = "-c" ]; then shift 2; python3 ~/dsh-pi-c.py "$@"; elif [ "$1" = "pi" ] && [ "$2" = "s" ]; then shift 2; python3 ~/dsh-pi-pick.py "$@"; else command dsh "$@"; fi; }
```

Then `dsh pi -c` resumes the latest session in the current directory, `dsh pi s` opens the picker.

## Notes

- fan56 resumes a specific session with `dsh --profile pi --resume <session-id>` (verified in `dsh-tui-pi` source, `src/index.ts` `parseResumeArg`).
- Sessions are grouped by working directory, not by profile; the store is `~/.dsh/sessions/<workspace>/`.
- Never install plugins by manual extraction into `node_modules` — pnpm prunes anything not in `package.json` dependencies on the next install. Always use `dsh plugin add <local-path>`.
