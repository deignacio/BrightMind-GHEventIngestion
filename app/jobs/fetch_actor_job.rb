class FetchActorJob < ApplicationJob
  queue_as :enrichment

  retry_on GithubApiClient::RateLimitError, wait: :polynomially_longer, attempts: 10
  retry_on StandardError, wait: :polynomially_longer, attempts: 5

  def perform(actor_id:, login:)
    if Actor.where(id: actor_id, enriched: true).exists?
      Rails.logger.info("FetchActorJob: actor=#{login} (#{actor_id}) — already enriched, skipping fetch")
      return
    end
    fetch_and_upsert_actor(login)
  end

  private

  def fetch_and_upsert_actor(login)
    Rails.logger.info("FetchActorJob: fetching actor=#{login} from GitHub API")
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
        enriched: true,
        created_at: response.created_at,
        updated_at: response.updated_at
      },
      unique_by: :id
    )
    Rails.logger.info("FetchActorJob: persisted actor=#{login} (#{response.id})")
    save_avatar(response.id, response.avatar_url)
  rescue => e
    Rails.logger.error("FetchActorJob: failed to save avatar for actor=#{login} — #{e.message}")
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
