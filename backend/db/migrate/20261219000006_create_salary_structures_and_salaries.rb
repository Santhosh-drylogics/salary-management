class CreateSalaryStructuresAndSalaries < ActiveRecord::Migration[8.1]
  def change
    create_table :salary_structures do |t|
      t.string :name, null: false
      t.string :country_code, null: false, limit: 2
      t.jsonb :components, null: false, default: {}
      t.timestamps
    end
    add_index :salary_structures, %i[country_code name], unique: true

    create_table :salaries do |t|
      t.references :employee, null: false, foreign_key: { on_delete: :cascade }
      t.decimal :amount, precision: 14, scale: 2, null: false
      t.string :currency, null: false, limit: 3
      t.date :effective_date, null: false
      t.string :status, null: false, default: "pending"
      t.references :created_by, null: false, foreign_key: { to_table: :users }
      t.references :approved_by, foreign_key: { to_table: :users }
      t.datetime :approved_at
      t.timestamps
    end
    add_check_constraint :salaries, "amount > 0", name: "salaries_amount_positive"
    add_check_constraint :salaries, "status IN ('pending', 'approved')", name: "salaries_status_valid"
  end
end
