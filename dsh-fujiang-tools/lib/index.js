/**
 * dsh-fujiang-tools — pipeline_next, campaign_upsert, finding_upsert tools
 * for the DSH TUI. Fujiang workflow tools that web has but the TUI lacks.
 * Pure local file reads and writes under the vuln-report directory in the
 * DSH home, no network. No dependencies beyond Node builtins.
 *
 * pipeline_next: next step in the pentest workflow. Phases in order:
 * recon, fingerprint, match, verify, exploit, lateral, report.
 * campaign_upsert: log campaign progress (campaigns.json, keyed by name).
 * finding_upsert: record a confirmed vulnerability (findings.json, array).
 */

import { readFileSync, writeFileSync, existsSync, mkdirSync } from 'node:fs'
import { homedir } from 'node:os'
import { join } from 'node:path'

export const name = 'dsh-fujiang-tools'

export const inject = ['tools']

const REPORT_DIR = join(homedir(), '.dsh', 'vuln-report')
const PIPELINE_FILE = join(REPORT_DIR, 'pipeline-state.json')
const CAMPAIGNS_FILE = join(REPORT_DIR, 'campaigns.json')
const FINDINGS_FILE = join(REPORT_DIR, 'findings.json')

const PHASES = ['recon', 'fingerprint', 'match', 'verify', 'exploit', 'lateral', 'report']

const PHASE_GUIDE = {
  recon: {
    next: 'fingerprint',
    task: 'Discover live hosts, open ports and exposed services on the target.',
    tools: 'bash (nmap / masscan), read; skill kb-triage for triage guidance.',
  },
  fingerprint: {
    next: 'match',
    task: 'Identify product and version from banners and service responses.',
    tools: 'bash, kb_match with the observed ports and product names.',
  },
  match: {
    next: 'verify',
    task: 'Match fingerprints to CVE candidates and rank them.',
    tools: 'kb_match; skill kb-triage and the matching kb-* skill for details.',
  },
  verify: {
    next: 'exploit',
    task: 'Verify the CVE really applies: check the version range, read the PoC, run only a safe non-destructive probe.',
    tools: 'skill (kb-* entry for the PoC), read, bash.',
  },
  exploit: {
    next: 'lateral',
    task: 'Run the verified PoC or exploit and get a foothold.',
    tools: 'bash; subagent_fork if the exploit needs its own session.',
  },
  lateral: {
    next: 'report',
    task: 'Pivot from the foothold: escalate, move laterally, collect more assets.',
    tools: 'bash, subagent_fork, campaign_upsert to log new assets.',
  },
  report: {
    next: null,
    task: 'Workflow complete. Write up every confirmed finding and the campaign summary.',
    tools: 'finding_upsert for each confirmed vulnerability, campaign_upsert for the final summary.',
  },
}

function ensureDir() {
  mkdirSync(REPORT_DIR, { recursive: true })
}

function readJson(file, fallback) {
  try {
    if (!existsSync(file)) return fallback
    return JSON.parse(readFileSync(file, 'utf8'))
  } catch {
    return fallback
  }
}

function writeJson(file, data) {
  ensureDir()
  writeFileSync(file, JSON.stringify(data, null, 2) + '\n', 'utf8')
}

function nowIso() {
  return new Date().toISOString()
}

function pipelineNextExecute(args) {
  const phaseArg = typeof args.phase === 'string' ? args.phase.trim().toLowerCase() : ''
  const notes = typeof args.notes === 'string' ? args.notes : ''
  let current = 'recon'
  if (phaseArg) {
    if (!PHASES.includes(phaseArg)) {
      return `Unknown phase "${phaseArg}". Valid phases: ${PHASES.join(', ')}.`
    }
    current = phaseArg
  } else {
    const state = readJson(PIPELINE_FILE, {})
    if (typeof state.phase === 'string' && PHASES.includes(state.phase)) {
      current = state.phase
    }
  }
  const guide = PHASE_GUIDE[current]
  const entry = { phase: current, updated_at: nowIso() }
  if (notes) entry.notes = notes
  if (guide.next) {
    entry.next_phase = guide.next
    writeJson(PIPELINE_FILE, entry)
    const nextGuide = PHASE_GUIDE[guide.next]
    return [
      `Current phase: ${current}.`,
      `Next phase: ${guide.next}.`,
      `Do: ${nextGuide.task}`,
      `Use: ${nextGuide.tools}`,
      notes ? `Notes saved: ${notes}` : '',
    ].filter(Boolean).join('\n')
  }
  writeJson(PIPELINE_FILE, entry)
  return [
    `Current phase: ${current} (final phase).`,
    `Workflow complete. ${guide.task}`,
    `Use: ${guide.tools}`,
    notes ? `Notes saved: ${notes}` : '',
  ].filter(Boolean).join('\n')
}

function campaignUpsertExecute(args) {
  const name = typeof args.name === 'string' ? args.name.trim() : ''
  if (!name) return 'campaign_upsert needs a campaign name.'
  const asset = typeof args.asset === 'string' ? args.asset : ''
  const phase = typeof args.phase === 'string' ? args.phase.trim().toLowerCase() : ''
  const note = typeof args.note === 'string' ? args.note : ''
  if (phase && !PHASES.includes(phase)) {
    return `Unknown phase "${phase}". Valid phases: ${PHASES.join(', ')}.`
  }
  const campaigns = readJson(CAMPAIGNS_FILE, {})
  const existing = (campaigns && typeof campaigns === 'object' && !Array.isArray(campaigns) && campaigns[name]) || {}
  const record = { ...existing, name, updated_at: nowIso() }
  if (asset) record.asset = asset
  if (phase) record.phase = phase
  if (note) {
    const notes = Array.isArray(existing.notes) ? existing.notes : []
    notes.push({ at: nowIso(), text: note })
    record.notes = notes
  }
  campaigns[name] = record
  writeJson(CAMPAIGNS_FILE, campaigns)
  const lines = [
    `Campaign "${name}" saved.`,
    `asset: ${record.asset || '(not set)'}`,
    `phase: ${record.phase || '(not set)'}`,
    `notes: ${Array.isArray(record.notes) ? record.notes.length : 0} entries`,
    note ? `latest note: ${note}` : '',
  ]
  return lines.filter(Boolean).join('\n')
}

function findingUpsertExecute(args) {
  const title = typeof args.title === 'string' ? args.title.trim() : ''
  if (!title) return 'finding_upsert needs a title.'
  const finding = {
    title,
    cve: typeof args.cve === 'string' ? args.cve : '',
    severity: typeof args.severity === 'string' ? args.severity : '',
    target: typeof args.target === 'string' ? args.target : '',
    evidence: typeof args.evidence === 'string' ? args.evidence : '',
    recorded_at: nowIso(),
  }
  const findings = readJson(FINDINGS_FILE, [])
  const list = Array.isArray(findings) ? findings : []
  list.push(finding)
  writeJson(FINDINGS_FILE, list)
  return [
    `Finding recorded (#${list.length}).`,
    `title: ${finding.title}`,
    `cve: ${finding.cve || '(none)'}`,
    `severity: ${finding.severity || '(not set)'}`,
    `target: ${finding.target || '(not set)'}`,
    finding.evidence ? `evidence: ${finding.evidence}` : '',
  ].filter(Boolean).join('\n')
}

export function apply(ctx) {
  ctx.tools.register({
    name: 'pipeline_next',
    description: 'Return the next step in the pentest workflow. Phases in order: recon, fingerprint, match, verify, exploit, lateral, report. Give the current phase to advance from it, or omit it to continue from the stored phase.',
    parameters: {
      type: 'object',
      properties: {
        phase: { type: 'string', description: 'Current phase, e.g. "match". Omit to continue from the stored phase.' },
        notes: { type: 'string', description: 'Optional notes about the current phase, saved with the state.' },
      },
    },
    output: {
      schema: { type: 'string' },
      render: (_args, value) => [{ type: 'text', text: typeof value === 'string' ? value : 'ok' }],
    },
    timeoutMs: 15000,
    async execute(args) {
      return pipelineNextExecute(args)
    },
  })

  ctx.tools.register({
    name: 'campaign_upsert',
    description: 'Log campaign progress: create or update a campaign record by name with its target asset, current phase and a timestamped note.',
    parameters: {
      type: 'object',
      properties: {
        name: { type: 'string', description: 'Campaign name, e.g. "exchange-01".' },
        asset: { type: 'string', description: 'Target asset or host, e.g. an IP or hostname.' },
        phase: { type: 'string', description: 'Current workflow phase, e.g. "verify".' },
        note: { type: 'string', description: 'Progress note, appended with a timestamp.' },
      },
      required: ['name'],
    },
    output: {
      schema: { type: 'string' },
      render: (_args, value) => [{ type: 'text', text: typeof value === 'string' ? value : 'ok' }],
    },
    timeoutMs: 15000,
    async execute(args) {
      return campaignUpsertExecute(args)
    },
  })

  ctx.tools.register({
    name: 'finding_upsert',
    description: 'Record a confirmed vulnerability into the findings report: title, CVE, severity, target and evidence.',
    parameters: {
      type: 'object',
      properties: {
        title: { type: 'string', description: 'Short title of the vulnerability, e.g. "Apache path traversal RCE".' },
        cve: { type: 'string', description: 'CVE id if known, e.g. CVE-2021-41773.' },
        severity: { type: 'string', description: 'Severity, e.g. critical, high, medium, low.' },
        target: { type: 'string', description: 'Target asset or host the finding applies to.' },
        evidence: { type: 'string', description: 'Evidence: request, response, PoC output or screenshot path.' },
      },
      required: ['title'],
    },
    output: {
      schema: { type: 'string' },
      render: (_args, value) => [{ type: 'text', text: typeof value === 'string' ? value : 'ok' }],
    },
    timeoutMs: 15000,
    async execute(args) {
      return findingUpsertExecute(args)
    },
  })
}
