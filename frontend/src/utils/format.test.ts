import { describe, expect, it } from 'vitest'
import { financialYear, formatAmount, formatDate, formatLakh, formatMoney, monthLabel, shiftFinancialYear } from './format'

describe('money formatting', () => {
  it('uses Indian digit grouping and the rupee sign', () => {
    expect(formatMoney('1234567.5')).toBe('₹12,34,568')
    expect(formatMoney('1234567.5', 'INR', { paise: true })).toBe('₹12,34,567.50')
    expect(formatAmount(10000000)).toBe('1,00,00,000')
  })

  it('formats other currencies in their own locale', () => {
    expect(formatMoney(95000, 'USD')).toBe('$95,000')
  })

  it('handles missing and invalid values', () => {
    expect(formatMoney(null)).toBe('—')
    expect(formatMoney('abc')).toBe('—')
    expect(formatAmount('')).toBe('—')
  })

  it('formats negative amounts and compact lakh/crore', () => {
    expect(formatAmount(-150000)).toBe('-1,50,000')
    expect(formatLakh(1250000)).toBe('₹12.5 L')
    expect(formatLakh(30000000)).toBe('₹3 Cr')
    expect(formatLakh(9500)).toBe('₹9,500')
  })
})

describe('dates and financial years', () => {
  it('finds the Indian financial year (April–March)', () => {
    expect(financialYear(new Date(2026, 3, 1))).toBe('2026-27')
    expect(financialYear(new Date(2027, 2, 31))).toBe('2026-27')
    expect(financialYear(new Date(2099, 11, 1))).toBe('2099-00')
    expect(shiftFinancialYear('2026-27', -1)).toBe('2025-26')
  })

  it('formats ISO dates without timezone drift', () => {
    expect(formatDate('2026-04-01')).toBe('1 Apr 2026')
    expect(formatDate(null)).toBe('—')
    expect(monthLabel('2026-12-01')).toBe('December 2026')
  })
})
