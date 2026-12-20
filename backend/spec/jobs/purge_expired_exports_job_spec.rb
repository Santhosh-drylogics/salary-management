require "rails_helper"

RSpec.describe PurgeExpiredExportsJob do
  let(:with_file) { ExportFile.new(id: 1) }
  let(:without_file) { ExportFile.new(id: 2) }
  let(:file) { double("file", attached?: true, purge: true) }
  let(:expired_sessions) { double("expired sessions") }
  let(:idle_sessions) { double("idle sessions") }
  let(:stale_sessions) { double("stale sessions", delete_all: 3) }

  before do
    expired = double("expired exports")
    allow(expired).to receive(:find_each).and_yield(with_file).and_yield(without_file)
    allow(ExportFile).to receive(:expired).and_return(expired)
    allow(with_file).to receive_messages(file:, destroy!: true)
    allow(without_file).to receive_messages(file: double(attached?: false), destroy!: true)
    allow(Session).to receive(:where).with(expires_at: anything).and_return(expired_sessions)
    allow(Session).to receive(:where).with(last_seen_at: anything).and_return(idle_sessions)
    allow(expired_sessions).to receive(:or).with(idle_sessions).and_return(stale_sessions)
  end

  it "runs on the maintenance queue" do
    expect(described_class.new.queue_name).to eq("maintenance")
  end

  it "purges stored files and deletes expired export records" do
    described_class.perform_now

    expect(file).to have_received(:purge)
    expect(with_file).to have_received(:destroy!)
    expect(without_file).to have_received(:destroy!)
  end

  it "deletes expired and idle sessions" do
    freeze_time do
      described_class.perform_now

      expect(Session).to have_received(:where).with(expires_at: ...Time.current)
      expect(Session).to have_received(:where).with(last_seen_at: ...Session::IDLE_TIMEOUT.ago)
      expect(stale_sessions).to have_received(:delete_all)
    end
  end
end
