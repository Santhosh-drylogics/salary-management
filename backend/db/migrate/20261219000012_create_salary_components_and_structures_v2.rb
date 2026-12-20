class CreateSalaryComponentsAndStructuresV2 < ActiveRecord::Migration[8.1]
  def up
    create_table :salary_components do |t|
      t.string :code, null: false
      t.string :name, null: false
      t.string :kind, null: false            # earning | deduction | employer_contribution
      t.string :statutory_code               # pf_employee, pf_employer, esi_employee, esi_employer, pt, tds, gratuity
      t.boolean :taxable, null: false, default: true
      t.boolean :prorate_on_lop, null: false, default: true
      t.boolean :pf_wage, null: false, default: false
      t.boolean :esi_wage, null: false, default: true
      t.integer :display_order, null: false, default: 100
      t.boolean :active, null: false, default: true
      t.timestamps
    end
    add_index :salary_components, :code, unique: true
    add_index :salary_components, :statutory_code, unique: true, where: "statutory_code IS NOT NULL"
    add_check_constraint :salary_components, "kind IN ('earning', 'deduction', 'employer_contribution')", name: "salary_components_kind_valid"

    # The Phase 0 free-form structures are replaced by versioned, rule-based structures.
    drop_table :salary_structures
    create_table :salary_structures do |t|
      t.string :name, null: false
      t.string :country_code, null: false, limit: 2
      t.integer :version, null: false, default: 1
      t.bigint :lineage_id                    # id of version 1; shared by all versions
      t.boolean :active, null: false, default: true
      t.boolean :ctc_includes_employer_contributions, null: false, default: true
      t.text :description
      t.timestamps
    end
    add_index :salary_structures, %i[lineage_id version], unique: true
    add_index :salary_structures, %i[country_code name version], unique: true

    create_table :structure_components do |t|
      t.references :salary_structure, null: false, foreign_key: { on_delete: :cascade }
      t.references :salary_component, null: false, foreign_key: true
      t.string :calc_type, null: false        # percent_of_ctc | percent_of_component | fixed | balancing
      t.decimal :value, precision: 14, scale: 4, null: false, default: 0
      t.references :base_component, foreign_key: { to_table: :salary_components }
      t.integer :position, null: false, default: 0
      t.timestamps
    end
    add_index :structure_components, %i[salary_structure_id salary_component_id], unique: true, name: "index_structure_components_unique"
    add_check_constraint :structure_components,
      "calc_type IN ('percent_of_ctc', 'percent_of_component', 'fixed', 'balancing')", name: "structure_components_calc_type_valid"
    add_check_constraint :structure_components, "value >= 0", name: "structure_components_value_non_negative"
  end

  def down
    drop_table :structure_components
    drop_table :salary_structures
    drop_table :salary_components
    create_table :salary_structures do |t|
      t.string :name, null: false
      t.string :country_code, null: false, limit: 2
      t.jsonb :components, null: false, default: {}
      t.timestamps
    end
  end
end
