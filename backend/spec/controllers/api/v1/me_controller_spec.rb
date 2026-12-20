require "rails_helper"

RSpec.describe Api::V1::MeController do
  describe "GET #show" do
    it "renders the current user without needing an authorize call" do
      user = sign_in
      serializer = instance_double(CurrentUserSerializer, as_json: { id: user.id, permissions: [ "employees.read" ] })
      allow(CurrentUserSerializer).to receive(:new).with(user).and_return(serializer)

      get :show

      expect(response).to have_http_status(:ok)
      expect(json).to eq("id" => user.id, "permissions" => [ "employees.read" ])
    end

    it "returns 401 when signed out" do
      allow(Session).to receive(:find_live).and_return(nil)

      get :show

      expect(response).to have_http_status(:unauthorized)
    end
  end
end
