require "rails_helper"

RSpec.describe Session do
  let(:user) { create(:user) }

  it { is_expected.to belong_to(:user) }

  it "digests tokens with SHA-256" do
    expect(described_class.digest("abc")).to eq(Digest::SHA256.hexdigest("abc"))
    expect(described_class.digest(nil)).to eq(Digest::SHA256.hexdigest(""))
  end

  describe ".start!" do
    it "stores only the token digest and sets the expiry times" do
      freeze_time do
        session, token = described_class.start!(user, ip_address: "1.2.3.4", user_agent: "x" * 300)
        expect(token.length).to be >= 40
        expect(session.token_digest).to eq(described_class.digest(token))
        expect(session.attributes.values).not_to include(token)
        expect(session.ip_address).to eq("1.2.3.4")
        expect(session.user_agent.length).to eq(255)
        expect(session.last_seen_at).to eq(Time.current)
        expect(session.expires_at).to eq(12.hours.from_now)
      end
    end

    it "issues a different token each time and tolerates a missing user agent" do
      (s1, t1), (_s2, t2) = Array.new(2) { described_class.start!(user) }
      expect(t1).not_to eq(t2)
      expect(s1.user_agent).to eq("")
    end
  end

  describe ".find_live" do
    let!(:started) { described_class.start!(user) }
    let(:session) { started.first }
    let(:token) { started.last }

    it "finds a live session by its raw token" do
      expect(described_class.find_live(token)).to eq(session)
      expect(described_class.find_live(token).association(:user)).to be_loaded
    end

    it "returns nil for a blank or unknown token" do
      expect(described_class.find_live(nil)).to be_nil
      expect(described_class.find_live("")).to be_nil
      expect(described_class.find_live("nope")).to be_nil
    end

    it "expires after being idle for two hours" do
      travel(1.hour + 59.minutes) { expect(described_class.find_live(token)).to eq(session) }
      travel(2.hours + 1.second) { expect(described_class.find_live(token)).to be_nil }
    end

    it "expires 12 hours after login even when active" do
      session.update_column(:last_seen_at, 11.hours.from_now)
      travel(11.hours + 59.minutes) { expect(described_class.find_live(token)).to eq(session) }
      session.update_column(:last_seen_at, 12.hours.from_now)
      travel(12.hours + 1.second) { expect(described_class.find_live(token)).to be_nil }
    end
  end

  describe "#touch_last_seen!" do
    it "updates last_seen_at at most once a minute" do
      session, = described_class.start!(user)
      seen = session.last_seen_at
      travel(30.seconds) do
        session.touch_last_seen!
        expect(session.reload.last_seen_at).to eq(seen)
      end
      travel(2.minutes) do
        session.touch_last_seen!
        expect(session.reload.last_seen_at).to be_within(1.second).of(Time.current)
      end
    end
  end
end
