/**
 * dsh-dc — export the latest DSH session messages from inside the TUI,
 * without the model. /dc 1 exports the last message, /dc 5 the last five,
 * /dc (no number) the whole latest session. The text goes straight to the
 * clipboard (termux-clipboard-set, OSC 52 fallback) AND is saved to a .txt
 * file as a backup.
 *
 * The heavy lifting is done by ~/dsh-export.py (already tested). This
 * plugin only registers the slash command and shells out to it, so the
 * export runs as a plain local command, not an agent turn.
 *
 * Install (manual, avoids the `dsh plugin add` link: patch issue):
 *   1. Extract this package to ~/.dsh/profiles/pi/node_modules/dsh-dc/
 *      (real files, not a symlink).
 *   2. Add "dsh-dc" to the bundles array in
 *      ~/.dsh/profiles/pi/package.json  (dsh.profile.bundles).
 *   3. Restart the TUI, then run /dc 1.
 */

import { execFileSync } from 'node:child_process'
import { homedir } from 'node:os'
import { join } from 'node:path'

export const name = 'dsh-dc'

export const inject = []

const SCRIPT = join(homedir(), 'dsh-export.py')

function runDc(raw) {
  const arg = (raw || '').trim()
  let n = 0
  if (arg !== '') {
    n = Number.parseInt(arg, 10)
    if (!Number.isFinite(n) || n < 0) {
      return {
        kind: 'error',
        text: 'usage: /dc [N]  (N = number of last messages; omit N for the whole session)',
      }
    }
  }
  const args = ['--clipboard', ...(n > 0 ? ['--last', String(n)] : [])]
  try {
    const out = execFileSync('python3', [SCRIPT, ...args], {
      encoding: 'utf8',
      timeout: 60000,
    })
    return { kind: 'success', text: String(out).trim() }
  } catch (err) {
    const detail =
      (err && err.stdout ? String(err.stdout) : '') ||
      (err && err.message ? err.message : String(err))
    return { kind: 'error', text: `dc failed: ${detail}`.trim() }
  }
}

export function apply(ctx, config = {}) {
  ctx.inject(['commands'], (inner) => {
    inner.commands.register({
      name: 'dc',
      description: 'Export latest session messages to clipboard + .txt file (no model).',
      input: { hint: '[N]' },
      handler: ({ rawInput }) => runDc(rawInput),
    })
  })
}
