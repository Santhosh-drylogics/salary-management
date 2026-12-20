class Department < ApplicationRecord
  has_many :designations, dependent: :restrict_with_error
  has_many :employees, dependent: :restrict_with_error

  normalizes :code, with: ->(code) { code.strip.upcase }

  validates :name, presence: true
  validates :code, presence: true, uniqueness: true
end
