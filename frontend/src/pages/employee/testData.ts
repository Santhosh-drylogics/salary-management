import { vi } from 'vitest'
import type { Compensation, Employee, Statement } from '../../types'

export const employee: Employee = {
  id: 7, employee_code: 'EMP007', first_name: 'Asha', last_name: 'Rao', full_name: 'Asha Rao', email: 'asha@example.com',
  country_code: 'IN', active: true,
  department: { id: 1, name: 'Engineering', code: 'ENG' },
  designation: { id: 2, name: 'Engineer', level: 2 },
  statutory: {
    date_of_joining: '2024-04-01', date_of_leaving: null, pan: 'ABCDEXXXXF', bank_account_number: 'XXXXXXXX1234',
    uan: '100200300400', esi_number: null, ifsc: 'HDFC0001234', work_state: 'KA', work_state_name: 'Karnataka',
    pf_opted_out: false, tax_regime: 'new', pii_masked: true,
  },
  current_compensation: null,
}

export function compensation(overrides: Partial<Compensation> = {}): Compensation {
  return {
    id: 11, employee_id: 7, annual_ctc: '1200000.0', monthly_ctc: '100000.0', currency: 'INR', effective_from: '2026-04-01',
    status: 'pending', salary_structure: { id: 3, name: 'India standard', version: 1 },
    created_by: { id: 1, name: 'HR Admin User' }, approved_by: null, approved_at: null,
    ...overrides,
  }
}

export const statement: Statement = {
  annual_ctc: '1200000.0',
  rows: [{ code: 'BASIC', name: 'Basic', kind: 'earning', monthly: '40000.0', annual: '480000.0' }],
  totals: {
    gross: { monthly: '96276.0', annual: '1155312.0' },
    employer_contributions: { monthly: '3724.0', annual: '44688.0' },
    ctc: { monthly: '100000.0', annual: '1200000.0' },
    deductions: { monthly: '2008.33', annual: '24100.0' },
    net_pay: { monthly: '94267.67', annual: '1131212.0' },
  },
  tax: {
    regime: 'new', months_remaining: 12, projected: { taxable: '1155312.0' }, deductions: [],
    taxable_income: '1080312.0', annual_tax: '0.0', tds_so_far: '0.0', monthly_tds: '0.0',
  },
  trace: [],
  unverified: false,
}

type Route = { status?: number; body: unknown }

/**
 * Stubs fetch: each key is "METHOD /path" (path without /api/v1, query
 * ignored). Returns the spy so tests can inspect request bodies.
 */
export function mockApi(routes: Record<string, Route | unknown>) {
  return vi.spyOn(globalThis, 'fetch').mockImplementation(async (input, init) => {
    const url = new URL(String(input), 'http://localhost')
    const key = `${init?.method ?? 'GET'} ${url.pathname.replace(/^\/api\/v1/, '')}`
    if (!(key in routes)) return new Response(JSON.stringify({ error: 'Not found' }), { status: 404 })
    const route = routes[key]
    const { status = 200, body } = (route && typeof route === 'object' && 'body' in route ? route : { body: route }) as Route
    return new Response(status === 204 ? null : JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } })
  })
}

/** Parsed JSON body of the first fetch call matching method + path. */
export function requestBody(spy: ReturnType<typeof mockApi>, method: string, path: string) {
  const call = spy.mock.calls.find(([input, init]) => (init?.method ?? 'GET') === method && String(input).includes(path))
  return call ? JSON.parse(String(call[1]?.body)) as Record<string, unknown> : undefined
}
