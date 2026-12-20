require "rails_helper"

RSpec.describe "Compensation access control" do
  include_context "org fixture"
  include_context "payroll setup"

  let!(:compensation) { create(:compensation, employee: eng_in, annual_ctc: 500_000) }
  let(:proposal) { { annual_ctc: 900_000, effective_from: "2027-01-01", salary_structure_id: structure.id } }

  shared_examples "cannot modify compensation" do
    it "cannot create, update or approve and nothing changes" do
      expect {
        post "/api/v1/employees/#{eng_in.id}/compensations", headers: auth_headers(user), params: { compensation: proposal }
      }.not_to change(Compensation, :count)
      expect(response).to have_http_status(:forbidden)

      patch "/api/v1/compensations/#{compensation.id}", params: { compensation: { annual_ctc: 1 } }, headers: auth_headers(user)
      expect(response).to have_http_status(:forbidden)

      post "/api/v1/compensations/#{compensation.id}/approve", headers: auth_headers(user)
      expect(response).to have_http_status(:forbidden)

      compensation.reload
      expect(compensation.annual_ctc).to eq(500_000)
      expect(compensation).to be_pending
      expect(AuditLog.denied.where(user:).count).to be >= 3
    end

    it "can still read compensation and its breakdown in scope" do
      get "/api/v1/employees/#{eng_in.id}/compensations", headers: auth_headers(user)
      expect(response).to have_http_status(:ok)
      expect(json["data"].map { _1["id"] }).to eq([ compensation.id ])
      get "/api/v1/compensations/#{compensation.id}/breakdown", headers: auth_headers(user)
      expect(response).to have_http_status(:ok)
    end
  end

  describe "unauthorized modification" do
    context "HR Executive" do
      let(:user) { create(:user, :hr_executive, departments: [ eng ]) }

      include_examples "cannot modify compensation"
    end

    context "Department Head" do
      let(:user) { create(:user, :department_head, departments: [ eng ]) }

      include_examples "cannot modify compensation"
    end
  end

  describe "Finance read-only access (except payroll approval)" do
    let(:user) { create(:user, :finance_manager) }

    include_examples "cannot modify compensation"

    it "cannot write employees, departments or structures" do
      patch "/api/v1/employees/#{eng_in.id}", params: { employee: { first_name: "X" } }, headers: auth_headers(user)
      expect(response).to have_http_status(:forbidden)
      post "/api/v1/departments", params: { department: { name: "X", code: "X" } }, headers: auth_headers(user)
      expect(response).to have_http_status(:forbidden)
      post "/api/v1/salary_structures", params: { salary_structure: { name: "X", country_code: "IN" } }, headers: auth_headers(user)
      expect(response).to have_http_status(:forbidden)
    end

    it "includes CTC columns in export" do
      create(:compensation, :approved, employee: eng_in, annual_ctc: 420_000)
      get "/api/v1/employees/export", headers: auth_headers(user)
      expect(response.body).to include("annual_ctc", "420000.0")
    end
  end

  describe "Auditor read-only access" do
    let(:user) { create(:user, :auditor) }

    include_examples "cannot modify compensation"

    it "reads across the whole organization, including the audit log" do
      create(:compensation, employee: fin_us)
      get "/api/v1/employees", headers: auth_headers(user)
      expect(json["data"].size).to eq(4)
      get "/api/v1/employees/#{fin_us.id}/compensations", headers: auth_headers(user)
      expect(response).to have_http_status(:ok)
      get "/api/v1/audit_logs", headers: auth_headers(user)
      expect(response).to have_http_status(:ok)
    end

    it "cannot delete employees or manage users" do
      delete "/api/v1/employees/#{eng_in.id}", headers: auth_headers(user)
      expect(response).to have_http_status(:forbidden)
      expect(Employee.exists?(eng_in.id)).to be true
      get "/api/v1/users", headers: auth_headers(user)
      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "authorized maker-checker workflow" do
    let(:manager) { create(:user, :hr_manager, departments: [ eng ]) }
    let(:approver) { create(:user, :hr_manager, departments: [ eng ]) }

    it "proposes, edits and approves with audit entries" do
      post "/api/v1/employees/#{eng_in.id}/compensations", headers: auth_headers(manager), params: { compensation: proposal }
      expect(response).to have_http_status(:created)
      id = json["id"]
      expect(json).to include("currency" => "INR", "status" => "pending")

      patch "/api/v1/compensations/#{id}", params: { compensation: { annual_ctc: 950_000 } }, headers: auth_headers(manager)
      expect(response).to have_http_status(:ok)

      post "/api/v1/compensations/#{id}/approve", headers: auth_headers(manager)
      expect(response).to have_http_status(:forbidden) # no self-approval

      post "/api/v1/compensations/#{id}/approve", headers: auth_headers(approver)
      expect(response).to have_http_status(:ok)
      expect(Compensation.find(id)).to have_attributes(status: "approved", approved_by_id: approver.id, annual_ctc: 950_000)

      expect(AuditLog.allowed.where(resource_type: "Compensation", resource_id: id).pluck(:action))
        .to contain_exactly("compensation.create", "compensation.update", "compensation.approve")
      log = AuditLog.find_by(action: "compensation.update", resource_id: id)
      expect(log.metadata).to include("before" => include("annual_ctc" => "900000.0"), "after" => include("annual_ctc" => "950000.0"))
    end

    it "rejects attempts to set status or approver through update" do
      patch "/api/v1/compensations/#{compensation.id}",
            params: { compensation: { status: "approved", approved_by_id: manager.id } }, headers: auth_headers(manager)
      expect(response).to have_http_status(:forbidden)
      expect(compensation.reload).to be_pending
    end

    it "does not allow editing an approved compensation" do
      approved = create(:compensation, :approved, employee: eng_in)
      patch "/api/v1/compensations/#{approved.id}", params: { compensation: { annual_ctc: 1 } }, headers: auth_headers(manager)
      expect(response).to have_http_status(:forbidden)
    end

    it "returns 422 with the reason when the structure can't fit the CTC" do
      post "/api/v1/employees/#{eng_in.id}/compensations", headers: auth_headers(manager),
           params: { compensation: proposal.merge(annual_ctc: 5_000) }
      expect(response).to have_http_status(:unprocessable_content)
      expect(json["details"]["annual_ctc"].first).to match(/exceed it/)
    end

    it "cannot touch compensation outside scope" do
      other = create(:compensation, employee: fin_in)
      patch "/api/v1/compensations/#{other.id}", params: { compensation: { annual_ctc: 1 } }, headers: auth_headers(manager)
      expect(response).to have_http_status(:not_found)
      post "/api/v1/employees/#{fin_in.id}/compensations", headers: auth_headers(manager), params: { compensation: proposal }
      expect(response).to have_http_status(:not_found)
      get "/api/v1/compensations/#{other.id}/breakdown.xlsx", headers: auth_headers(manager)
      expect(response).to have_http_status(:not_found)
    end
  end
end
