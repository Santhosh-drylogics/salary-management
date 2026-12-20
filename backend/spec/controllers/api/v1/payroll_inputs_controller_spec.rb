require "rails_helper"

RSpec.describe Api::V1::PayrollInputsController, type: :controller do
  let!(:user) { sign_in }
  let(:asha) { build_stubbed(:employee, employee_code: "E1", first_name: "Asha", last_name: "Rao") }
  let(:ravi) { build_stubbed(:employee, employee_code: "E2", first_name: "Ravi", last_name: "Iyer") }
  let(:updated_at) { Time.zone.local(2026, 4, 20, 10) }
  let(:input) do
    instance_double(PayrollInput, employee_id: asha.id, lop_days: BigDecimal("1.5"),
                                  items: [ { "label" => "Bonus", "amount" => "100" } ], updated_at:)
  end
  let(:payroll_inputs) { double("run.payroll_inputs") }
  let(:run) { instance_double(PayrollRun, payroll_inputs:) }
  let(:runs) { fake_relation([ run ], name: "runs", found: run) }

  before do
    permit_all!
    scope_returns(PayrollRun, runs)
  end

  describe "GET #index" do
    let(:eligible) { double("eligible employees") }
    let(:employees) { fake_relation([ asha, ravi ], name: "employees", count: 2) }
    let(:editable) { true }

    before do
      allow(PayrollRuns::ContextLoader).to receive(:eligible_employees).with(run).and_return(eligible)
      scope_returns(eligible, employees)
      allow(payroll_inputs).to receive(:where).with(employee_id: [ asha.id, ravi.id ]).and_return([ input ])
      allow(PayrollRunPolicy).to receive(:new).with(user, run)
                                              .and_return(instance_double(PayrollRunPolicy, edit_inputs?: editable))
    end

    it "lists eligible employees in scope with their input, or zero defaults" do
      get :index, params: { payroll_run_id: 4, q: "a" }

      expect(response).to have_http_status(:ok)
      expect(controller).to have_received(:authorize).with(run, :show?)
      expect(runs).to have_received(:find).with("4")
      expect(employees).to have_received(:search).with("a")
      expect(employees).to have_received(:order).with(:employee_code)
      expect(employees).not_to have_received(:where)
      expect(json["meta"]).to eq("page" => 1, "per_page" => 25, "total" => 2, "editable" => true)
      expect(json["data"]).to eq([
        { "employee" => { "id" => asha.id, "employee_code" => "E1", "full_name" => "Asha Rao", "department" => asha.department.name },
          "lop_days" => "1.5", "items" => [ { "label" => "Bonus", "amount" => "100" } ], "updated_at" => updated_at.as_json },
        { "employee" => { "id" => ravi.id, "employee_code" => "E2", "full_name" => "Ravi Iyer", "department" => ravi.department.name },
          "lop_days" => "0", "items" => [], "updated_at" => nil }
      ])
    end

    context "when the run can no longer be edited" do
      let(:editable) { false }

      it "says so in the meta" do
        get :index, params: { payroll_run_id: 4 }

        expect(json["meta"]["editable"]).to be(false)
      end
    end

    it "restricts to employees with an input when asked, and paginates" do
      with_input = double("employee ids with input")
      allow(payroll_inputs).to receive(:select).with(:employee_id).and_return(with_input)

      get :index, params: { payroll_run_id: 4, only_with_input: "true", page: "2", per_page: "200" }

      expect(employees).to have_received(:where).with(id: with_input)
      expect(employees).to have_received(:offset).with(100)
      expect(employees).to have_received(:limit).with(100)
      expect(json["meta"]).to include("page" => 2, "per_page" => 100)
    end

    it "clamps page and per_page from below" do
      get :index, params: { payroll_run_id: 4, page: "0", per_page: "-1" }

      expect(json["meta"]).to include("page" => 1, "per_page" => 1)
    end
  end

  describe "PUT #update" do
    let(:employees) { fake_relation([ asha ], name: "employees", found: asha) }
    let(:new_input) { instance_double(PayrollInput) }

    before do
      scope_returns(Employee, employees)
      allow(PayrollInput).to receive(:find_by).with(payroll_run: run, employee: asha).and_return(input)
      allow(PayrollRuns::SaveInput).to receive(:call).and_return(input)
    end

    it "authorizes the existing input and saves the permitted attributes" do
      put :update, params: {
        payroll_run_id: 4, id: asha.id,
        payroll_input: { lop_days: "1.5", note: "x",
                         items: [ { label: "Bonus", kind: "earning", amount: "100", taxable: "true", id: "9" } ] }
      }

      expect(response).to have_http_status(:ok)
      expect(employees).to have_received(:find).with(asha.id.to_s)
      expect(controller).to have_received(:authorize).with(input)
      expect(PayrollRuns::SaveInput).to have_received(:call) do |actor:, run:, employee:, attributes:|
        expect([ actor, run, employee ]).to eq([ user, self.run, asha ])
        expect(attributes.to_h).to eq(
          "lop_days" => "1.5",
          "items" => [ { "label" => "Bonus", "kind" => "earning", "amount" => "100", "taxable" => "true" } ]
        )
      end
      expect(json).to include("lop_days" => "1.5", "employee" => hash_including("id" => asha.id))
    end

    it "authorizes a new input when the employee has none, and leaves items alone when not sent" do
      allow(PayrollInput).to receive(:find_by).and_return(nil)
      allow(PayrollInput).to receive(:new).with(payroll_run: run, employee: asha).and_return(new_input)

      put :update, params: { payroll_run_id: 4, id: asha.id, payroll_input: { lop_days: "2" } }

      expect(controller).to have_received(:authorize).with(new_input)
      expect(PayrollRuns::SaveInput).to have_received(:call) do |attributes:, **|
        expect(attributes.to_h).to eq("lop_days" => "2")
      end
    end

    it "is a 400 without a payroll_input payload" do
      put :update, params: { payroll_run_id: 4, id: asha.id }

      expect(response).to have_http_status(:bad_request)
    end

    it "is a 422 when the service rejects the input" do
      allow(PayrollRuns::SaveInput).to receive(:call).and_raise(ApplicationService::Invalid, "run is approved")

      put :update, params: { payroll_run_id: 4, id: asha.id, payroll_input: { lop_days: "2" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq("error" => "run is approved")
    end
  end
end
