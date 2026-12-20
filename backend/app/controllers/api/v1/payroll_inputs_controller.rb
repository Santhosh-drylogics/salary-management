# frozen_string_literal: true

module Api
  module V1
    # LOP days and one-off items. Lists the run's eligible employees within
    # the viewer's scope, with their input (if any).
    class PayrollInputsController < BaseController
      MAX_PER_PAGE = 100

      def index
        run = find_run
        authorize run, :show?
        employees = policy_scope(PayrollRuns::ContextLoader.eligible_employees(run)).search(params[:q]).includes(:department)
                                                                                   .order(:employee_code)
        if params[:only_with_input] == "true"
          employees = employees.where(id: run.payroll_inputs.select(:employee_id))
        end
        page = [ params.fetch(:page, 1).to_i, 1 ].max
        per_page = params.fetch(:per_page, 25).to_i.clamp(1, MAX_PER_PAGE)
        total = employees.count
        records = employees.offset((page - 1) * per_page).limit(per_page).to_a
        inputs = run.payroll_inputs.where(employee_id: records.map(&:id)).index_by(&:employee_id)
        render json: {
          data: records.map { |e| serialize(e, inputs[e.id]) },
          meta: { page:, per_page:, total:, editable: PayrollRunPolicy.new(current_user, run).edit_inputs? }
        }
      end

      # PUT /payroll_runs/:payroll_run_id/inputs/:id  (id = employee id)
      def update
        run = find_run
        employee = policy_scope(Employee).find(params[:id])
        input = PayrollInput.find_by(payroll_run: run, employee:) || PayrollInput.new(payroll_run: run, employee:)
        authorize input
        saved = PayrollRuns::SaveInput.call(actor: current_user, run:, employee:, attributes: permitted)
        render json: serialize(employee, saved)
      end

      private

      def find_run = policy_scope(PayrollRun).find(params[:payroll_run_id])

      def permitted
        p = params.require(:payroll_input)
        out = p.permit(:lop_days)
        out[:items] = Array(p[:items]).map { |i| i.permit(:label, :kind, :amount, :taxable).to_h } if p.key?(:items)
        out
      end

      def serialize(employee, input)
        {
          employee: { id: employee.id, employee_code: employee.employee_code, full_name: employee.full_name,
                      department: employee.department.name },
          lop_days: input&.lop_days&.to_s || "0", items: input&.items || [], updated_at: input&.updated_at
        }
      end
    end
  end
end
