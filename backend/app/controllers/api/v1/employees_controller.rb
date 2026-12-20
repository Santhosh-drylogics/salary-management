# frozen_string_literal: true

require "csv"

module Api
  module V1
    class EmployeesController < BaseController
      include FileDownloads

      MAX_PER_PAGE = 100
      SORTABLE = { "employee_code" => :employee_code, "name" => %i[last_name first_name], "email" => :email,
                   "country_code" => :country_code }.freeze

      def index
        employees = sorted(filtered_scope)
        authorize Employee
        page = [ params.fetch(:page, 1).to_i, 1 ].max
        per_page = params.fetch(:per_page, 25).to_i.clamp(1, MAX_PER_PAGE)
        total = employees.count
        records = employees.includes(:department, :designation, compensations: :salary_structure)
                           .offset((page - 1) * per_page).limit(per_page)
        render json: {
          data: records.map { |e| EmployeeSerializer.new(e, viewer: current_user).as_json },
          meta: { page:, per_page:, total: }
        }
      end

      def export
        authorize Employee, :export?
        employees = filtered_scope.includes(:department, :designation, :compensations).order(:employee_code)
        include_salary = current_user.permission?("salaries.read")
        AuditLogger.log(action: "employees.export", actor: current_user,
                        metadata: { count: employees.size, include_salary:, filters: filter_params.to_h })
        send_data build_csv(employees, include_salary), filename: "employees-#{Date.current}.csv", type: "text/csv"
      end

      def show
        employee = find_employee
        authorize employee
        render json: EmployeeSerializer.new(employee, viewer: current_user, detail: true).as_json
      end

      def create
        authorize Employee, :new?
        employee = Employees::Create.call(actor: current_user, attributes: employee_params)
        render json: EmployeeSerializer.new(employee, viewer: current_user, detail: true).as_json, status: :created
      end

      def update
        employee = find_employee
        authorize employee
        Employees::Update.call(actor: current_user, employee:, attributes: employee_params)
        render json: EmployeeSerializer.new(employee, viewer: current_user, detail: true).as_json
      end

      def destroy
        employee = find_employee
        authorize employee
        unless employee.destroy
          return render json: { error: "Cannot delete", details: employee.errors.to_hash }, status: :unprocessable_content
        end

        AuditLogger.log(action: "employee.destroy", actor: current_user, resource: employee,
                        metadata: { employee_code: employee.employee_code })
        head :no_content
      end

      # Breakdown of the employee's current approved compensation.
      def breakdown
        employee = find_employee
        compensation = employee.current_compensation
        raise ActiveRecord::RecordNotFound unless compensation

        authorize compensation, :breakdown?
        BreakdownResponder.new(self, employee, compensation).respond(requested_format)
      end

      # Preview for a CTC and structure that aren't saved yet.
      def breakdown_preview
        employee = find_employee
        authorize employee, :preview_breakdown?
        structure = policy_scope(SalaryStructure).find(params.require(:salary_structure_id))
        statement = Breakdowns::Statement.call(employee:, annual_ctc: BigDecimal(params.require(:annual_ctc).to_s), structure:,
                                               date: params[:effective_from].present? ? Date.iso8601(params[:effective_from]) : Date.current)
        render json: StatementSerializer.new(statement).as_json
      rescue ArgumentError, Date::Error
        render_error(:bad_request, "annual_ctc must be a number and effective_from a date")
      end

      private

      # IDOR guard: lookups always go through the policy scope, so an
      # out-of-scope id is indistinguishable from a non-existent one (404).
      def find_employee = policy_scope(Employee).find(params[:id])

      def filtered_scope
        scope = policy_scope(Employee).search(params[:q])
        scope = scope.where(department_id: filter_params[:department_id]) if filter_params[:department_id].present?
        scope = scope.where(country_code: filter_params[:country_code].to_s.upcase) if filter_params[:country_code].present?
        scope = scope.where(designation_id: filter_params[:designation_id]) if filter_params[:designation_id].present?
        scope = scope.where(active: filter_params[:active] == "true") if filter_params[:active].present?
        scope
      end

      def sorted(scope)
        column = SORTABLE.fetch(params[:sort].to_s, %i[last_name first_name])
        direction = params[:direction] == "desc" ? :desc : :asc
        scope.order(Array(column).to_h { |c| [ c, direction ] }).order(:id)
      end

      def filter_params = params.permit(:q, :department_id, :country_code, :designation_id, :active)

      def employee_params
        params.require(:employee).permit(*EmployeePolicy.new(current_user, Employee).permitted_attributes)
      end

      def build_csv(employees, include_salary)
        headers = %w[employee_code first_name last_name email department designation country_code active]
        headers += %w[annual_ctc currency effective_from] if include_salary
        CSV.generate do |csv|
          csv << headers
          employees.each do |e|
            row = [ e.employee_code, e.first_name, e.last_name, e.email, e.department.name, e.designation.name,
                    e.country_code, e.active ]
            if include_salary
              c = e.current_compensation
              row += [ c&.annual_ctc&.to_s, c&.currency, c&.effective_from&.to_s ]
            end
            csv << row.map { |v| csv_safe(v) }
          end
        end
      end

      # Neutralise spreadsheet formula injection.
      def csv_safe(value)
        str = value.to_s
        str.match?(/\A[=+\-@\t\r]/) ? "'#{str}" : str
      end
    end
  end
end
