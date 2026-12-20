class AuditLog < ApplicationRecord
  belongs_to :user, optional: true

  enum :outcome, { allowed: "allowed", denied: "denied" }, validate: true

  validates :action, presence: true

  def readonly? = persisted?
end
