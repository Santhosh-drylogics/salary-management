require "rails_helper"

RSpec.describe "Payroll settings: components, structures, rule sets, declarations, PII" do
  include_context "org fixture"
  include_context "payroll setup"

  let(:hr_admin) { create(:user, :hr_admin) }
  let(:super_admin) { create(:user, :super_admin) }

  describe "reference data" do
    it "serves the Indian state list to any signed-in user, without an audit entry" do
      auditor = create(:user, :auditor)
      expect { get "/api/v1/reference/indian_states", headers: auth_headers(auditor) }.not_to change(AuditLog, :count)
      expect(response).to have_http_status(:ok)
      expect(json["data"]).to include("code" => "KA", "name" => "Karnataka")
      expect(json["data"].size).to eq(India::STATES.size)

      get "/api/v1/reference/indian_states"
      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "salary structures" do
    let(:rules) do
      [ { salary_component_id: PayrollFixtures.component("BASIC").id, calc_type: "percent_of_ctc", value: 50 },
        { salary_component_id: PayrollFixtures.component("SPECIAL").id, calc_type: "balancing", value: 0 } ]
    end

    it "creates a structure and versions it once it is in use" do
      post "/api/v1/salary_structures", params: { salary_structure: { name: "Lean", country_code: "IN", components: rules } },
                                        headers: auth_headers(hr_admin), as: :json
      expect(response).to have_http_status(:created)
      id = json["id"]
      create(:compensation, employee: eng_in, salary_structure_id: id)

      patch "/api/v1/salary_structures/#{id}", params: { salary_structure: { name: "Lean", components: rules.map { _1.merge(value: 45) }.tap { _1[1][:value] = 0 } } },
                                               headers: auth_headers(hr_admin), as: :json
      expect(response).to have_http_status(:created)
      expect(json["version"]).to eq(2)
      expect(SalaryStructure.find(id)).not_to be_active
    end

    it "explains an invalid structure with 422" do
      post "/api/v1/salary_structures", params: { salary_structure: { name: "Bad", country_code: "IN", components: [ rules.first ] } },
                                        headers: auth_headers(hr_admin), as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json["details"]["base"].join).to include("exactly one balancing")
    end

    it "previews unsaved rules for a sample CTC" do
      post "/api/v1/salary_structures/preview", params: { annual_ctc: 1_000_000, salary_structure: { name: "x", country_code: "IN", components: rules } },
                                                headers: auth_headers(hr_admin), as: :json
      expect(response).to have_http_status(:ok)
      expect(json["rows"].find { _1["code"] == "BASIC" }["annual"]).to eq("500000.0")
    end

    it "refuses to delete a component used in a structure" do
      delete "/api/v1/salary_components/#{PayrollFixtures.component('BASIC').id}", headers: auth_headers(hr_admin)
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe "statutory rule sets" do
    it "creates drafts, validates against the schema, activates and retires" do
      post "/api/v1/statutory_rule_sets", params: { copy_from_id: rule_set.id, statutory_rule_set: { notes: "Budget update" } },
                                          headers: auth_headers(super_admin), as: :json
      expect(response).to have_http_status(:created)
      draft_id = json["id"]
      expect(json["status"]).to eq("draft")

      bad = PayrollFixtures.rules_params.deep_merge("pf" => { "employee_rate" => 150 })
      patch "/api/v1/statutory_rule_sets/#{draft_id}", params: { statutory_rule_set: { params: bad } },
                                                       headers: auth_headers(super_admin), as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json["details"]["params"].join).to include("/pf/employee_rate")

      good = PayrollFixtures.rules_params.deep_merge("pf" => { "wage_ceiling" => 21_000 })
      patch "/api/v1/statutory_rule_sets/#{draft_id}", params: { statutory_rule_set: { params: good } },
                                                       headers: auth_headers(super_admin), as: :json
      expect(json["diff_from_active"]).to eq([ { "path" => "/pf/wage_ceiling", "from" => 15_000, "to" => 21_000 } ])

      post "/api/v1/statutory_rule_sets/#{draft_id}/activate", headers: auth_headers(super_admin)
      expect(response).to have_http_status(:ok)
      expect(rule_set.reload).to be_retired
      expect(StatutoryRuleSet.active.where(financial_year: "2026-27").pluck(:id)).to eq([ draft_id ])

      patch "/api/v1/statutory_rule_sets/#{draft_id}", params: { statutory_rule_set: { notes: "x" } },
                                                       headers: auth_headers(super_admin), as: :json
      expect(response).to have_http_status(:forbidden) # active sets are immutable
      expect(AuditLog.where(action: "statutory_rule_set.activate").last.metadata["changes"]).to be_present
    end

    it "is managed only with statutory_settings.manage" do
      post "/api/v1/statutory_rule_sets", params: { copy_from_id: rule_set.id }, headers: auth_headers(create(:user, :finance_manager))
      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "tax declarations" do
    it "lets HR Manager enter declarations in scope, read-only for Finance" do
      manager = create(:user, :hr_manager, countries: [ "IN" ])
      put "/api/v1/employees/#{eng_in.id}/tax_declarations/2026-27",
          params: { tax_declaration: { regime: "old", items: { "80C" => "150000" }, monthly_rent: 20_000, metro_city: true } },
          headers: auth_headers(manager), as: :json
      expect(response).to have_http_status(:ok), response.body
      expect(eng_in.reload.tax_regime).to eq("old")

      put "/api/v1/employees/#{eng_in.id}/tax_declarations/2026-27", params: { tax_declaration: { items: { "BOGUS" => "1" } } },
          headers: auth_headers(manager), as: :json
      expect(response).to have_http_status(:unprocessable_content)

      put "/api/v1/employees/#{eng_us.id}/tax_declarations/2026-27", params: { tax_declaration: { regime: "old" } },
          headers: auth_headers(manager), as: :json
      expect(response).to have_http_status(:not_found)

      finance = create(:user, :finance_manager)
      get "/api/v1/employees/#{eng_in.id}/tax_declarations", headers: auth_headers(finance)
      expect(json["data"].first["items"]).to eq("80C" => "150000")
      expect(json["categories"]).to include("80C")
      put "/api/v1/employees/#{eng_in.id}/tax_declarations/2026-27", params: { tax_declaration: { regime: "new" } },
          headers: auth_headers(finance), as: :json
      expect(response).to have_http_status(:forbidden)
    end

    it "rejects a malformed financial year with 400, not a server error" do
      manager = create(:user, :hr_manager, countries: [ "IN" ])
      put "/api/v1/employees/#{eng_in.id}/tax_declarations/2026", params: { tax_declaration: { regime: "old" } },
          headers: auth_headers(manager), as: :json
      expect(response).to have_http_status(:bad_request)
      expect(json["error"]).to include("2026-27")
    end

    it "returns the declaration categories of the requested financial year" do
      next_params = PayrollFixtures.rules_params.deep_dup
      next_params["income_tax"]["declaration_categories"] = { "NEW80X" => { "label" => "New", "limit" => 1000, "regimes" => [ "old" ] } }
      create(:statutory_rule_set, financial_year: "2027-28", status: "active", params: next_params)
      get "/api/v1/employees/#{eng_in.id}/tax_declarations", params: { financial_year: "2027-28" }, headers: auth_headers(super_admin)
      expect(json["categories"].keys).to eq([ "NEW80X" ])
      get "/api/v1/employees/#{eng_in.id}/tax_declarations", params: { financial_year: "2026-27" }, headers: auth_headers(super_admin)
      expect(json["categories"]).to include("80C")
    end
  end

  describe "employee statutory fields and PII" do
    before { eng_in.update!(pan: "ABCDE1234F", bank_account_number: "123456789012", ifsc: "HDFC0001234", work_state: "KA") }

    it "encrypts PAN and bank account at rest" do
      raw = Employee.connection.select_one("SELECT pan, bank_account_number FROM employees WHERE id = #{eng_in.id}")
      expect(raw["pan"]).not_to include("ABCDE1234F")
      expect(raw["bank_account_number"]).not_to include("123456789012")
      expect(Employee.find_by(pan: "ABCDE1234F")).to eq(eng_in)
    end

    it "masks PII for HR Executive and shows it to Finance" do
      exec = create(:user, :hr_executive, departments: [ eng ])
      get "/api/v1/employees/#{eng_in.id}", headers: auth_headers(exec)
      expect(json["statutory"]).to include("pan" => "ABCDE****F", "bank_account_number" => "********9012", "pii_masked" => true)
      get "/api/v1/employees/#{eng_in.id}", headers: auth_headers(create(:user, :finance_manager))
      expect(json["statutory"]).to include("pan" => "ABCDE1234F", "pii_masked" => false)
    end

    it "validates PAN, IFSC and state with field errors" do
      patch "/api/v1/employees/#{eng_in.id}", params: { employee: { pan: "BAD", ifsc: "X", work_state: "ZZ" } },
                                              headers: auth_headers(hr_admin)
      expect(response).to have_http_status(:unprocessable_content)
      expect(json["details"].keys).to include("pan", "ifsc", "work_state")
    end
  end
end
