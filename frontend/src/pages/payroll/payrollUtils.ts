import type { LabelColor } from '../../components/Label'
import type { PayrollRun, PayrollRunStatus } from '../../types'

export const RUN_STATUS: Record<PayrollRunStatus, { color: LabelColor; text: string }> = {
  draft: { color: 'default', text: 'Draft' },
  computing: { color: 'info', text: 'Computing' },
  computed: { color: 'warning', text: 'Computed' },
  failed: { color: 'error', text: 'Failed' },
  approved: { color: 'success', text: 'Locked' },
}

/** "2026-11-01" → "2026-11". */
export function periodKey(period: string) {
  return period.slice(0, 7)
}

/** Month after the latest run, else the current month, as "YYYY-MM". */
export function defaultNewPeriod(runs: PayrollRun[], today = new Date()) {
  const latest = runs.map((r) => periodKey(r.period)).sort().at(-1)
  if (!latest) return `${today.getFullYear()}-${String(today.getMonth() + 1).padStart(2, '0')}`
  const [y, m] = latest.split('-').map(Number)
  const next = new Date(y!, m!, 1)
  return `${next.getFullYear()}-${String(next.getMonth() + 1).padStart(2, '0')}`
}

export function computeProgress(run: PayrollRun) {
  const { total, computed, errors } = run.progress
  return total > 0 ? Math.min(100, ((computed + errors) / total) * 100) : 0
}
