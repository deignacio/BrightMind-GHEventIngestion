class IngestPushEventJob < ApplicationJob
  queue_as :default

  def perform(raw_event)
    raise NotImplementedError
  end

  private

  # raw_events/PushEvent/YYYY-MM-DD/{created_at}-{id}.json
  def s3_key(event)
    raise NotImplementedError
  end
end
