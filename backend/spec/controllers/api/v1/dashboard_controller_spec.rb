require "rails_helper"

RSpec.describe Api::V1::DashboardController do
  describe "GET #show" do
    let!(:user) { sign_in }

    it "authorizes the dashboard and renders the overview for the current user" do
      permit_all!
      overview = instance_double(DashboardOverview, as_json: { employees: { total: 3 } })
      allow(DashboardOverview).to receive(:new).with(user).and_return(overview)

      get :show

      expect(controller).to have_received(:authorize).with(:dashboard, :show?)
      expect(response).to have_http_status(:ok)
      expect(json).to eq("employees" => { "total" => 3 })
    end

    it "returns 403 without building the overview when the policy refuses" do
      forbid!
      allow(DashboardOverview).to receive(:new)

      get :show

      expect(response).to have_http_status(:forbidden)
      expect(DashboardOverview).not_to have_received(:new)
    end
  end
end
