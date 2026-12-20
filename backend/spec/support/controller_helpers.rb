# Controller unit specs (spec/controllers) run without the database: the
# session lookup, Pundit and services are stubbed, so each spec checks only
# what the controller itself does: params, status codes and the JSON it renders.
module ControllerHelpers
  # Signs in a stubbed, active user. `permissions` feeds User#permission?.
  def sign_in(user = nil, permissions: [])
    user ||= build_stubbed(:user, active: true)
    allow(user).to receive(:permission?) { |key| permissions.include?(key.to_s) }
    allow(user).to receive(:active?).and_return(true)
    session = instance_double(Session, user:, touch_last_seen!: true)
    allow(Session).to receive(:find_live).and_return(session)
    request.headers["X-Requested-With"] = "XMLHttpRequest"
    user
  end

  # Lets every `authorize` call through (returning the record, as Pundit does)
  # and every `policy_scope` return the scope it was given, or `scope_result`.
  def permit_all!(scope_result: nil)
    allow(controller).to receive(:authorize) { |record, *| record.is_a?(Array) ? record.last : record }
    allow(controller).to receive(:policy_scope) { |scope, *| scope_result || scope }
    allow(controller).to receive(:verify_authorized)
    allow(controller).to receive(:verify_policy_scoped)
  end

  # Makes `authorize` refuse, as a policy would.
  def forbid!(query: "show?")
    allow(controller).to receive(:authorize).and_raise(Pundit::NotAuthorizedError.new(query:))
    allow(AuditLogger).to receive(:denied)
  end

  def json = JSON.parse(response.body)
end

RSpec.configure do |config|
  config.include ControllerHelpers, type: :controller
  config.before(type: :controller) { request.headers["Accept"] = "application/json" }
end
