class CreateStatutoryRuleSetsAndTaxDeclarations < ActiveRecord::Migration[8.1]
  def change
    create_table :statutory_rule_sets do |t|
      t.string :country_code, null: false, limit: 2
      t.string :financial_year, null: false   # e.g. "2026-27"
      t.integer :version, null: false, default: 1
      t.string :status, null: false, default: "draft"
      t.jsonb :params, null: false, default: {}
      t.text :notes
      t.references :created_by, foreign_key: { to_table: :users }
      t.references :activated_by, foreign_key: { to_table: :users }
      t.datetime :activated_at
      t.timestamps
    end
    add_index :statutory_rule_sets, %i[country_code financial_year version], unique: true, name: "index_rule_sets_unique_version"
    add_index :statutory_rule_sets, %i[country_code financial_year], unique: true, where: "status = 'active'", name: "index_rule_sets_one_active"
    add_check_constraint :statutory_rule_sets, "status IN ('draft', 'active', 'retired')", name: "rule_sets_status_valid"

    create_table :tax_declarations do |t|
      t.references :employee, null: false, foreign_key: { on_delete: :cascade }
      t.string :financial_year, null: false
      t.string :regime, null: false, default: "new"
      t.jsonb :items, null: false, default: {}      # { "80C" => "150000", ... }
      t.decimal :monthly_rent, precision: 14, scale: 2, null: false, default: 0
      t.boolean :metro_city, null: false, default: false
      t.references :entered_by, foreign_key: { to_table: :users }
      t.timestamps
    end
    add_index :tax_declarations, %i[employee_id financial_year], unique: true
    add_check_constraint :tax_declarations, "regime IN ('new', 'old')", name: "tax_declarations_regime_valid"
  end
end
