class CreatePayrollTables < ActiveRecord::Migration[8.1]
  def up
    create_table :payroll_runs do |t|
      t.date :period, null: false                      # first day of the month
      t.string :status, null: false, default: "draft"  # draft computing computed failed approved
      t.references :statutory_rule_set, null: false, foreign_key: true
      t.references :prepared_by, null: false, foreign_key: { to_table: :users }
      t.references :approved_by, foreign_key: { to_table: :users }
      t.datetime :approved_at
      t.datetime :computed_at
      t.boolean :needs_recompute, null: false, default: false
      t.integer :total_employees, null: false, default: 0
      t.integer :computed_count, null: false, default: 0
      t.integer :error_count, null: false, default: 0
      t.jsonb :totals, null: false, default: {}
      t.timestamps
    end
    add_index :payroll_runs, :period, unique: true
    add_index :payroll_runs, %i[status period]
    add_check_constraint :payroll_runs, "status IN ('draft', 'computing', 'computed', 'failed', 'approved')", name: "payroll_runs_status_valid"
    add_check_constraint :payroll_runs, "EXTRACT(DAY FROM period) = 1", name: "payroll_runs_period_first_of_month"

    create_table :payroll_inputs do |t|
      t.references :payroll_run, null: false, foreign_key: { on_delete: :cascade }
      t.references :employee, null: false, foreign_key: { on_delete: :cascade }
      t.decimal :lop_days, precision: 5, scale: 2, null: false, default: 0
      t.jsonb :items, null: false, default: []  # [{ "label", "kind" (earning|deduction), "amount", "taxable" }]
      t.references :updated_by, foreign_key: { to_table: :users }
      t.timestamps
    end
    add_index :payroll_inputs, %i[payroll_run_id employee_id], unique: true
    add_check_constraint :payroll_inputs, "lop_days >= 0 AND lop_days <= 31", name: "payroll_inputs_lop_range"

    create_table :payroll_entries do |t|
      t.references :payroll_run, null: false, foreign_key: { on_delete: :cascade }
      t.references :employee, null: false, foreign_key: true
      t.string :status, null: false, default: "ok"   # ok | error
      t.text :error
      t.decimal :paid_days, precision: 5, scale: 2, null: false, default: 0
      t.decimal :lop_days, precision: 5, scale: 2, null: false, default: 0
      t.decimal :gross, precision: 14, scale: 2, null: false, default: 0
      t.decimal :total_deductions, precision: 14, scale: 2, null: false, default: 0
      t.decimal :net_pay, precision: 14, scale: 2, null: false, default: 0
      t.decimal :employer_cost, precision: 14, scale: 2, null: false, default: 0
      t.jsonb :snapshot, null: false, default: {}
      t.jsonb :trace, null: false, default: []
      t.timestamps
    end
    add_index :payroll_entries, %i[payroll_run_id employee_id], unique: true
    add_index :payroll_entries, %i[employee_id payroll_run_id]
    add_check_constraint :payroll_entries, "status IN ('ok', 'error')", name: "payroll_entries_status_valid"

    create_table :payroll_line_items do |t|
      t.references :payroll_entry, null: false, foreign_key: { on_delete: :cascade }
      t.string :component_code, null: false
      t.string :name, null: false
      t.string :kind, null: false   # earning | deduction | employer_contribution
      t.decimal :amount, precision: 14, scale: 2, null: false
      t.boolean :taxable, null: false, default: false
      t.integer :display_order, null: false, default: 100
    end
    add_index :payroll_line_items, %i[payroll_entry_id component_code], unique: true, name: "index_line_items_unique_component"

    # Locked means locked: once a run is approved, its entries, line items and
    # inputs cannot be inserted, changed or deleted, even with raw SQL.
    execute <<~SQL
      CREATE FUNCTION payroll_run_locked(run_id bigint) RETURNS boolean AS $$
        SELECT EXISTS (SELECT 1 FROM payroll_runs WHERE id = run_id AND status = 'approved');
      $$ LANGUAGE sql STABLE;

      CREATE FUNCTION payroll_reject_locked_change() RETURNS trigger AS $$
      DECLARE
        rid bigint;
      BEGIN
        IF TG_TABLE_NAME = 'payroll_line_items' THEN
          SELECT payroll_run_id INTO rid FROM payroll_entries
            WHERE id = COALESCE(NEW.payroll_entry_id, OLD.payroll_entry_id);
        ELSE
          rid := COALESCE(NEW.payroll_run_id, OLD.payroll_run_id);
        END IF;
        IF payroll_run_locked(rid) THEN
          RAISE EXCEPTION 'payroll run % is approved and locked', rid USING ERRCODE = 'P0001';
        END IF;
        RETURN COALESCE(NEW, OLD);
      END;
      $$ LANGUAGE plpgsql;

      CREATE TRIGGER payroll_entries_lock BEFORE INSERT OR UPDATE OR DELETE ON payroll_entries
        FOR EACH ROW EXECUTE FUNCTION payroll_reject_locked_change();
      CREATE TRIGGER payroll_line_items_lock BEFORE INSERT OR UPDATE OR DELETE ON payroll_line_items
        FOR EACH ROW EXECUTE FUNCTION payroll_reject_locked_change();
      CREATE TRIGGER payroll_inputs_lock BEFORE INSERT OR UPDATE OR DELETE ON payroll_inputs
        FOR EACH ROW EXECUTE FUNCTION payroll_reject_locked_change();

      -- An approved run itself can no longer change (except being read).
      CREATE FUNCTION payroll_run_reject_change_after_approval() RETURNS trigger AS $$
      BEGIN
        IF OLD.status = 'approved' THEN
          RAISE EXCEPTION 'payroll run % is approved and locked', OLD.id USING ERRCODE = 'P0001';
        END IF;
        RETURN COALESCE(NEW, OLD);
      END;
      $$ LANGUAGE plpgsql;
      CREATE TRIGGER payroll_runs_lock BEFORE UPDATE OR DELETE ON payroll_runs
        FOR EACH ROW EXECUTE FUNCTION payroll_run_reject_change_after_approval();
    SQL
  end

  def down
    execute <<~SQL
      DROP TRIGGER IF EXISTS payroll_runs_lock ON payroll_runs;
      DROP TRIGGER IF EXISTS payroll_inputs_lock ON payroll_inputs;
      DROP TRIGGER IF EXISTS payroll_line_items_lock ON payroll_line_items;
      DROP TRIGGER IF EXISTS payroll_entries_lock ON payroll_entries;
      DROP FUNCTION IF EXISTS payroll_run_reject_change_after_approval();
      DROP FUNCTION IF EXISTS payroll_reject_locked_change();
      DROP FUNCTION IF EXISTS payroll_run_locked(bigint);
    SQL
    drop_table :payroll_line_items
    drop_table :payroll_entries
    drop_table :payroll_inputs
    drop_table :payroll_runs
  end
end
