require "rails_helper"

RSpec.describe Api::V1::BaseController do
  # A real subclass whose actions exercise the inherited before/after actions
  # and rescue handlers. `show` raises whatever `params[:id]` names.
  controller(described_class) do
    def index
      policy_scope(User) if params[:scoped]
      render json: { user_id: current_user.id, current_user_id: Current.user&.id, ip: Current.ip_address,
                     request_id: Current.request_id }
    end

    def show
      authorize(:dashboard, :show?) if params[:authorized]
      raise_named_error(params[:id])
      render json: { ok: true }
    end

    def create
      skip_authorization
      render json: { ok: true }, status: :created
    end

    private

    def raise_named_error(name)
      case name
      when "not_found" then raise ActiveRecord::RecordNotFound
      when "invalid" then raise ActiveRecord::RecordInvalid, Department.new.tap { |d| d.errors.add(:name, "can't be blank") }
      when "missing" then params.require(:department)
      when "service" then raise ApplicationService::Invalid, "Run has errors"
      when "payroll" then raise Payroll::Error, "No rule set"
      when "locked" then raise ActiveRecord::StatementInvalid, "PG::RaiseException: payroll run 4 is approved and locked"
      when "sql" then raise ActiveRecord::StatementInvalid, "PG::SyntaxError"
      when "denied" then raise Pundit::NotAuthorizedError.new(query: "update?", record: Thread.current[:denied_record])
      when "audited" then raise ApplicationService::AuditedNotAuthorizedError.new(query: "approve?")
      end
    end
  end

  after { Thread.current[:denied_record] = nil }

  describe "authentication" do
    it "returns 401 without a live session" do
      allow(Session).to receive(:find_live).and_return(nil)

      get :index

      expect(response).to have_http_status(:unauthorized)
      expect(json).to eq("error" => "Authentication required")
    end

    it "returns 401 when the session's user has been deactivated" do
      user = build_stubbed(:user, active: false)
      allow(Session).to receive(:find_live).and_return(instance_double(Session, user:))

      get :index

      expect(response).to have_http_status(:unauthorized)
    end

    it "returns 401 when the session has no user" do
      allow(Session).to receive(:find_live).and_return(instance_double(Session, user: nil))

      get :index

      expect(response).to have_http_status(:unauthorized)
    end

    it "looks the session up by the token in the encrypted cookie" do
      sign_in
      cookies.encrypted[described_class::SESSION_COOKIE] = "raw-token"
      allow(controller).to receive(:verify_policy_scoped)

      get :index

      expect(Session).to have_received(:find_live).with("raw-token")
    end

    it "sets the current user and request context, and touches the session" do
      user = sign_in
      session = Session.find_live(nil)
      allow(controller).to receive(:verify_policy_scoped)
      # The test harness builds a fresh request per call and scrubs action_dispatch.* env keys.
      allow_any_instance_of(ActionDispatch::Request).to receive(:request_id).and_return("req-123") # rubocop:disable RSpec/AnyInstance

      get :index

      expect(response).to have_http_status(:ok)
      expect(json).to include("user_id" => user.id, "current_user_id" => user.id, "ip" => "0.0.0.0", "request_id" => "req-123")
      expect(session).to have_received(:touch_last_seen!)
    end
  end

  describe "CSRF header" do
    before { sign_in }

    it "refuses a state-changing request without X-Requested-With" do
      request.headers["X-Requested-With"] = nil

      post :create

      expect(response).to have_http_status(:forbidden)
      expect(json).to eq("error" => "Missing X-Requested-With header")
    end

    it "accepts a state-changing request carrying the header" do
      post :create

      expect(response).to have_http_status(:created)
    end

    it "does not require the header on GET" do
      request.headers["X-Requested-With"] = nil
      allow(controller).to receive(:verify_policy_scoped)

      get :index

      expect(response).to have_http_status(:ok)
    end

    it "does not require the header on HEAD" do
      request.headers["X-Requested-With"] = nil
      allow(controller).to receive(:verify_policy_scoped)

      head :index

      expect(response).to have_http_status(:ok)
    end
  end

  describe "authorization guards" do
    before { sign_in }

    it "raises when an index action skips policy_scope" do
      expect { get :index }.to raise_error(Pundit::PolicyScopingNotPerformedError)
    end

    it "passes when an index action uses policy_scope" do
      get :index, params: { scoped: "1" }

      expect(response).to have_http_status(:ok)
    end

    it "raises when a non-index action skips authorize" do
      expect { get :show, params: { id: "ok" } }.to raise_error(Pundit::AuthorizationNotPerformedError)
    end

    it "passes when a non-index action authorizes" do
      sign_in(permissions: %w[employees.read])

      get :show, params: { id: "ok", authorized: "1" }

      expect(response).to have_http_status(:ok)
    end

    it "renders 403 when the policy refuses" do
      allow(AuditLogger).to receive(:denied)

      get :show, params: { id: "ok", authorized: "1" }

      expect(response).to have_http_status(:forbidden)
      expect(AuditLogger).to have_received(:denied).with(hash_including(resource: nil, metadata: hash_including(query: "show?")))
    end

    it "uses the current user as the Pundit user" do
      user = sign_in

      expect(controller.send(:pundit_user)).to be_nil
      allow(controller).to receive(:verify_policy_scoped)
      get :index
      expect(controller.send(:pundit_user)).to eq(user)
    end
  end

  describe "rescue handlers" do
    let!(:user) { sign_in }

    before { allow(AuditLogger).to receive(:denied) }

    it "renders 403 and audits a Pundit denial against a persisted record" do
      record = build_stubbed(:department)
      Thread.current[:denied_record] = record

      get :show, params: { id: "denied" }

      expect(response).to have_http_status(:forbidden)
      expect(json).to eq("error" => "You are not authorized to perform this action")
      expect(AuditLogger).to have_received(:denied).with(
        action: "base.show", actor: user, resource: record,
        metadata: { query: "update?", path: "/api/v1/base/denied", method: "GET" }
      )
    end

    it "audits a denial without a resource when the record is not persisted" do
      Thread.current[:denied_record] = Department.new

      get :show, params: { id: "denied" }

      expect(AuditLogger).to have_received(:denied).with(hash_including(resource: nil))
    end

    it "does not audit a denial the service has already logged" do
      get :show, params: { id: "audited" }

      expect(response).to have_http_status(:forbidden)
      expect(AuditLogger).not_to have_received(:denied)
    end

    it "renders 404 for a missing record" do
      get :show, params: { id: "not_found" }

      expect(response).to have_http_status(:not_found)
      expect(json).to eq("error" => "Not found")
    end

    it "renders 422 with validation details for an invalid record" do
      get :show, params: { id: "invalid" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq("error" => "Validation failed", "details" => { "name" => [ "can't be blank" ] })
    end

    it "renders 400 for a missing parameter" do
      get :show, params: { id: "missing" }

      expect(response).to have_http_status(:bad_request)
      expect(json["error"]).to include("department")
    end

    it "renders 422 with the message for a service business rule" do
      get :show, params: { id: "service" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq("error" => "Run has errors")
    end

    it "renders 422 with the message for a payroll engine error" do
      get :show, params: { id: "payroll" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to eq("error" => "No rule set")
    end

    it "renders 403 when the database refuses to change an approved run" do
      get :show, params: { id: "locked" }

      expect(response).to have_http_status(:forbidden)
      expect(json).to eq("error" => "This payroll run is approved and locked")
    end

    it "re-raises any other statement error" do
      expect { get :show, params: { id: "sql" } }.to raise_error(ActiveRecord::StatementInvalid, "PG::SyntaxError")
    end
  end

  describe "#start_session!" do
    it "starts a session and stores its token in a hardened encrypted cookie" do
      session = instance_double(Session)
      allow(Session).to receive(:start!).and_return([ session, "tok-1" ])
      request.user_agent = "RSpec"

      expect(controller.send(:start_session!, build_stubbed(:user))).to eq(session)
      expect(Session).to have_received(:start!).with(anything, ip_address: "0.0.0.0", user_agent: "RSpec")
      expect(controller.send(:cookies).encrypted[described_class::SESSION_COOKIE]).to eq("tok-1")
    end
  end

  describe "#end_session!" do
    it "destroys the session and deletes the cookie" do
      session = instance_double(Session, destroy: true)
      controller.instance_variable_set(:@session, session)
      controller.send(:cookies)[described_class::SESSION_COOKIE] = "x"

      controller.send(:end_session!)

      expect(session).to have_received(:destroy)
      expect(controller.send(:cookies)[described_class::SESSION_COOKIE]).to be_nil
    end

    it "only deletes the cookie when there is no session" do
      expect { controller.send(:end_session!) }.not_to raise_error
    end
  end
end
