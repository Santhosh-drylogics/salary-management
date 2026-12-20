# frozen_string_literal: true

module Payroll
  module Statutory
    # ESI: applies while the monthly gross (rate of wages) is within the
    # ceiling. Once covered at the start of a contribution period (April–
    # September, October–March), the employee stays covered until it ends,
    # even if a raise takes them above the ceiling. Contributions round up.
    class EmployeeStateInsurance
      Result = Data.define(:covered, :wage, :employee, :employer, :trace)

      def self.contribution_period_start(date)
        date.month.between?(4, 9) ? Date.new(date.year, 4, 1) : Date.new(date.month >= 10 ? date.year : date.year - 1, 10, 1)
      end

      def self.call(esi_wage:, full_month_gross:, period_start_gross:, rules:)
        esi = rules.esi
        ceiling = Money.d(esi["gross_ceiling"])
        now = Money.d(full_month_gross) <= ceiling
        at_start = period_start_gross && Money.d(period_start_gross) <= ceiling
        unless now || at_start
          return Result.new(covered: false, wage: Money::ZERO, employee: Money::ZERO, employer: Money::ZERO,
                            trace: [ "ESI: not covered (monthly gross #{Money.d(full_month_gross).to_s('F')} is above #{ceiling.to_s('F')})" ])
        end

        wage = Money.d(esi_wage)
        employee = Money.ceil_rupees(Money.pct(wage, esi["employee_rate"]))
        employer = Money.ceil_rupees(Money.pct(wage, esi["employer_rate"]))
        reason = now ? "gross within #{ceiling.to_s('F')}" : "covered at the start of the contribution period"
        Result.new(covered: true, wage:, employee:, employer:,
                   trace: [ "ESI (#{reason}) on wage #{wage.to_s('F')}: employee #{esi['employee_rate']}% = " \
                            "#{employee.to_s('F')}, employer #{esi['employer_rate']}% = #{employer.to_s('F')}" ])
      end
    end
  end
end
