class CreateRbac < ActiveRecord::Migration[8.1]
  def change
    create_table :roles do |t|
      t.string :key, null: false
      t.string :name, null: false
      t.text :description
      t.timestamps
    end
    add_index :roles, :key, unique: true

    create_table :permissions do |t|
      t.string :key, null: false
      t.text :description
      t.timestamps
    end
    add_index :permissions, :key, unique: true

    create_table :user_roles do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.references :role, null: false, foreign_key: { on_delete: :cascade }
      t.timestamps
    end
    add_index :user_roles, %i[user_id role_id], unique: true

    create_table :role_permissions do |t|
      t.references :role, null: false, foreign_key: { on_delete: :cascade }
      t.references :permission, null: false, foreign_key: { on_delete: :cascade }
      t.timestamps
    end
    add_index :role_permissions, %i[role_id permission_id], unique: true
  end
end
