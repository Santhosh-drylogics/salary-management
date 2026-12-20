# frozen_string_literal: true

# Records sensitive authorization and salary operations. Writes to the
# audit_logs table (queryable via the API) and to the Rails log under a
# fixed tag so log shipping can pick it up.
class AuditLogger
  def self.log(action:, outcome: :allowed, actor: Current.user, resource: nil, metadata: {})
    entry = AuditLog.create!(
      user: actor,
      action: action,
      outcome: outcome,
      resource_type: resource&.class&.base_class&.name,
      resource_id: resource&.id,
      metadata: metadata.merge(request_id: Current.request_id).compact,
      ip_address: Current.ip_address
    )
    Rails.logger.info(
      "[AUDIT] outcome=#{outcome} action=#{action} user_id=#{actor&.id.inspect} " \
      "resource=#{entry.resource_type}##{entry.resource_id.inspect}"
    )
    entry
  end

  def self.denied(action:, actor: Current.user, resource: nil, metadata: {})
    log(action:, outcome: :denied, actor:, resource:, metadata:)
  end
end
