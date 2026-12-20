# A salary record becomes a compensation: annual CTC + the structure that
# breaks it down. Existing rows are preserved (amount → annual_ctc).
class RenameSalariesToCompensations < ActiveRecord::Migration[8.1]
  def change
    remove_check_constraint :salaries, "amount > 0", name: "salaries_amount_positive"
    remove_check_constraint :salaries, "status IN ('pending', 'approved')", name: "salaries_status_valid"
    rename_table :salaries, :compensations
    rename_column :compensations, :amount, :annual_ctc
    rename_column :compensations, :effective_date, :effective_from
    add_reference :compensations, :salary_structure, foreign_key: true
    add_check_constraint :compensations, "annual_ctc > 0", name: "compensations_ctc_positive"
    add_check_constraint :compensations, "status IN ('pending', 'approved')", name: "compensations_status_valid"
    add_index :compensations, %i[employee_id status effective_from]
  end
end
