# frozen_string_literal: true

# Base for services that mutate sensitive data. Services authorize the actor
# themselves (in addition to controllers) so they stay safe when invoked from
# jobs, the console or other entry points.
class ApplicationService
  # Raised when the denial has already been written to the audit log, so the
  # controller does not log it a second time.
  class AuditedNotAuthorizedError < Pundit::NotAuthorizedError; end

  # A business rule refused the operation (e.g. approving a run with errors).
  # Rendered as 422 with the message.
  class Invalid < StandardError; end

  def self.call(...) = new(...).call

  private

  def authorize!(actor, record, query, action:)
    policy = Pundit.policy!(actor, record)
    return if policy.public_send(query)

    deny!(action:, actor:, record:, metadata: { query: query.to_s }, query:, policy:)
  end

  # Checks the actor, then locks the record's row and checks again inside one
  # transaction (another request may have changed it in between), then yields
  # inside that transaction. Returns the block's value.
  def authorize_locked!(actor, record, query, action:)
    authorize!(actor, record, query, action:)
    record.class.transaction do
      record.lock!
      authorize!(actor, record, query, action:)
      yield
    end
  end

  def deny!(action:, actor:, record:, metadata: {}, message: nil, query: nil, policy: nil)
    AuditLogger.denied(action:, actor:, resource: record.try(:persisted?) ? record : nil,
                       metadata: metadata.merge(source: self.class.name))
    raise AuditedNotAuthorizedError.new(message || { query:, record:, policy: })
  end
end
