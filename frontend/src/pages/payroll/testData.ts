import { vi } from 'vitest'
import type { PayrollRun, PayrollSummary } from '../../types'

export function makeRun(overrides: Partial<PayrollRun> = {}): PayrollRun {
  return {
    id: 7,
    period: '2026-11-01',
    label: 'November 2026',
    financial_year: '2026-27',
    status: 'computed',
    needs_recompute: false,
    progress: { total: 3, computed: 3, errors: 0 },
    computed_at: '2026-12-01T10:00:00Z',
    approved_at: null,
    prepared_by: { id: 99, name: 'Hema HR' },
    approved_by: null,
    statutory_rule_set: { id: 1, version: 1, financial_year: '2026-27', unverified: true },
    totals: { gross: '300000.0', deductions: '30000.0', net_pay: '270000.0', employer_cost: '320000.0' },
    can: { compute: true, approve: false, destroy: true, edit_inputs: true, reconcile: true },
    ...overrides,
  }
}

export const SUMMARY: PayrollSummary = {
  totals: { employees: 3, gross: '300000.0', deductions: '30000.0', net_pay: '270000.0', employer_cost: '320000.0', errors: 0 },
  by_department: [{ name: 'Engineering', employees: 3, gross: '300000.0', net_pay: '270000.0', employer_cost: '320000.0' }],
  by_country: [{ name: 'IN', employees: 3, gross: '300000.0', net_pay: '270000.0', employer_cost: '320000.0' }],
  by_component: [{ code: 'BASIC', name: 'Basic', kind: 'earning', amount: '120000.0' }],
  variances: [{ employee_id: 1, employee_code: 'E001', name: 'Asha Rao', previous_net_pay: null, net_pay: '90000.0', change_percent: null, reason: 'not in October 2026' }],
}

type Route = [RegExp, unknown] | [RegExp, unknown, number]

/** Mocks fetch, answering by the first route whose pattern matches "METHOD url". */
export function mockApi(routes: Route[]) {
  return vi.spyOn(globalThis, 'fetch').mockImplementation(async (input, init) => {
    const url = typeof input === 'string' ? input : input instanceof URL ? input.href : input.url
    const key = `${init?.method ?? 'GET'} ${url}`
    const route = routes.find(([re]) => re.test(key))
    if (!route) return new Response(JSON.stringify({ error: `unmocked ${key}` }), { status: 404 })
    const [, body, status = 200] = route
    return new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } })
  })
}
