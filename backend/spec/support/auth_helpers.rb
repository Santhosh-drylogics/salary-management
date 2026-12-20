module AuthHelpers
  # Headers carrying a live session cookie (encrypted like the real one)
  # and the CSRF header required on state-changing requests.
  def auth_headers(user)
    _session, token = Session.start!(user)
    jar = ActionDispatch::TestRequest.create.cookie_jar
    jar.encrypted[Api::V1::BaseController::SESSION_COOKIE] = token
    raw = jar[Api::V1::BaseController::SESSION_COOKIE]
    { "Cookie" => "#{Api::V1::BaseController::SESSION_COOKIE}=#{CGI.escape(raw)}", "X-Requested-With" => "XMLHttpRequest",
      "Accept" => "application/json" }
  end

  def json = JSON.parse(response.body)
end
