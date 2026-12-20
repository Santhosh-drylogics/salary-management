# frozen_string_literal: true

# Deletes generated files after their retention period (and stale sessions).
class PurgeExpiredExportsJob < ApplicationJob
  queue_as :maintenance

  def perform
    ExportFile.expired.find_each do |export|
      export.file.purge if export.file.attached?
      export.destroy!
    end
    Session.where(expires_at: ...Time.current).or(Session.where(last_seen_at: ...Session::IDLE_TIMEOUT.ago)).delete_all
  end
end
