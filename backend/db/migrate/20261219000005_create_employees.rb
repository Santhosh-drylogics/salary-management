class CreateEmployees < ActiveRecord::Migration[8.1]
  def change
    create_table :employees do |t|
      t.string :employee_code, null: false
      t.string :first_name, null: false
      t.string :last_name, null: false
      t.string :email, null: false
      t.references :department, null: false, foreign_key: true
      t.references :designation, null: false, foreign_key: true
      t.string :country_code, null: false, limit: 2
      t.references :user, foreign_key: { on_delete: :nullify }, index: { unique: true }
      t.boolean :active, null: false, default: true
      t.timestamps
    end
    add_index :employees, :employee_code, unique: true
    add_index :employees, :email, unique: true
    add_index :employees, :country_code
  end
end
