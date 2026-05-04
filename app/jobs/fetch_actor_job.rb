class FetchActorJob < ApplicationJob
  queue_as :enrichment

  retry_on GithubApiClient::RateLimitError, wait: :polynomially_longer, attempts: 10
  retry_on StandardError, wait: :polynomially_longer, attempts: 5

  def perform(actor_id:, login:)
    # Early return if already cached: avoids wasting GitHub API rate limits.
    # The upsert is idempotent, but fetching is expensive and rate-limited.
    return if Actor.exists?(actor_id)
    fetch_and_upsert_actor(login)
  end

  private

  def fetch_and_upsert_actor(login)
    response = client.get_user(login)
    Actor.upsert(
      {
        id: response.id,
        login: response.login,
        display_login: response.display_login,
        avatar_url: response.avatar_url,
        name: response.name,
        followers: response.followers,
        following: response.following,
        created_at: response.created_at,
        updated_at: response.updated_at
      },
      unique_by: :id
    )
    save_avatar(response.id, response.avatar_url)
  rescue => e
    Rails.logger.error("Failed to save avatar for #{login}: #{e.message}")
  end

  def save_avatar(actor_id, avatar_url)
    response = Faraday.get(avatar_url)
    content_type = response.headers["content-type"] || "image/png"
    S3_CLIENT.put_object(
      bucket: ENV.fetch("S3_ASSETS_BUCKET"),
      key: "contributor_avatars/#{actor_id}",
      body: response.body,
      content_type:
    )
  rescue => e
    Rails.logger.error("Failed to upload avatar for actor #{actor_id}: #{e.message}")
  end

  def client
    @client ||= GithubApiClient.new
  end
end
