class Employee < ApplicationRecord
  belongs_to :department
  belongs_to :designation
  belongs_to :user, optional: true
  has_many :compensations, dependent: :destroy
  has_many :tax_declarations, dependent: :destroy
  has_many :payroll_entries, dependent: :restrict_with_error
  has_many :payroll_inputs, dependent: :destroy

  # PII encrypted at rest. PAN is deterministic so it can be looked up and kept unique.
  encrypts :pan, deterministic: true
  encrypts :bank_account_number

  enum :tax_regime, { new: "new", old: "old" }, prefix: :regime, validate: true

  normalizes :country_code, with: ->(code) { code.strip.upcase }
  normalizes :email, with: ->(email) { email.strip.downcase }
  normalizes :pan, :ifsc, :work_state, with: ->(v) { v.strip.upcase.presence }
  normalizes :uan, :esi_number, :bank_account_number, with: ->(v) { v.gsub(/\s/, "").presence }

  validates :employee_code, presence: true, uniqueness: true
  validates :first_name, :last_name, presence: true
  validates :email, presence: true, uniqueness: true, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :country_code, presence: true, format: { with: /\A[A-Z]{2}\z/ }
  validates :pan, format: { with: India::PAN_FORMAT, message: "must look like ABCDE1234F" }, uniqueness: true, allow_nil: true
  validates :ifsc, format: { with: India::IFSC_FORMAT, message: "must look like HDFC0001234" }, allow_nil: true
  validates :uan, format: { with: India::UAN_FORMAT, message: "must be 12 digits" }, allow_nil: true
  validates :esi_number, format: { with: India::ESI_FORMAT, message: "must be 10 or 17 digits" }, allow_nil: true
  validates :work_state, inclusion: { in: India::STATES.keys, message: "is not an Indian state code" }, allow_nil: true
  validates :bank_account_number, format: { with: /\A\d{6,18}\z/, message: "must be 6–18 digits" }, allow_nil: true
  validate :designation_belongs_to_department
  validate :leaving_after_joining

  scope :search, lambda { |term|
    next all if term.blank?

    pattern = "%#{sanitize_sql_like(term.strip)}%"
    where("employees.first_name ILIKE :p OR employees.last_name ILIKE :p OR " \
          "employees.email ILIKE :p OR employees.employee_code ILIKE :p", p: pattern)
  }
  scope :india, -> { where(country_code: "IN") }

  def full_name = "#{first_name} #{last_name}"

  # Latest approved compensation in force on `date` (default today).
  def current_compensation(date = Date.current)
    compensations.select { |c| c.approved? && c.effective_from <= date }.max_by(&:effective_from)
  end

  def employed_during?(from, to)
    (date_of_joining.nil? || date_of_joining <= to) && (date_of_leaving.nil? || date_of_leaving >= from)
  end

  private

  def designation_belongs_to_department
    return if designation.nil? || department.nil?

    errors.add(:designation, "must belong to the employee's department") if designation.department != department
  end

  def leaving_after_joining
    return if date_of_leaving.nil? || date_of_joining.nil? || date_of_leaving >= date_of_joining

    errors.add(:date_of_leaving, "must be on or after the date of joining")
  end
end
