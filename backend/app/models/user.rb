class User < ApplicationRecord
  has_secure_password

  has_many :user_roles, dependent: :destroy
  has_many :roles, through: :user_roles
  has_many :access_scopes, dependent: :destroy
  has_many :sessions, dependent: :delete_all
  has_one :employee, dependent: :nullify

  normalizes :email, with: ->(email) { email.strip.downcase }

  validates :email, presence: true, uniqueness: { case_sensitive: false },
    format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :name, presence: true
  validates :password, length: { minimum: 8 }, allow_nil: true

  def permission_keys
    @permission_keys ||= Permission.joins(:roles)
      .where(roles: { id: user_roles.select(:role_id) })
      .distinct.pluck(:key).to_set
  end

  def permission?(key)
    active? && permission_keys.include?(key.to_s)
  end

  def org_wide?
    permission?(AccessControl::Matrix::ORG_WIDE)
  end

  def access_scope_resolver
    @access_scope_resolver ||= AccessControl::ScopeResolver.new(self)
  end

  def reload(*)
    @permission_keys = nil
    @access_scope_resolver = nil
    super
  end
end
