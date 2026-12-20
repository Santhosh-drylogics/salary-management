require "rails_helper"

RSpec.describe Api::V1::ReferenceController do
  describe "GET #indian_states" do
    it "lists every state from the backend's own list, in order, for any signed-in user" do
      sign_in
      get :indian_states
      expect(response).to have_http_status(:ok)
      expect(json["data"].first).to eq("code" => "AN", "name" => "Andaman and Nicobar Islands")
      expect(json["data"].map { |s| s["code"] }).to eq(India::STATES.keys)
    end

    it "needs a signed-in user" do
      allow(Session).to receive(:find_live).and_return(nil)
      get :indian_states
      expect(response).to have_http_status(:unauthorized)
    end
  end
end
