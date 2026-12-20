import type { CostMonth } from './types'

export const SERIES = [
  { key: 'net', label: 'Net pay' },
  { key: 'tax', label: 'Taxes (TDS, PT)' },
  { key: 'statutory', label: 'PF & ESI' },
  { key: 'other', label: 'Gratuity & other' },
] as const
export type Key = (typeof SERIES)[number]['key']
export type Row = { label: string; period: string; total: number } & Record<Key, number | null>

/**
 * What each month's payroll cost is made of: net pay to employees, taxes withheld, PF and ESI
 * (employee + employer), and the rest (gratuity, other deductions). The stack totals employer cost.
 */
export function toRows(months: CostMonth[]): Row[] {
  return months.map((m) => {
    if (!m.statutory) return { label: m.label, period: m.period, total: 0, net: null, tax: null, statutory: null, other: null }
    const s = m.statutory
    const n = (v: string | undefined) => Number(v ?? 0)
    const pfEsi = n(s.PF_EE) + n(s.PF_ER) + n(s.ESI_EE) + n(s.ESI_ER)
    const employerOther = n(m.employer_contributions) - n(s.PF_ER) - n(s.ESI_ER)
    return {
      label: m.label, period: m.period, total: n(m.employer_cost),
      net: n(m.net_pay), tax: n(m.taxes), statutory: pfEsi, other: employerOther + n(m.other_deductions),
    }
  })
}
