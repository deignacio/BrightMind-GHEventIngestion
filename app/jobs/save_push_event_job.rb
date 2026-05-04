class SavePushEventJob < ApplicationJob
  queue_as :default

  # FK validation failure means actor or repo enrichment hasn't completed yet — retry with backoff.
  retry_on ActiveRecord::RecordInvalid, wait: :polynomially_longer, attempts: 20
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
  end
end
