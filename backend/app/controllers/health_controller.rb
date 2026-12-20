# frozen_string_literal: true

# GET /up/jobs: background worker health. Latency is the age of the oldest
# job waiting to run; 503 when it exceeds the threshold.
class HealthController < ApplicationController
  LATENCY_THRESHOLD = 5.minutes

  def jobs
    oldest = SolidQueue::ReadyExecution.minimum(:created_at)
    latency = oldest ? (Time.current - oldest).round : 0
    workers = SolidQueue::Process.where(kind: "Worker").where("last_heartbeat_at > ?", 1.minute.ago).count
    status = latency > LATENCY_THRESHOLD ? :service_unavailable : :ok
    render json: { latency_seconds: latency, ready_jobs: SolidQueue::ReadyExecution.count,
                   failed_jobs: SolidQueue::FailedExecution.count, workers: }, status:
  end
end
