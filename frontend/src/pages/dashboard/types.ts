import type { PayrollRunStatus } from '../../types'

export type Severity = 'error' | 'warning' | 'info'

export interface Todo {
  key: string
  label: string
  count: number
  severity: Severity
  items: { label: string; link: string }[]
}

export interface PayRun {
  run: {
    id: number
    label: string
    period: string
    status: PayrollRunStatus
    needs_recompute: boolean
    pay_date: string
    unverified: boolean
    progress: { total: number; computed: number; errors: number }
    can: { compute: boolean; approve: boolean }
  } | null
  totals?: { employees: number; errors: number; gross: string; deductions: string; net_pay: string; employer_cost: string }
  /** First day of the month HR can create next, when they may. */
  next_period: string | null
}

export type StatutoryCode = 'PF_EE' | 'PF_ER' | 'ESI_EE' | 'ESI_ER' | 'PT' | 'TDS'

export interface CostMonth {
  period: string
  label: string
  run_id: number | null
  status: PayrollRunStatus | null
  employees: number
  gross?: string
  net_pay?: string
  employer_cost?: string
  taxes?: string
  employee_statutory?: string
  other_deductions?: string
  employer_contributions?: string
  statutory?: Record<StatutoryCode, string>
}

export interface Dashboard {
  /** Server date (IST), ISO. */
  today: string
  headcount: number
  by_department: Record<string, number>
  by_country: Record<string, number>
  employees: { active: number; india: number; joined_this_month: number; leaving_this_month: number; missing_statutory_details: number }
  payroll?: Record<string, string>
  pending_approvals?: number
  pay_run?: PayRun
  cost_trend?: { financial_year: string; months: CostMonth[] }
  todos: Todo[]
}
