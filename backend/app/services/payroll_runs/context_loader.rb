# frozen_string_literal: true

module PayrollRuns
  # Loads everything the engine needs for a batch of employees with a fixed
  # number of queries (no N+1), and builds one Payroll::Calculator::Context
  # per employee.
  class ContextLoader
    ARREARS_LOOKBACK = 12 # months

    def initialize(run)
      @run = run
      @period = run.period
      @period_end = run.period_end
      @rules = Payroll::Rules.new(run.statutory_rule_set.params)
      @components = PayrollSettings.statutory_components
      @structures = {}
      @breakdowns = {}
    end

    attr_reader :rules

    def self.eligible_employees(run)
      Employee.india
              .where("employees.date_of_joining IS NULL OR employees.date_of_joining <= ?", run.period_end)
              .where("employees.date_of_leaving IS NULL OR employees.date_of_leaving >= ?", run.period)
              .where("employees.active = TRUE OR employees.date_of_leaving >= ?", run.period)
    end

    # Yields [employee, context] or [employee, Payroll::Error].
    def each(employee_ids)
      employees = Employee.where(id: employee_ids).order(:id).to_a
      compensations = Compensation.approved.where(employee_id: employee_ids).where(effective_from: ..@period_end)
                                  .order(:effective_from, :id).group_by(&:employee_id)
      load_structures(compensations.values.flatten.filter_map(&:salary_structure_id))
      declarations = TaxDeclaration.where(employee_id: employee_ids, financial_year: @run.financial_year).index_by(&:employee_id)
      inputs = @run.payroll_inputs.where(employee_id: employee_ids).index_by(&:employee_id)
      ytd = ytd_figures(employee_ids)
      prior = prior_entries(employee_ids)

      employees.each do |employee|
        comps = compensations[employee.id] || []
        yield employee, build(employee, comps, declarations[employee.id], inputs[employee.id], ytd[employee.id] || {},
                              prior[employee.id] || [])
      rescue Payroll::Error => e
        yield employee, e
      end
    end

    private

    def build(employee, comps, declaration, input, ytd, prior)
      segments = segments_for(employee, comps)
      Payroll::Calculator::Context.build(
        period: @period, employee: PayrollSettings.employee_data(employee), segments:, rules: @rules,
        lop_days: input&.lop_days || 0, one_offs: input ? input.engine_items : [],
        arrears: arrears_for(employee, comps, prior), declaration: declaration&.as_engine_data, ytd:,
        statutory_components: @components, esi_period_start_gross: esi_start_gross(employee, comps)
      )
    end

    def load_structures(ids)
      SalaryStructure.where(id: ids.uniq - @structures.keys)
                     .includes(structure_components: %i[salary_component base_component]).each { |s| @structures[s.id] = s }
    end

    def breakdown_for(employee, compensation)
      structure = @structures[compensation.salary_structure_id]
      raise Payroll::Error, "Compensation from #{compensation.effective_from} has no salary structure" unless structure

      @breakdowns[[ compensation.id, employee.pf_opted_out ]] ||=
        Payroll::Breakdown.call(structure: structure.as_engine_data, annual_ctc: compensation.annual_ctc, rules: @rules,
                                pf_applicable: !employee.pf_opted_out, statutory_components: @components)
    end

    # Compensations in force during the month, as date segments.
    def segments_for(employee, comps)
      in_force = comps.select { |c| c.effective_from <= @period }.last
      during = comps.select { |c| c.effective_from > @period }
      chain = [ in_force, *during ].compact
      raise Payroll::Error, "No approved compensation in force for #{@period.strftime('%B %Y')}" if chain.empty?

      chain.each_with_index.map do |c, i|
        nxt = chain[i + 1]
        { from: [ c.effective_from, @period ].max, to: nxt ? nxt.effective_from - 1 : @period_end,
          breakdown: breakdown_for(employee, c), compensation_id: c.id }
      end
    end

    # ESI coverage is fixed for a contribution period: use the gross in force
    # at its start (or at joining, if later).
    def esi_start_gross(employee, comps)
      start = Payroll::Statutory::EmployeeStateInsurance.contribution_period_start(@period)
      start = [ start, employee.date_of_joining ].compact.max
      comp = comps.select { |c| c.effective_from <= start }.last
      comp && breakdown_for(employee, comp).monthly_gross
    rescue Payroll::Error
      nil
    end

    # Year-to-date figures from approved runs earlier in this financial year.
    def ytd_figures(employee_ids)
      code = ->(key) { (@components[key] || Payroll::StatutoryComponents::DEFAULTS[key])[:code] }
      hra = @rules.hra
      salary_codes = Array(hra["salary_components"])
      rows = PayrollLineItem.joins(payroll_entry: :payroll_run)
        .where(payroll_runs: { status: "approved", period: India.fy_start(@run.financial_year)...@period })
        .where(payroll_entries: { employee_id: employee_ids })
        .group("payroll_entries.employee_id")
        .pluck(
          "payroll_entries.employee_id",
          Arel.sql("SUM(CASE WHEN payroll_line_items.kind = 'earning' AND payroll_line_items.taxable THEN amount ELSE 0 END)"),
          Arel.sql(PayrollLineItem.sanitize_sql([ "SUM(CASE WHEN component_code = ? THEN amount ELSE 0 END)", code.call("tds") ])),
          Arel.sql(PayrollLineItem.sanitize_sql([ "SUM(CASE WHEN component_code = ? THEN amount ELSE 0 END)", code.call("pf_employee") ])),
          Arel.sql(PayrollLineItem.sanitize_sql([ "SUM(CASE WHEN component_code = ? THEN amount ELSE 0 END)", code.call("pt") ])),
          Arel.sql(PayrollLineItem.sanitize_sql([ "SUM(CASE WHEN component_code IN (?) THEN amount ELSE 0 END)", salary_codes.presence || [ "" ] ])),
          Arel.sql(PayrollLineItem.sanitize_sql([ "SUM(CASE WHEN component_code = ? THEN amount ELSE 0 END)", hra["hra_component"].to_s ])),
          Arel.sql("COUNT(DISTINCT payroll_entries.id)")
        )
      rows.to_h do |id, taxable, tds, pf, pt, salary, hra_amt, months|
        [ id, { taxable:, tds:, pf_employee: pf, pt:, salary_for_hra: salary, hra: hra_amt, months: } ]
      end
    end

    def prior_entries(employee_ids)
      PayrollEntry.joins(:payroll_run)
        .where(payroll_runs: { status: "approved", period: (@period << ARREARS_LOOKBACK)...@period })
        .where(employee_id: employee_ids, status: "ok")
        .select("payroll_entries.id, payroll_entries.employee_id, payroll_entries.snapshot, payroll_runs.period AS run_period")
        .group_by(&:employee_id)
    end

    # A compensation approved after a month was locked (back-dated revision)
    # is settled as arrears: (new monthly amounts × the month's paid ratio)
    # − what was paid. Each (month, compensation) pair is settled once.
    def arrears_for(employee, comps, prior)
      settled = prior.flat_map { |e| Array(e.snapshot["arrears"]) }.map { |a| [ a["entry_id"], a["compensation_id"] ] }.to_set
      prior.filter_map do |entry|
        month = entry.run_period.to_date
        current = comps.select { |c| c.effective_from <= month }.last
        next if current.nil?

        paid_ids = Array(entry.snapshot["compensations"]).map { |s| s["compensation_id"] }
        next if paid_ids.include?(current.id) || settled.include?([ entry.id, current.id ])

        ratio = BigDecimal(entry.snapshot["paid_ratio"].to_s)
        paid = entry.snapshot["regular_earnings"].to_h
        due = breakdown_for(employee, current).earnings.sum(BigDecimal(0)) { |l| Payroll::Money.rupees(l.amount / 12 * ratio) }
        diff = due - paid.values.sum(BigDecimal(0)) { |v| BigDecimal(v.to_s) }
        next if diff.abs < 1

        { label: "Arrears – #{month.strftime('%b %Y')}", amount: diff, entry_id: entry.id, compensation_id: current.id }
      end
    end
  end
end
