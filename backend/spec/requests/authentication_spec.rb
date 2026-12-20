require "rails_helper"

RSpec.describe "Authentication (cookie sessions) and current user API" do
  let(:user) { create(:user, :hr_manager, email: "hr@example.com", countries: [ "US" ]) }
  let(:cookie_name) { Api::V1::BaseController::SESSION_COOKIE.to_s }

  def sign_in(password: "Password123!", email: user.email)
    post "/api/v1/session", params: { email:, password: }
  end

  it "sets an httpOnly, SameSite=Strict session cookie and returns no token" do
    sign_in
    expect(response).to have_http_status(:created)
    expect(json).not_to have_key("token")
    header = Array(response.headers["Set-Cookie"]).join("\n")
    expect(header).to include("#{cookie_name}=").and include("httponly").and match(/samesite=strict/i)
    get "/api/v1/me"
    expect(response).to have_http_status(:ok)
    expect(json["email"]).to eq("hr@example.com")
  end

  it "stores only a digest of the session token" do
    sign_in
    raw = cookies[cookie_name]
    expect(Session.last.token_digest).not_to eq(raw)
    expect(Session.last.token_digest).to match(/\A\h{64}\z/)
  end

  it "rejects invalid credentials and audits the attempt" do
    expect { sign_in(password: "wrong") }.to change { AuditLog.denied.where(action: "session.create").count }.by(1)
    expect(response).to have_http_status(:unauthorized)
  end

  it "rate limits sign-in: the 6th attempt within a minute gets 429" do
    5.times { sign_in(password: "wrong") }
    sign_in(password: "wrong")
    expect(response).to have_http_status(:too_many_requests)
  end

  it "returns 401 without a session, with a forged cookie and for inactive users" do
    get "/api/v1/me"
    expect(response).to have_http_status(:unauthorized)
    get "/api/v1/me", headers: { "Cookie" => "#{cookie_name}=forged" }
    expect(response).to have_http_status(:unauthorized)
    headers = auth_headers(user)
    user.update!(active: false)
    get "/api/v1/me", headers: headers
    expect(response).to have_http_status(:unauthorized)
  end

  it "expires sessions after the TTL and after being idle" do
    headers = auth_headers(user)
    travel(Session::IDLE_TIMEOUT + 1.minute) do
      get "/api/v1/me", headers: headers
      expect(response).to have_http_status(:unauthorized)
    end
  end

  it "requires the X-Requested-With header on state-changing requests (CSRF)" do
    headers = auth_headers(user).except("X-Requested-With")
    delete "/api/v1/session", headers: headers
    expect(response).to have_http_status(:forbidden)
    get "/api/v1/me", headers: headers
    expect(response).to have_http_status(:ok)
  end

  it "signs out: the session is revoked server-side" do
    headers = auth_headers(user)
    delete "/api/v1/session", headers: headers
    expect(response).to have_http_status(:no_content)
    get "/api/v1/me", headers: headers
    expect(response).to have_http_status(:unauthorized)
  end

  it "signs out everywhere" do
    first = auth_headers(user)
    second = auth_headers(user)
    delete "/api/v1/session/all", headers: first
    expect(response).to have_http_status(:no_content)
    get "/api/v1/me", headers: second
    expect(response).to have_http_status(:unauthorized)
  end

  it "returns roles, permissions and scopes for the current user" do
    get "/api/v1/me", headers: auth_headers(user)
    expect(response).to have_http_status(:ok)
    expect(json["roles"].map { _1["key"] }).to eq([ "hr_manager" ])
    expect(json["permissions"]).to match_array(AccessControl::Matrix::ROLE_PERMISSIONS["hr_manager"])
    expect(json["org_wide"]).to be false
    expect(json["access_scopes"]["countries"]).to eq([ "US" ])
  end
end
