/**
 * dsh-kb-match — kb_match tool for the DSH TUI.
 * Matches fingerprints (ports, product, CVE, keywords) against the local
 * Fujiang CVE/PoC knowledge base and returns ranked candidates.
 * Scoring (from dsh-prompt-custom docs): port 40, product 30, CVE 20,
 * keyword 20, severity 5.
 *
 * Knowledge base files live in ~/.dsh/skills/kb-* (symlinks to the
 * prompt-custom plugin's knowledge dirs). Each entry is a Markdown file
 * with YAML frontmatter: title, cve, severity, cvss, product, versions,
 * ports, keywords.
 */

import { readdirSync, readFileSync, existsSync } from 'node:fs'
import { homedir } from 'node:os'
import { join, extname } from 'node:path'

export const name = 'dsh-kb-match'

export const inject = ['tools']

const SKILLS_DIR = join(homedir(), '.dsh', 'skills')
const KB_PREFIX = 'kb-'

const SEVERITY_BONUS = {
  critical: 5,
  high: 4,
  medium: 3,
  low: 2,
  info: 1,
}

function parseFrontmatter(text) {
  const m = text.match(/^---\r?\n([\s\S]*?)\r?\n---/)
  if (!m) return {}
  const out = {}
  const lines = m[1].split(/\r?\n/)
  let currentKey = null
  for (const line of lines) {
    const kv = line.match(/^([A-Za-z0-9_-]+):\s*(.*)$/)
    if (kv) {
      currentKey = kv[1]
      const val = kv[2].trim()
      if (val.startsWith('[') && val.endsWith(']')) {
        out[currentKey] = val.slice(1, -1).split(',').map((s) => s.trim().replace(/^['"]|['"]$/g, '')).filter(Boolean)
      } else if (val) {
        out[currentKey] = val.replace(/^['"]|['"]$/g, '')
      } else {
        out[currentKey] = []
      }
      continue
    }
    const item = line.match(/^\s*-\s*(.+)$/)
    if (item && currentKey) {
      if (!Array.isArray(out[currentKey])) out[currentKey] = []
      out[currentKey].push(item[1].trim().replace(/^['"]|['"]$/g, ''))
    }
  }
  return out
}

function toArray(v) {
  if (Array.isArray(v)) return v.map(String)
  if (v === undefined || v === null || v === '') return []
  return [String(v)]
}

function toNumberArray(v) {
  return toArray(v).map((s) => Number.parseInt(s, 10)).filter((n) => Number.isFinite(n))
}

function loadEntries() {
  const entries = []
  if (!existsSync(SKILLS_DIR)) return entries
  for (const dir of readdirSync(SKILLS_DIR, { withFileTypes: true })) {
    if (!dir.isDirectory() && !dir.isSymbolicLink()) continue
    if (!dir.name.startsWith(KB_PREFIX)) continue
    const catDir = join(SKILLS_DIR, dir.name)
    let files = []
    try {
      files = readdirSync(catDir, { withFileTypes: true })
    } catch {
      continue
    }
    for (const f of files) {
      if (!f.isFile() || extname(f.name).toLowerCase() !== '.md') continue
      const filePath = join(catDir, f.name)
      let text = ''
      try {
        text = readFileSync(filePath, 'utf8')
      } catch {
        continue
      }
      const fm = parseFrontmatter(text)
      entries.push({
        category: dir.name,
        file: f.name,
        title: fm.title || f.name,
        cve: fm.cve || '',
        severity: String(fm.severity || '').toLowerCase(),
        cvss: fm.cvss || '',
        product: fm.product || '',
        versions: toArray(fm.versions),
        ports: toNumberArray(fm.ports),
        keywords: toArray(fm.keywords).map((s) => s.toLowerCase()),
      })
    }
  }
  return entries
}

function scoreEntry(entry, { ports, product, cve, keywords }) {
  let score = 0
  const reasons = []
  const inputPorts = new Set(ports)
  const portHit = entry.ports.filter((p) => inputPorts.has(p))
  if (portHit.length > 0) {
    score += 40
    reasons.push(`port ${portHit.join(',')}`)
  }
  const prod = (product || '').toLowerCase()
  if (prod && entry.product && entry.product.toLowerCase().includes(prod)) {
    score += 30
    reasons.push(`product ${entry.product}`)
  }
  if (cve && entry.cve && entry.cve.toLowerCase() === cve.toLowerCase()) {
    score += 20
    reasons.push(`cve ${entry.cve}`)
  }
  const kwHits = keywords.filter((k) => entry.keywords.includes(k.toLowerCase()))
  if (kwHits.length > 0) {
    score += 20
    reasons.push(`keyword ${kwHits.join(',')}`)
  }
  const sev = SEVERITY_BONUS[entry.severity] || 0
  score += sev
  return { score, reasons }
}

export function apply(ctx) {
  ctx.tools.register({
    name: 'kb_match',
    description: 'Match fingerprints (ports, product, CVE, keywords) against the local CVE/PoC knowledge base and return ranked candidates with matching reasons.',
    parameters: {
      type: 'object',
      properties: {
        ports: { type: 'array', items: { type: 'integer' }, description: 'Open ports observed on the target, e.g. [8080, 8443]' },
        product: { type: 'string', description: 'Product or service name, e.g. Apache, Exchange, Jenkins' },
        cve: { type: 'string', description: 'CVE id if known, e.g. CVE-2021-41773' },
        keywords: { type: 'array', items: { type: 'string' }, description: 'Keywords, e.g. ["rce", "traversal"]' },
      },
    },
    output: {
      schema: { type: 'string' },
      render: (_args, value) => [{ type: 'text', text: typeof value === 'string' ? value : 'ok' }],
    },
    timeoutMs: 30000,
    async execute(args) {
      const ports = Array.isArray(args.ports) ? args.ports.map((n) => Number.parseInt(n, 10)).filter(Number.isFinite) : []
      const product = typeof args.product === 'string' ? args.product : ''
      const cve = typeof args.cve === 'string' ? args.cve : ''
      const keywords = Array.isArray(args.keywords) ? args.keywords.map(String) : []
      if (ports.length === 0 && !product && !cve && keywords.length === 0) {
        return 'kb_match needs at least one of: ports, product, cve, keywords.'
      }
      const entries = loadEntries()
      if (entries.length === 0) {
        return 'No knowledge base entries found under ~/.dsh/skills/kb-*. Check the kb-* symlinks exist.'
      }
      const scored = entries
        .map((e) => ({ entry: e, ...scoreEntry(e, { ports, product, cve, keywords }) }))
        .filter((s) => s.score > 0)
        .sort((a, b) => b.score - a.score)
        .slice(0, 10)
      if (scored.length === 0) {
        return 'No matching CVE entries found for the given fingerprints.'
      }
      const lines = scored.map((s, i) => {
        const e = s.entry
        return `${i + 1}. [${s.score}] ${e.title} (${e.cve || 'no CVE'} | ${e.severity || 'n/a'} | ${e.category}) — matched: ${s.reasons.join('; ')}`
      })
      return `Matched ${scored.length} candidate(s) from ${entries.length} entries:\n${lines.join('\n')}`
    },
  })
}
