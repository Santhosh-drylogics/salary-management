# A job title within a department (e.g. "Senior Engineer", level 3).
# Designations describe the employee's position and are deliberately
# unrelated to the system roles that grant application permissions.
class Designation < ApplicationRecord
  belongs_to :department
  has_many :employees, dependent: :restrict_with_error

  validates :name, presence: true, uniqueness: { scope: :department_id }
  validates :level, presence: true, numericality: { only_integer: true, greater_than: 0 }

  scope :active, -> { where(active: true) }
end
