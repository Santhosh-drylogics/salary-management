class AddStatutoryFieldsToEmployees < ActiveRecord::Migration[8.1]
  def change
    change_table :employees, bulk: true do |t|
      t.date :date_of_joining
      t.date :date_of_leaving
      t.text :pan                  # encrypted (deterministic)
      t.string :uan, limit: 12
      t.string :esi_number, limit: 17
      t.string :work_state, limit: 2   # Indian state code, drives Professional Tax
      t.text :bank_account_number  # encrypted
      t.string :ifsc, limit: 11
      t.boolean :pf_opted_out, null: false, default: false
      t.string :tax_regime, null: false, default: "new"
    end
    add_index :employees, :pan, unique: true, where: "pan IS NOT NULL"
    add_check_constraint :employees, "tax_regime IN ('new', 'old')", name: "employees_tax_regime_valid"
    add_check_constraint :employees, "date_of_leaving IS NULL OR date_of_joining IS NULL OR date_of_leaving >= date_of_joining",
      name: "employees_leaving_after_joining"
  end
end
