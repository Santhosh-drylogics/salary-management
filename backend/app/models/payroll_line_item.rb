class PayrollLineItem < ApplicationRecord
  belongs_to :payroll_entry

  validates :component_code, :name, :kind, presence: true
end
