class SavePushEventJob < ApplicationJob
  queue_as :default

  discard_on ActiveRecord::RecordNotUnique

  def perform(event_id:, actor_id:, repo_id:, push_id:, ref:, head:, before:, created_at:)
    PushEvent.create!(
      id: event_id,
      actor_id:,
      repository_id: repo_id,
      push_id:,
      ref:,
      head:,
      before:,
      created_at:
    )
    Rails.logger.info("SavePushEventJob: persisted event=#{event_id} ref=#{ref}")
  end
end
