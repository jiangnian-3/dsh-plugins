# dsh-fujiang-tools

`pipeline_next`, `campaign_upsert` and `finding_upsert` tools for the DSH
TUI. These are the Fujiang workflow tools that web has but the TUI lacks.
State is kept in local JSON files under `~/.dsh/vuln-report/`, the same
location the Fujiang docs use for campaigns.

## Install

Extract this package to `~/.dsh/profiles/pi/node_modules/dsh-fujiang-tools/`
(real files, not a symlink), then add `dsh-fujiang-tools` to the bundles
array in `~/.dsh/profiles/pi/package.json` (`dsh.profile.bundles`). Restart
the TUI.

Note: the tarball contains a top-level `dsh-fujiang-tools/` directory, so
after extracting into `node_modules/dsh-fujiang-tools/` move the files up
one level if you see a nested `dsh-fujiang-tools/dsh-fujiang-tools/` folder.

## Use

- `pipeline_next` — next step in the pentest workflow. Phases in order:
  recon, fingerprint, match, verify, exploit, lateral, report. Call with
  `phase` (e.g. `"match"`) to advance from there, or with no phase to
  continue from the stored phase. State lives in
  `~/.dsh/vuln-report/pipeline-state.json`.
- `campaign_upsert` — log campaign progress. `name` is required;
  `asset`, `phase` and `note` are optional. Notes are appended with a
  timestamp. Data lives in `~/.dsh/vuln-report/campaigns.json`, keyed by
  campaign name.
- `finding_upsert` — record a confirmed vulnerability. `title` is
  required; `cve`, `severity`, `target` and `evidence` are optional.
  Findings append to `~/.dsh/vuln-report/findings.json`.

## Notes

- Pure local file reads and writes, no network. No dependencies beyond
  Node builtins.
- All three files and directories are created on first use.
