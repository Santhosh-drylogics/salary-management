require "rails_helper"

RSpec.describe Api::V1::TaxDeclarationsController, type: :controller do
  let!(:user) { sign_in }
  let(:employee) { build_stubbed(:employee) }
  let(:employees) { fake_relation([ employee ], name: "employees", found: employee) }
  let(:updated_at) { Time.zone.local(2026, 5, 1, 9) }
  let(:declaration) do
    instance_double(TaxDeclaration, id: 21, employee_id: employee.id, financial_year: "2026-27", regime: "old",
                                    items: { "80C" => "150000" }, monthly_rent: BigDecimal("25000"), metro_city: true,
                                    updated_at:, entered_by: user, persisted?: true)
  end
  let(:serialized) do
    { "id" => 21, "employee_id" => employee.id, "financial_year" => "2026-27", "regime" => "old", "items" => { "80C" => "150000" },
      "monthly_rent" => "25000.0", "metro_city" => true, "updated_at" => updated_at.as_json,
      "entered_by" => { "id" => user.id, "name" => user.name } }
  end

  before do
    permit_all!
    scope_returns(Employee, employees)
  end

  describe "GET #index" do
    let(:declarations) { fake_relation([ declaration ], name: "declarations") }
    let(:rule_set) do
      instance_double(StatutoryRuleSet, params: { "income_tax" => { "declaration_categories" => { "80C" => { "cap" => 150_000 } } } })
    end

    before do
      scope_returns(TaxDeclaration, declarations)
      allow(PayrollSettings).to receive(:rule_set_for).and_return(rule_set)
    end

    it "lists the employee's declarations with today's declaration categories" do
      get :index, params: { employee_id: employee.id }

      expect(response).to have_http_status(:ok)
      expect(json).to eq("data" => [ serialized ], "categories" => { "80C" => { "cap" => 150_000 } })
      expect(employees).to have_received(:find).with(employee.id.to_s)
      expect(declarations).to have_received(:where).with(employee:)
      expect(declarations).to have_received(:order).with(financial_year: :desc)
      expect(controller).to have_received(:authorize).with(TaxDeclaration)
      expect(PayrollSettings).to have_received(:rule_set_for).with(Date.current)
    end

    it "uses the rule set of the requested financial year" do
      get :index, params: { employee_id: employee.id, financial_year: "2027-28" }

      expect(PayrollSettings).to have_received(:rule_set_for).with(Date.new(2027, 4, 1))
    end

    it "falls back to today for a malformed financial year" do
      get :index, params: { employee_id: employee.id, financial_year: "2027" }

      expect(PayrollSettings).to have_received(:rule_set_for).with(Date.current)
    end

    it "returns no categories when there is no rule set, and no author when unknown" do
      allow(PayrollSettings).to receive(:rule_set_for).and_return(nil)
      allow(declaration).to receive(:entered_by).and_return(nil)

      get :index, params: { employee_id: employee.id }

      expect(json["categories"]).to eq({})
      expect(json["data"].first["entered_by"]).to be_nil
    end

    it "is a 404 for an employee out of scope" do
      allow(employees).to receive(:find) { not_found! }

      get :index, params: { employee_id: 1 }

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "PUT #update" do
    let(:params) do
      { employee_id: employee.id, id: "2026-27",
        tax_declaration: { regime: "old", monthly_rent: "25000", metro_city: "true", entered_by_id: "1",
                           items: { "80C" => "150000", "80D" => "25000" } } }
    end

    before do
      allow(TaxDeclaration).to receive(:find_by).with(employee:, financial_year: "2026-27").and_return(declaration)
      allow(TaxDeclarations::Save).to receive(:call).and_return(declaration)
    end

    it "updates an existing declaration with the permitted attributes" do
      put :update, params: params

      expect(response).to have_http_status(:ok)
      expect(json).to eq(serialized)
      expect(controller).to have_received(:authorize).with(declaration, :update?)
      expect(TaxDeclarations::Save).to have_received(:call) do |actor:, employee:, financial_year:, attributes:|
        expect([ actor, employee, financial_year ]).to eq([ user, self.employee, "2026-27" ])
        expect(attributes.to_h).to eq("regime" => "old", "monthly_rent" => "25000", "metro_city" => "true",
                                      "items" => { "80C" => "150000", "80D" => "25000" })
      end
    end

    it "authorizes creation when the employee has no declaration for the year" do
      fresh = instance_double(TaxDeclaration, persisted?: false)
      allow(TaxDeclaration).to receive(:find_by).and_return(nil)
      allow(TaxDeclaration).to receive(:new).with(employee:, financial_year: "2026-27").and_return(fresh)

      put :update, params: params

      expect(response).to have_http_status(:ok)
      expect(controller).to have_received(:authorize).with(fresh, :create?)
    end

    it "treats items that aren't a hash as empty" do
      put :update, params: params.deep_merge(tax_declaration: { items: "80C" })

      expect(TaxDeclarations::Save).to have_received(:call) do |attributes:, **|
        expect(attributes.to_h["items"]).to eq({})
      end
    end

    it "leaves items out when they aren't sent" do
      put :update, params: { employee_id: employee.id, id: "2026-27", tax_declaration: { regime: "new" } }

      expect(TaxDeclarations::Save).to have_received(:call) do |attributes:, **|
        expect(attributes.to_h).to eq("regime" => "new")
      end
    end

    it "is a 400 for a malformed financial year, before any authorization" do
      put :update, params: params.merge(id: "2026")

      expect(response).to have_http_status(:bad_request)
      expect(json).to eq("error" => "financial year must look like 2026-27")
      expect(controller).not_to have_received(:authorize)
    end

    it "is a 400 without a tax_declaration payload" do
      put :update, params: { employee_id: employee.id, id: "2026-27" }

      expect(response).to have_http_status(:bad_request)
    end

    it "is a 403 when the viewer may not edit declarations" do
      forbid!(query: "update?")

      put :update, params: params

      expect(response).to have_http_status(:forbidden)
      expect(TaxDeclarations::Save).not_to have_received(:call)
    end
  end
end
