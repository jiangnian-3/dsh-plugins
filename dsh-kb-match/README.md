# dsh-kb-match

`kb_match` tool for the DSH TUI. Matches fingerprints (ports, product, CVE,
keywords) against the local Fujiang CVE/PoC knowledge base and returns ranked
candidates. Same scoring as dsh-prompt-custom: port 40, product 30, CVE 20,
keyword 20, severity 5.

## Install

Extract this package to `~/.dsh/profiles/pi/node_modules/dsh-kb-match/` (real
files, not a symlink), then add `dsh-kb-match` to the bundles array in
`~/.dsh/profiles/pi/package.json` (`dsh.profile.bundles`). Restart the TUI.

## Use

The model calls `kb_match` with any of: `ports` (e.g. `[8080]`), `product`
(e.g. `Apache`), `cve` (e.g. `CVE-2021-41773`), `keywords` (e.g. `["rce"]`).
It reads `~/.dsh/skills/kb-*/` Markdown files, scores them, and returns the
top 10 with matching reasons.

## Notes

- Pure local read, no network. No dependencies beyond Node builtins.
- If no entries are found, check the `kb-*` symlinks exist under
  `~/.dsh/skills/`.
