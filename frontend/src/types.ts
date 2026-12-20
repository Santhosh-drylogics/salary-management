/** Mirrors backend AccessControl::Matrix::PERMISSIONS (v2). */
export type Permission =
  | 'employees.read'
  | 'employees.create'
  | 'employees.update'
  | 'employees.delete'
  | 'employees.pii.read'
  | 'salaries.read'
  | 'salaries.create'
  | 'salaries.update'
  | 'salaries.approve'
  | 'departments.manage'
  | 'designations.manage'
  | 'salary_structures.manage'
  | 'salary_components.manage'
  | 'statutory_settings.manage'
  | 'tax_declarations.read'
  | 'tax_declarations.manage'
  | 'payroll.read'
  | 'payroll.inputs'
  | 'payroll.prepare'
  | 'payroll.approve'
  | 'audit_logs.read'
  | 'users.manage'
  | 'roles.manage'
  | 'organization.access_all'

export interface UserRef {
  id: number
  name: string
}

export interface Paged<T> {
  data: T[]
  meta: { page: number; per_page: number; total: number }
}

export interface CurrentUser {
  id: number
  name: string
  email: string
  roles: { key: string; name: string }[]
  permissions: Permission[]
  org_wide: boolean
  access_scopes: {
    departments: { id: number; name: string; code: string }[]
    countries: string[]
  }
}

export interface Compensation {
  id: number
  employee_id: number
  annual_ctc: string
  monthly_ctc: string
  currency: string
  effective_from: string
  status: 'pending' | 'approved'
  salary_structure: { id: number; name: string; version: number } | null
  created_by: UserRef | null
  approved_by: UserRef | null
  approved_at: string | null
}

export type TaxRegime = 'new' | 'old'

export interface EmployeeStatutory {
  date_of_joining: string | null
  date_of_leaving: string | null
  pan: string | null
  bank_account_number: string | null
  uan: string | null
  esi_number: string | null
  ifsc: string | null
  work_state: string | null
  work_state_name: string | null
  pf_opted_out: boolean
  tax_regime: TaxRegime
  /** True when PAN and bank account are masked for this viewer. */
  pii_masked: boolean
}

export interface Employee {
  id: number
  employee_code: string
  first_name: string
  last_name: string
  full_name: string
  email: string
  country_code: string
  active: boolean
  department: { id: number; name: string; code: string }
  designation: { id: number; name: string; level: number }
  /** Present on the detail endpoint. */
  statutory?: EmployeeStatutory
  /** Present when the viewer has salaries.read. */
  current_compensation?: Compensation | null
}

export type LineKind = 'earning' | 'deduction' | 'employer_contribution'

/** Salary breakdown (annual statement) from /employees/:id/breakdown, /compensations/:id/breakdown and previews. */
export interface Statement {
  annual_ctc: string
  rows: { code: string; name: string; kind: LineKind; monthly: string; annual: string }[]
  totals: Record<'gross' | 'employer_contributions' | 'ctc' | 'deductions' | 'net_pay', { monthly: string; annual: string }>
  tax: {
    regime: TaxRegime
    months_remaining: number
    projected: Record<string, string>
    deductions: { label: string; amount: string }[]
    taxable_income: string
    annual_tax: string
    tds_so_far: string
    monthly_tds: string
  }
  trace: string[]
  /** The statutory rule set hasn't been signed off by Finance yet. */
  unverified: boolean
  compensation?: Compensation | null
}

export interface Department {
  id: number
  name: string
  code: string
}

export interface Designation {
  id: number
  name: string
  department_id: number
  level: number
  description: string | null
  active: boolean
}

export interface SalaryComponent {
  id: number
  code: string
  name: string
  kind: LineKind
  statutory_code: string | null
  taxable: boolean
  prorate_on_lop: boolean
  pf_wage: boolean
  esi_wage: boolean
  display_order: number
  active: boolean
  in_use: boolean
}

export type CalcType = 'percent_of_ctc' | 'percent_of_component' | 'fixed' | 'balancing'

export interface StructureRule {
  id?: number
  salary_component_id: number
  code?: string
  name?: string
  calc_type: CalcType
  value: string
  base_component_id: number | null
  base_code?: string | null
  position?: number
}

export interface SalaryStructure {
  id: number
  name: string
  country_code: string
  version: number
  lineage_id: number
  active: boolean
  description: string | null
  ctc_includes_employer_contributions: boolean
  in_use: boolean
  components: StructureRule[]
}

export interface StatutoryRuleSet {
  id: number
  country_code: string
  financial_year: string
  version: number
  status: 'draft' | 'active' | 'retired'
  notes: string | null
  unverified: boolean
  activated_at: string | null
  created_at: string
  created_by: UserRef | null
  activated_by: UserRef | null
  in_use: boolean
  /** Detail endpoint only. */
  params?: Record<string, unknown>
  diff_from_active?: { path: string; from: unknown; to: unknown }[]
}

export interface TaxDeclaration {
  id: number
  employee_id: number
  financial_year: string
  regime: TaxRegime
  items: Record<string, string>
  monthly_rent: string
  metro_city: boolean
  updated_at: string
  entered_by: UserRef | null
}

export interface DeclarationCategory {
  label: string
  limit: number | null
  regimes: TaxRegime[]
  reduces?: 'deductions' | 'income'
}

export type PayrollRunStatus = 'draft' | 'computing' | 'computed' | 'failed' | 'approved'

export interface PayrollRun {
  id: number
  period: string
  label: string
  financial_year: string
  status: PayrollRunStatus
  needs_recompute: boolean
  progress: { total: number; computed: number; errors: number }
  computed_at: string | null
  approved_at: string | null
  prepared_by: UserRef | null
  approved_by: UserRef | null
  statutory_rule_set: { id: number; version: number; financial_year: string; unverified: boolean }
  /** Organization-wide totals; null for scoped viewers (use the summary). */
  totals: { gross?: string; deductions?: string; net_pay?: string; employer_cost?: string; error?: string } | null
  can: { compute: boolean; approve: boolean; destroy: boolean; edit_inputs: boolean; reconcile: boolean }
}

export interface PayrollSummary {
  totals: { employees: number; gross: string; deductions: string; net_pay: string; employer_cost: string; errors: number }
  by_department: { name: string; employees: number; gross: string; net_pay: string; employer_cost: string }[]
  by_country: { name: string; employees: number; gross: string; net_pay: string; employer_cost: string }[]
  by_component: { code: string; name: string; kind: LineKind; amount: string }[]
  variances: {
    employee_id: number
    employee_code: string
    name: string
    previous_net_pay: string | null
    net_pay: string
    change_percent: string | null
    reason: string
  }[]
}

export interface PayrollEntry {
  id: number
  payroll_run_id: number
  status: 'ok' | 'error'
  error: string | null
  employee: { id: number; employee_code: string; full_name: string; department: string }
  paid_days: string
  lop_days: string
  gross: string
  total_deductions: string
  net_pay: string
  employer_cost: string
  /** Detail endpoint only. */
  lines?: { code: string; name: string; kind: LineKind; amount: string; taxable: boolean }[]
  trace?: string[]
  snapshot?: Record<string, unknown>
}

export interface PayrollInputItem {
  label: string
  kind: 'earning' | 'deduction'
  amount: string
  taxable: boolean
}

export interface PayrollInputRow {
  employee: { id: number; employee_code: string; full_name: string; department: string }
  lop_days: string
  items: PayrollInputItem[]
  updated_at: string | null
}

export type ExportKind = 'payroll_register_xlsx' | 'bulk_breakdown_xlsx' | 'bulk_breakdown_pdf'

export interface ExportFile {
  id: number
  kind: ExportKind
  status: 'pending' | 'processing' | 'completed' | 'failed'
  params: Record<string, unknown>
  row_count: number | null
  error: string | null
  filename: string | null
  byte_size: number | null
  created_at: string
  completed_at: string | null
  expires_at: string
  expired: boolean
}

export interface ImportResult {
  rows: number
  created: number
  committed: boolean
  errors: { row: number; field: string; message: string }[]
}

export interface AuditLogEntry {
  id: number
  action: string
  outcome: 'allowed' | 'denied'
  resource_type: string | null
  resource_id: number | null
  metadata: Record<string, unknown>
  ip_address: string | null
  created_at: string
  user: { id: number; name: string; email: string } | null
}

export interface ManagedUser {
  id: number
  name: string
  email: string
  active: boolean
  roles: { key: string; name: string }[]
  access_scopes: {
    id: number
    scope_type: 'department' | 'country'
    department_id: number | null
    department_name: string | null
    country_code: string | null
  }[]
}

export interface RoleWithPermissions {
  id: number
  key: string
  name: string
  description: string | null
  permissions: Permission[]
}

export const INDIAN_STATES: Record<string, string> = {
  AN: 'Andaman and Nicobar Islands', AP: 'Andhra Pradesh', AR: 'Arunachal Pradesh', AS: 'Assam', BR: 'Bihar',
  CH: 'Chandigarh', CT: 'Chhattisgarh', DN: 'Dadra and Nagar Haveli and Daman and Diu', DL: 'Delhi', GA: 'Goa',
  GJ: 'Gujarat', HR: 'Haryana', HP: 'Himachal Pradesh', JK: 'Jammu and Kashmir', JH: 'Jharkhand', KA: 'Karnataka',
  KL: 'Kerala', LA: 'Ladakh', LD: 'Lakshadweep', MP: 'Madhya Pradesh', MH: 'Maharashtra', MN: 'Manipur',
  ML: 'Meghalaya', MZ: 'Mizoram', NL: 'Nagaland', OR: 'Odisha', PY: 'Puducherry', PB: 'Punjab', RJ: 'Rajasthan',
  SK: 'Sikkim', TN: 'Tamil Nadu', TG: 'Telangana', TR: 'Tripura', UP: 'Uttar Pradesh', UT: 'Uttarakhand',
  WB: 'West Bengal',
}
