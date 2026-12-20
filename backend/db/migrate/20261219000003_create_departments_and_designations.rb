class CreateDepartmentsAndDesignations < ActiveRecord::Migration[8.1]
  def change
    create_table :departments do |t|
      t.string :name, null: false
      t.string :code, null: false
      t.timestamps
    end
    add_index :departments, :code, unique: true

    create_table :designations do |t|
      t.string :name, null: false
      t.references :department, null: false, foreign_key: true
      t.integer :level, null: false, default: 1
      t.text :description
      t.boolean :active, null: false, default: true
      t.timestamps
    end
    add_index :designations, %i[department_id name], unique: true
  end
end
