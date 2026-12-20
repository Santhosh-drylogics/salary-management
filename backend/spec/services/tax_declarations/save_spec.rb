require "rails_helper"

RSpec.describe TaxDeclarations::Save do
  let(:employee) { create(:employee, country_code: "IN", tax_regime: "new") }
  let(:actor) { create(:user, :hr_manager, countries: [ "IN" ]) }
  let(:attributes) { { "regime" => "old", "items" => { "80C" => 150_000, "80D" => "", "80E" => nil }, "monthly_rent" => 20_000, "metro_city" => true, "entered_by_id" => 0 } }

  around { |example| travel_to(Date.new(2026, 6, 15)) { example.run } }

  before do
    PayrollFixtures.rule_set!
    allow(AuditLogger).to receive(:log)
    allow(AuditLogger).to receive(:denied)
  end

  def save(fy = "2026-27", attrs = attributes, as: actor) = described_class.call(actor: as, employee:, financial_year: fy, attributes: attrs)

  it "creates the declaration, drops blank items, follows the regime on the employee and audits it" do
    declaration = save

    expect(declaration).to be_persisted
    expect(declaration).to have_attributes(regime: "old", items: { "80C" => "150000" }, monthly_rent: 20_000, metro_city: true,
                                           entered_by: actor, financial_year: "2026-27")
    expect(employee.reload.tax_regime).to eq("old")
    expect(AuditLogger).to have_received(:log).with(
      action: "tax_declaration.save", actor:, resource: declaration,
      metadata: { employee_id: employee.id, financial_year: "2026-27",
                  before: { "regime" => "new", "items" => {}, "monthly_rent" => "0.0", "metro_city" => false },
                  after: { "regime" => "old", "items" => { "80C" => "150000" }, "monthly_rent" => "20000.0", "metro_city" => true } }
    )
  end

  it "updates an existing declaration, auditing the previous values" do
    existing = TaxDeclaration.create!(employee:, financial_year: "2026-27", regime: "old", items: { "80C" => "1000" })
    declaration = save("2026-27", { regime: "new", items: {} })

    expect(declaration).to eq(existing)
    expect(existing.reload).to have_attributes(regime: "new", items: {})
    expect(AuditLogger).to have_received(:log).with(hash_including(metadata: hash_including(
      before: hash_including("regime" => "old", "items" => { "80C" => "1000" }), after: hash_including("regime" => "new", "items" => {})
    )))
  end

  it "leaves the employee's default regime alone for another financial year" do
    PayrollFixtures.rule_set!(financial_year: "2025-26")
    save("2025-26")
    expect(employee.reload.tax_regime).to eq("new")
  end

  it "rejects categories the year's rule set doesn't know" do
    expect { save("2026-27", { regime: "old", items: { "80C" => 1, "99Z" => 5 } }) }
      .to raise_error(ActiveRecord::RecordInvalid, /unknown categories: 99Z/).and not_change(TaxDeclaration, :count)
    expect(employee.reload.tax_regime).to eq("new")
  end

  it "falls back to today's rule set when the year has no active one" do
    expect(save("2030-31", { regime: "old", items: { "80C" => 1 } })).to be_persisted
  end

  it "allows no categories when there is no rule set at all" do
    StatutoryRuleSet.delete_all
    expect { save("2026-27", { regime: "old", items: { "80C" => 1 } }) }.to raise_error(ActiveRecord::RecordInvalid, /unknown categories: 80C/)
    expect(save("2026-27", { regime: "old", items: {} })).to be_persisted
  end

  it "allows no categories when the rule set lists none" do
    rule_set = StatutoryRuleSet.active.first
    rule_set.update_columns(params: rule_set.params.merge("income_tax" => rule_set.params["income_tax"].except("declaration_categories")))
    expect { save("2026-27", { regime: "old", items: { "80C" => 1 } }) }.to raise_error(ActiveRecord::RecordInvalid, /80C/)
  end

  it "raises model validation errors" do
    expect { save("2026-27", { regime: "old", monthly_rent: -1 }) }.to raise_error(ActiveRecord::RecordInvalid, /Monthly rent/)
  end

  it "denies an actor without tax_declarations.manage" do
    expect { save(as: create(:user, :hr_executive, countries: [ "IN" ])) }
      .to raise_error(ApplicationService::AuditedNotAuthorizedError).and not_change(TaxDeclaration, :count)
    expect(AuditLogger).to have_received(:denied).with(hash_including(action: "tax_declaration.save", resource: nil,
                                                                      metadata: { query: "create?", source: described_class.name }))
  end

  it "re-authorizes an update against the stored declaration" do
    existing = TaxDeclaration.create!(employee:, financial_year: "2026-27")
    expect { save(as: create(:user, :hr_manager, countries: [ "US" ])) }.to raise_error(ApplicationService::AuditedNotAuthorizedError)
    expect(AuditLogger).to have_received(:denied).with(hash_including(resource: existing, metadata: hash_including(query: "update?")))
  end

  it "rolls back the declaration and the regime when the audit entry can't be written" do
    allow(AuditLogger).to receive(:log).and_raise(ActiveRecord::RecordInvalid)
    expect { save }.to raise_error(ActiveRecord::RecordInvalid).and not_change(TaxDeclaration, :count)
    expect(employee.reload.tax_regime).to eq("new")
  end
end
