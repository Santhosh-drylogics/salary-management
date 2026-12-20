class CreateAccessScopes < ActiveRecord::Migration[8.1]
  def change
    create_table :access_scopes do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :scope_type, null: false
      t.references :department, foreign_key: { on_delete: :cascade }
      t.string :country_code, limit: 2
      t.timestamps
    end
    add_check_constraint :access_scopes,
      "(scope_type = 'department' AND department_id IS NOT NULL AND country_code IS NULL) OR " \
      "(scope_type = 'country' AND country_code IS NOT NULL AND department_id IS NULL)",
      name: "access_scopes_target_matches_type"
    add_index :access_scopes, %i[user_id scope_type department_id country_code], unique: true,
      name: "index_access_scopes_uniqueness"
  end
end
