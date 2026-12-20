require "rails_helper"

RSpec.describe Current do
  it "holds the request's user, IP and request id until reset" do
    user = build_stubbed(:user)
    described_class.user = user
    described_class.ip_address = "10.0.0.1"
    described_class.request_id = "abc"
    expect([ described_class.user, described_class.ip_address, described_class.request_id ]).to eq([ user, "10.0.0.1", "abc" ])
    described_class.reset
    expect(described_class.user).to be_nil
  end
end
