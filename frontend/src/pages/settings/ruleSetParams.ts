import type { LabelColor } from '../../components/Label'
import type { StatutoryRuleSet } from '../../types'

export const STATUS_COLOR: Record<StatutoryRuleSet['status'], LabelColor> = { draft: 'default', active: 'success', retired: 'secondary' }

export const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']

/** Shape of an India rule set (backend/config/statutory/india_rule_set.schema.json). */
export interface PtState {
  frequency: 'monthly' | 'half_yearly'
  slabs: { from: number; to: number | null; amount: number }[]
  february_amount?: number | null
  deduct_in_months?: number[]
  annual_cap?: number | null
}

export interface RegimeParams {
  standard_deduction: number
  slabs: { upto: number | null; rate: number }[]
  rebate: { income_limit: number; max_rebate: number; marginal_relief: boolean }
  surcharge: { above: number; rate: number }[]
  hra_exemption?: boolean
  professional_tax_deduction?: boolean
  employee_pf_in_80c?: boolean
}

export interface CategoryParams {
  label: string
  limit: number | null
  regimes: ('new' | 'old')[]
  reduces?: 'deductions' | 'income'
}

export interface IndiaParams {
  unverified?: boolean
  source_notes?: string
  proration: { basis: 'calendar' | 'fixed_30' }
  pf: { employee_rate: number; employer_rate: number; eps_rate: number; wage_ceiling: number; contribute_on_actual_wage: boolean }
  esi: { employee_rate: number; employer_rate: number; gross_ceiling: number }
  gratuity: { rate: number }
  professional_tax: Record<string, PtState>
  income_tax: {
    cess_rate: number
    regimes: { new: RegimeParams; old: RegimeParams }
    declaration_categories: Record<string, CategoryParams>
    hra: { metro_rate: number; non_metro_rate: number; hra_component: string; salary_components: string[] }
  }
}

const unescape = (token: string) => token.replace(/~1/g, '/').replace(/~0/g, '~')
const escape = (token: string) => token.replace(/~/g, '~0').replace(/\//g, '~1')

/** JSON pointer for a list of keys: ['pf', 'employee_rate'] → "/pf/employee_rate". */
export function pointer(...keys: (string | number)[]) {
  return keys.map((k) => `/${escape(String(k))}`).join('')
}

function tokens(path: string) {
  return path.split('/').slice(1).map(unescape)
}

export function getAt(obj: unknown, path: string): unknown {
  let cur: unknown = obj
  for (const t of tokens(path)) {
    if (cur === null || typeof cur !== 'object') return undefined
    cur = (cur as Record<string, unknown>)[t]
  }
  return cur
}

/** Immutable set; `undefined` removes the key (or array element). */
export function setAt<T>(obj: T, path: string, value: unknown): T {
  const [head, ...rest] = tokens(path)
  if (head === undefined) return value as T
  const restPath = rest.map((t) => `/${escape(t)}`).join('')
  if (Array.isArray(obj)) {
    const copy = [...obj]
    const i = Number(head)
    if (rest.length === 0 && value === undefined) copy.splice(i, 1)
    else copy[i] = setAt(copy[i], restPath, value)
    return copy as T
  }
  const copy = { ...((obj ?? {}) as Record<string, unknown>) }
  if (rest.length === 0 && value === undefined) delete copy[head]
  else copy[head] = setAt(copy[head], restPath, value)
  return copy as T
}

/** Splits the API's "/pf/employee_rate: message" strings into pointer → message. */
export function pointerErrors(messages: string[]): Record<string, string> {
  const out: Record<string, string> = {}
  for (const m of messages) {
    const match = /^(\/[^:]*): (.*)$/.exec(m)
    if (match) out[match[1]!] = out[match[1]!] ? `${out[match[1]!]}; ${match[2]}` : match[2]!
  }
  return out
}

/** True when an error pointer sits at or below a path (for flagging tabs). */
export function hasErrorUnder(errors: Record<string, string>, prefix: string) {
  return Object.keys(errors).some((p) => p === prefix || p.startsWith(`${prefix}/`))
}

export function formatValue(v: unknown) {
  if (v === undefined) return '—'
  if (v === null) return 'none'
  if (typeof v === 'object') return JSON.stringify(v)
  return String(v)
}
