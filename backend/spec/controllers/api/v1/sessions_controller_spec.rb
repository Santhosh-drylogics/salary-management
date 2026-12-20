require "rails_helper"

RSpec.describe Api::V1::SessionsController do
  before { allow(AuditLogger).to receive_messages(log: nil, denied: nil) }

  describe "POST #create" do
    let(:user) { build_stubbed(:user, email: "asha@example.com") }
    let(:session) { instance_double(Session) }

    before do
      allow(User).to receive(:find_by).and_return(nil)
      allow(User).to receive(:find_by).with(email: "asha@example.com", active: true).and_return(user)
      allow(Session).to receive(:start!).and_return([ session, "raw-token" ])
      allow(CurrentUserSerializer).to receive(:new).with(user)
        .and_return(instance_double(CurrentUserSerializer, as_json: { id: user.id }))
    end

    it "signs in with a normalized email, sets the session cookie, audits and returns 201" do
      allow(user).to receive(:authenticate).with("Password123!").and_return(user)

      post :create, params: { email: "  Asha@Example.com ", password: "Password123!" }

      expect(response).to have_http_status(:created)
      expect(json).to eq("user" => { "id" => user.id })
      expect(Session).to have_received(:start!).with(user, ip_address: "0.0.0.0", user_agent: anything)
      expect(cookies.encrypted[Api::V1::BaseController::SESSION_COOKIE]).to eq("raw-token")
      expect(response.headers["Set-Cookie"]).to match(/httponly/i).and match(/samesite=strict/i)
      expect(AuditLogger).to have_received(:log).with(action: "session.create", actor: user, resource: user)
    end

    it "does not need an existing session or CSRF header" do
      allow(Session).to receive(:find_live)
      allow(user).to receive(:authenticate).and_return(user)

      post :create, params: { email: "asha@example.com", password: "Password123!" }

      expect(response).to have_http_status(:created)
      expect(Session).not_to have_received(:find_live)
    end

    it "returns 401 and audits a denial for a wrong password" do
      allow(user).to receive(:authenticate).and_return(false)

      post :create, params: { email: "asha@example.com", password: "wrong" }

      expect(response).to have_http_status(:unauthorized)
      expect(json).to eq("error" => "Invalid email or password")
      expect(Session).not_to have_received(:start!)
      expect(AuditLogger).to have_received(:denied).with(action: "session.create", actor: nil, metadata: { email: "asha@example.com" })
    end

    it "returns the same 401 for an unknown or inactive email" do
      post :create, params: { email: "ghost@example.com", password: "x" }

      expect(response).to have_http_status(:unauthorized)
      expect(json).to eq("error" => "Invalid email or password")
    end

    it "returns 400 when the email or password is missing" do
      post :create, params: { email: "asha@example.com" }
      expect(response).to have_http_status(:bad_request)

      post :create, params: { password: "x" }
      expect(response).to have_http_status(:bad_request)
    end

    it "rate limits sign-in attempts to 5 a minute" do
      5.times { post :create, params: { email: "ghost@example.com", password: "x" } }
      expect(response).to have_http_status(:unauthorized)

      post :create, params: { email: "ghost@example.com", password: "x" }

      expect(response).to have_http_status(:too_many_requests)
      expect(json).to eq("error" => "Too many sign-in attempts; try again in a minute")
    end
  end

  describe "DELETE #destroy" do
    it "audits, destroys the current session, clears the cookie and returns 204" do
      user = sign_in
      session = Session.find_live(nil)
      allow(session).to receive(:destroy)
      cookies.encrypted[Api::V1::BaseController::SESSION_COOKIE] = "raw-token"

      delete :destroy

      expect(response).to have_http_status(:no_content)
      expect(session).to have_received(:destroy)
      expect(response.headers["Set-Cookie"]).to match(/sa_session=;/)
      expect(AuditLogger).to have_received(:log).with(action: "session.destroy", actor: user, resource: user)
    end

    it "returns 401 when signed out" do
      allow(Session).to receive(:find_live).and_return(nil)

      delete :destroy

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "DELETE #destroy_all" do
    it "revokes every session of the user, clears the cookie and audits the count" do
      user = sign_in
      sessions = double("sessions", delete_all: 3)
      allow(user).to receive(:sessions).and_return(sessions)
      cookies.encrypted[Api::V1::BaseController::SESSION_COOKIE] = "raw-token"

      delete :destroy_all

      expect(response).to have_http_status(:no_content)
      expect(sessions).to have_received(:delete_all)
      expect(response.headers["Set-Cookie"]).to match(/sa_session=;/)
      expect(AuditLogger).to have_received(:log)
        .with(action: "session.destroy_all", actor: user, resource: user, metadata: { sessions: 3 })
    end
  end
end
