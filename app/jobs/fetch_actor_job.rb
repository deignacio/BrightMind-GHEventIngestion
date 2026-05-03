class FetchActorJob < ApplicationJob
  queue_as :enrichment

  retry_on GithubApiClient::RateLimitError, wait: :polynomially_longer, attempts: 10
  retry_on StandardError, wait: :polynomially_longer, attempts: 5

  def perform(actor_id:, login:)
    raise NotImplementedError
  end

  private

  def fetch_and_upsert_actor(login)
    raise NotImplementedError
  end

  # Downloads avatar bytes and saves to contributor_avatars/{actor_id} in S3.
  def save_avatar(actor_id, avatar_url)
    raise NotImplementedError
  end
end
