class CreateAuditLogs < ActiveRecord::Migration[8.1]
  def change
    create_table :audit_logs do |t|
      t.references :user, foreign_key: { on_delete: :nullify }
      t.string :action, null: false
      t.string :resource_type
      t.bigint :resource_id
      t.string :outcome, null: false
      t.jsonb :metadata, null: false, default: {}
      t.string :ip_address
      t.datetime :created_at, null: false
    end
    add_index :audit_logs, %i[resource_type resource_id]
    add_index :audit_logs, :created_at
    add_index :audit_logs, :outcome
  end
end
