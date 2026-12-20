require "rails_helper"

RSpec.describe ApplicationController do
  controller(described_class) do
    def index
      cookies[:probe] = "set"
      render json: { probe: cookies[:incoming] }
    end
  end

  it "is a cookie-aware API controller" do
    expect(described_class.ancestors).to include(ActionController::API, ActionController::Cookies)
  end

  it "reads and writes cookies" do
    request.cookies[:incoming] = "hello"

    get :index

    expect(json).to eq("probe" => "hello")
    expect(response.cookies["probe"]).to eq("set")
  end
end
