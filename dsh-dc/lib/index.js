/**
 * dsh-dc — export the latest DSH session messages from inside the TUI,
 * without the model. /dc 1 exports the last message to the clipboard,
 * /dc 5 the last five, /dc (no number) the whole latest session.
 * Default is clipboard only; append d to also save a .txt file
 * (/dc 1d, /dc d).
 *
 * The command targets the session that invoked it: the handler receives
 * the invoking agent whose id IS the session id (Agent.id: SessionId),
 * so it passes --session <id> and never guesses by mtime across
 * workspaces. If the agent id is unavailable it falls back to the
 * script's workspace-scoped lookup.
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

function runDc(raw, sessionId) {
  const arg = (raw || '').trim()
  let n = 0
  let save = false
  if (arg !== '') {
    const m = arg.match(/^(\d*)(d?)$/)
    if (!m) {
      return {
        kind: 'error',
        text: 'usage: /dc [N][d]  (N = number of last messages; omit N for the whole session; add d to also save a .txt file)',
      }
    }
    n = m[1] === '' ? 0 : Number.parseInt(m[1], 10)
    save = m[2] === 'd'
    if (!Number.isFinite(n) || n < 0) {
      return {
        kind: 'error',
        text: 'usage: /dc [N][d]  (N = number of last messages; omit N for the whole session; add d to also save a .txt file)',
      }
    }
  }
  const args = ['--clipboard', ...(sessionId ? ['--session', sessionId] : []), ...(save ? ['--save'] : []), ...(n > 0 ? ['--last', String(n)] : [])]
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
      description: 'Export latest session messages to clipboard (add d to also save a .txt file).',
      input: { hint: '[N][d]' },
      handler: (inv) => runDc(inv.rawInput, inv.agent?.id),
    })
  })
}
