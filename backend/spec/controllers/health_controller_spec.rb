require "rails_helper"

RSpec.describe HealthController do
  describe "GET #jobs" do
    let(:fresh_workers) { double("fresh workers", count: 2) }

    before do
      freeze_time
      allow(SolidQueue::ReadyExecution).to receive(:count).and_return(4)
      allow(SolidQueue::FailedExecution).to receive(:count).and_return(1)
      allow(SolidQueue::Process).to receive(:where).with(kind: "Worker")
        .and_return(double("workers", where: fresh_workers))
    end

    it "reports zero latency and 200 when no job is waiting" do
      allow(SolidQueue::ReadyExecution).to receive(:minimum).with(:created_at).and_return(nil)

      get :jobs

      expect(response).to have_http_status(:ok)
      expect(json).to eq("latency_seconds" => 0, "ready_jobs" => 4, "failed_jobs" => 1, "workers" => 2)
    end

    it "reports the age of the oldest waiting job" do
      allow(SolidQueue::ReadyExecution).to receive(:minimum).and_return(90.seconds.ago)

      get :jobs

      expect(response).to have_http_status(:ok)
      expect(json["latency_seconds"]).to eq(90)
    end

    it "counts only workers with a heartbeat in the last minute" do
      allow(SolidQueue::ReadyExecution).to receive(:minimum).and_return(nil)
      workers = double("workers")
      allow(SolidQueue::Process).to receive(:where).with(kind: "Worker").and_return(workers)
      allow(workers).to receive(:where).with("last_heartbeat_at > ?", 1.minute.ago).and_return(fresh_workers)

      get :jobs

      expect(json["workers"]).to eq(2)
    end

    it "returns 503 when latency exceeds the threshold" do
      allow(SolidQueue::ReadyExecution).to receive(:minimum).and_return(6.minutes.ago)

      get :jobs

      expect(response).to have_http_status(:service_unavailable)
      expect(json["latency_seconds"]).to eq(360)
    end

    it "is still 200 at exactly the threshold" do
      allow(SolidQueue::ReadyExecution).to receive(:minimum).and_return(5.minutes.ago)

      get :jobs

      expect(response).to have_http_status(:ok)
    end
  end
end
