/** Money from the API is a decimal string. INR uses Indian digit grouping (12,34,567). */
export function formatMoney(amount: string | number | null | undefined, currency = 'INR', opts: { paise?: boolean } = {}) {
  if (amount === null || amount === undefined || amount === '') return '—'
  const value = Number(amount)
  if (!Number.isFinite(value)) return '—'
  const locale = currency === 'INR' ? 'en-IN' : 'en-US'
  const digits = opts.paise ? 2 : 0
  return new Intl.NumberFormat(locale, {
    style: 'currency', currency, minimumFractionDigits: digits, maximumFractionDigits: digits,
  }).format(value)
}

/** ₹ amount without the symbol, Indian grouping (for dense tables). */
export function formatAmount(amount: string | number | null | undefined, opts: { paise?: boolean } = {}) {
  if (amount === null || amount === undefined || amount === '') return '—'
  const value = Number(amount)
  if (!Number.isFinite(value)) return '—'
  const digits = opts.paise ? 2 : 0
  return new Intl.NumberFormat('en-IN', { minimumFractionDigits: digits, maximumFractionDigits: digits }).format(value)
}

/** Compact Indian notation: 12.5 L, 1.2 Cr. */
export function formatLakh(amount: string | number) {
  const value = Number(amount)
  if (Math.abs(value) >= 1e7) return `₹${(value / 1e7).toFixed(2).replace(/\.?0+$/, '')} Cr`
  if (Math.abs(value) >= 1e5) return `₹${(value / 1e5).toFixed(2).replace(/\.?0+$/, '')} L`
  return formatMoney(value)
}

export function formatNumber(n: number) {
  return new Intl.NumberFormat('en-IN').format(n)
}

export function formatDate(iso: string | null | undefined) {
  if (!iso) return '—'
  const [y, m, d] = iso.slice(0, 10).split('-').map(Number)
  return new Date(y!, m! - 1, d!).toLocaleDateString('en-IN', { day: 'numeric', month: 'short', year: 'numeric' })
}

export function formatDateTime(iso: string) {
  return new Date(iso).toLocaleString('en-IN', { dateStyle: 'medium', timeStyle: 'short' })
}

export function formatBytes(bytes: number | null | undefined) {
  if (!bytes) return '—'
  if (bytes < 1024) return `${bytes} B`
  if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(1)} KB`
  return `${(bytes / 1024 / 1024).toFixed(1)} MB`
}

export function initials(name: string) {
  return name.split(/\s+/).filter(Boolean).slice(0, 2).map((p) => p[0]!.toUpperCase()).join('')
}

/** Indian financial year ("2026-27") containing a date. */
export function financialYear(date: Date = new Date()) {
  const start = date.getMonth() >= 3 ? date.getFullYear() : date.getFullYear() - 1
  return `${start}-${String((start + 1) % 100).padStart(2, '0')}`
}

/** The FY before / after a given FY string. */
export function shiftFinancialYear(fy: string, by: number) {
  const start = Number(fy.slice(0, 4)) + by
  return `${start}-${String((start + 1) % 100).padStart(2, '0')}`
}

/** "2026-04-01" → "April 2026". */
export function monthLabel(iso: string) {
  const [y, m] = iso.split('-').map(Number)
  return new Date(y!, m! - 1, 1).toLocaleDateString('en-IN', { month: 'long', year: 'numeric' })
}

export const KIND_LABELS = {
  earning: 'Earnings',
  deduction: 'Deductions',
  employer_contribution: 'Employer contributions',
} as const
