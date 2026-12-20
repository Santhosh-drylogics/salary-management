# frozen_string_literal: true

# A Payroll::AnnualStatement as JSON (amounts as strings).
class StatementSerializer
  def initialize(statement) = @statement = statement

  def as_json(*)
    s = @statement
    money = ->(v) { v.to_d.to_s("F") }
    {
      annual_ctc: money.call(s.annual_ctc),
      rows: s.rows.map { |r| { code: r.code, name: r.name, kind: r.kind, monthly: money.call(r.monthly), annual: money.call(r.annual) } },
      totals: s.totals.transform_values { |pair| pair.transform_values { |v| money.call(v) } },
      tax: s.tax, trace: s.trace, unverified: s.unverified
    }
  end
end
