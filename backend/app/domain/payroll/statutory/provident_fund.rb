# frozen_string_literal: true

module Payroll
  module Statutory
    # EPF: employee and employer contributions on the PF wage (Basic + DA
    # paid this month), capped at the wage ceiling unless the rule set says
    # to contribute on the actual wage. Employer share is split into EPS
    # (pension, always on the capped wage) and EPF (the rest).
    class ProvidentFund
      Result = Data.define(:wage, :employee, :employer, :eps, :epf_employer, :trace)

      def self.call(pf_wage:, rules:, applicable:)
        return Result.new(wage: Money::ZERO, employee: Money::ZERO, employer: Money::ZERO, eps: Money::ZERO,
                          epf_employer: Money::ZERO, trace: [ "PF: not applicable (opted out)" ]) unless applicable

        pf = rules.pf
        ceiling = Money.d(pf["wage_ceiling"])
        wage = Money.d(pf_wage)
        base = pf["contribute_on_actual_wage"] ? wage : [ wage, ceiling ].min
        employee = Money.rupees(Money.pct(base, pf["employee_rate"]))
        employer = Money.rupees(Money.pct(base, pf["employer_rate"]))
        eps = [ Money.rupees(Money.pct([ wage, ceiling ].min, pf["eps_rate"])), employer ].min
        trace = [ "PF wage #{wage.to_s('F')}#{base == wage ? '' : " capped at #{ceiling.to_s('F')}"}: " \
                  "employee #{pf['employee_rate']}% = #{employee.to_s('F')}, employer #{pf['employer_rate']}% = " \
                  "#{employer.to_s('F')} (EPS #{eps.to_s('F')}, EPF #{(employer - eps).to_s('F')})" ]
        Result.new(wage:, employee:, employer:, eps:, epf_employer: employer - eps, trace:)
      end
    end
  end
end
