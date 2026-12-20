class CreateExportFiles < ActiveRecord::Migration[8.1]
  def change
    create_table :export_files do |t|
      t.string :kind, null: false
      t.string :status, null: false, default: "pending"
      t.jsonb :params, null: false, default: {}
      t.references :requested_by, null: false, foreign_key: { to_table: :users, on_delete: :cascade }
      t.integer :row_count
      t.text :error
      t.datetime :completed_at
      t.datetime :expires_at, null: false
      t.timestamps
    end
    add_index :export_files, :expires_at
    add_check_constraint :export_files, "status IN ('pending', 'processing', 'completed', 'failed')", name: "export_files_status_valid"
  end
end
