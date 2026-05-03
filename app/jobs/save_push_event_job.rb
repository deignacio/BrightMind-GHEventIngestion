class SavePushEventJob < ApplicationJob
  queue_as :default

  # FK violation means actor or repo enrichment hasn't completed yet — retry with backoff.
  retry_on ActiveRecord::InvalidForeignKey, wait: :polynomially_longer, attempts: 20
  discard_on ActiveRecord::RecordNotUnique

  def perform(event_id:, actor_id:, repo_id:, push_id:, ref:, head:, before:, created_at:)
    raise NotImplementedError
  end
end
