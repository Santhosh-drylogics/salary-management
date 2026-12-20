# frozen_string_literal: true

module Imports
  # One-time migration from HR's spreadsheet, using the application's own
  # template (see TEMPLATE_COLUMNS). Each row creates an employee and, when
  # a CTC is given, an approved compensation (it is already in force).
  #
  # Dry run: everything is validated inside a transaction that is rolled
  # back. Commit: all rows or none (one bad row rolls everything back).
  class EmployeeImport < ApplicationService
    COLUMNS = [
      [ "employee_code", true, "Unique code, e.g. EMP-0101" ],
      [ "first_name", true, "" ], [ "last_name", true, "" ],
      [ "email", true, "Work email (unique)" ],
      [ "department_code", true, "Code of an existing department, e.g. ENG" ],
      [ "designation", true, "Name of a designation in that department" ],
      [ "country_code", true, "IN for India payroll" ],
      [ "date_of_joining", false, "YYYY-MM-DD" ],
      [ "work_state", false, "Indian state code, e.g. KA, MH, TN (drives Professional Tax)" ],
      [ "pan", false, "ABCDE1234F" ], [ "uan", false, "12 digits" ], [ "esi_number", false, "10 or 17 digits" ],
      [ "bank_account_number", false, "6–18 digits" ], [ "ifsc", false, "e.g. HDFC0001234" ],
      [ "pf_opted_out", false, "yes / no (default no)" ],
      [ "tax_regime", false, "new / old (default new)" ],
      [ "annual_ctc", false, "Annual CTC as a number; leave empty to add compensation later" ],
      [ "ctc_effective_from", false, "YYYY-MM-DD (default: date of joining or today)" ],
      [ "salary_structure", false, "Name of an active structure (default: the only active one for the country)" ]
    ].freeze
    HEADERS = COLUMNS.map(&:first).freeze

    RowError = Data.define(:row, :field, :message)
    Result = Data.define(:rows, :created, :errors, :committed) do
      def as_json(*)
        { rows:, created:, committed:, errors: errors.map { |e| { row: e.row, field: e.field, message: e.message } } }
      end
    end

    def self.template
      package = Axlsx::Package.new
      wb = package.workbook
      s = Exports::Formats.styles(wb)
      wb.add_worksheet(name: "Employees") do |ws|
        ws.add_row HEADERS, style: s[:head]
        ws.column_widths(*Array.new(HEADERS.size, 18))
      end
      wb.add_worksheet(name: "Instructions") do |ws|
        ws.add_row [ "Column", "Required", "Format / notes" ], style: s[:head]
        COLUMNS.each { |name, required, note| ws.add_row [ name, required ? "yes" : "", note ], types: %i[string string string] }
        ws.add_row []
        ws.add_row [ "Fill one row per employee on the Employees sheet, then upload it: a dry run reports every problem " \
                     "without saving anything; commit saves all rows or none." ], style: s[:label]
        ws.column_widths 22, 10, 70
      end
      package.to_stream.read
    end

    def initialize(actor:, file_path:, commit: false)
      @actor = actor
      @file_path = file_path
      @commit = commit
      @errors = []
    end

    def call
      authorize!(@actor, :import, :create?, action: "import.employees")
      rows = read_rows
      created = 0
      ActiveRecord::Base.transaction do
        rows.each { |number, attrs| created += 1 if import_row(number, attrs) }
        raise ActiveRecord::Rollback if !@commit || @errors.any?
      end
      committed = @commit && @errors.empty?
      AuditLogger.log(action: committed ? "import.employees.commit" : "import.employees.dry_run", actor: @actor,
                      metadata: { rows: rows.size, created: committed ? created : 0, errors: @errors.size })
      Result.new(rows: rows.size, created: committed ? created : 0, errors: @errors, committed:)
    end

    private

    def read_rows
      sheet = Roo::Spreadsheet.open(@file_path, extension: :xlsx).sheet(0)
      header = sheet.row(1).map { |h| h.to_s.strip.downcase }
      missing = HEADERS.first(7) - header
      raise Invalid, "Missing required columns: #{missing.join(', ')} (download the template)" if missing.any?

      (2..sheet.last_row.to_i).filter_map do |n|
        values = header.zip(sheet.row(n)).to_h.slice(*HEADERS)
        next if values.values.all?(&:blank?)

        [ n, values.transform_values { |v| v.is_a?(String) ? v.strip : v } ]
      end
    end

    def import_row(number, row)
      department = Department.find_by(code: row["department_code"].to_s.upcase)
      return error(number, "department_code", "unknown department #{row['department_code']}") unless department

      designation = department.designations.find_by("LOWER(name) = ?", row["designation"].to_s.downcase)
      return error(number, "designation", "no designation #{row['designation']} in #{department.code}") unless designation

      employee = Employee.new(
        employee_code: text(row["employee_code"]), first_name: row["first_name"], last_name: row["last_name"],
        email: row["email"], department:, designation:, country_code: row["country_code"].to_s,
        date_of_joining: date(row["date_of_joining"]), work_state: text(row["work_state"]).presence,
        pan: text(row["pan"]).presence, uan: text(row["uan"]).presence, esi_number: text(row["esi_number"]).presence,
        bank_account_number: text(row["bank_account_number"]).presence, ifsc: text(row["ifsc"]).presence,
        pf_opted_out: %w[yes y true 1].include?(row["pf_opted_out"].to_s.downcase),
        tax_regime: row["tax_regime"].presence&.downcase || "new"
      )
      unless employee.valid?
        employee.errors.each { |e| error(number, e.attribute.to_s, e.full_message) }
        return false
      end
      employee.save!
      compensation = build_compensation(number, employee, row)
      return false if compensation == false

      AuditLogger.log(action: "import.employee", actor: @actor, resource: employee,
                      metadata: { row: number, compensation_id: compensation&.id }) if @commit
      true
    end

    def build_compensation(number, employee, row)
      return nil if row["annual_ctc"].blank?

      structure = find_structure(employee, row["salary_structure"])
      if structure.nil? && employee.country_code == "IN"
        name = row["salary_structure"].presence
        return error(number, "salary_structure", name ? "no active structure #{name} for IN" : "name one of the active structures for IN")
      end

      compensation = employee.compensations.new(
        annual_ctc: row["annual_ctc"].to_s.delete(","), currency: employee.country_code == "IN" ? "INR" : "USD",
        effective_from: date(row["ctc_effective_from"]) || employee.date_of_joining || Date.current,
        salary_structure: structure, status: :approved, created_by: @actor, approved_by: @actor, approved_at: Time.current
      )
      Compensations.check_structure_fits!(compensation)
      compensation.save!
      compensation
    rescue ActiveRecord::RecordInvalid => e
      e.record.errors.each { |err| error(number, err.attribute.to_s, err.full_message) }
      false
    end

    def find_structure(employee, name)
      scope = SalaryStructure.active.where(country_code: employee.country_code)
      return scope.find_by("LOWER(name) = ?", name.to_s.downcase) if name.present?

      scope.count == 1 ? scope.first : nil
    end

    def text(value) = value.is_a?(Float) && value == value.floor ? value.to_i.to_s : value.to_s.strip

    def date(value)
      return value if value.is_a?(Date)
      return nil if value.blank?

      Date.iso8601(value.to_s)
    rescue Date::Error
      nil
    end

    def error(row, field, message)
      @errors << RowError.new(row:, field:, message:)
      false
    end
  end
end
