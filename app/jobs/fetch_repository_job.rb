class FetchRepositoryJob < ApplicationJob
  queue_as :enrichment

  retry_on GithubApiClient::RateLimitError, wait: :polynomially_longer, attempts: 10
  retry_on StandardError, wait: :polynomially_longer, attempts: 5

  def perform(repo_id:, full_name:)
    # Early return if already cached: avoids wasting GitHub API rate limits.
    # The upsert is idempotent, but fetching is expensive and rate-limited.
    return if Repository.exists?(repo_id)
    fetch_and_upsert_repository(full_name)
  end

  private

  def fetch_and_upsert_repository(full_name)
    response = client.get_repo(full_name)
    Repository.upsert(
      {
        id: response.id,
        name: response.name,
        full_name: response.full_name,
        forks_count: response.forks_count,
        watchers_count: response.watchers_count,
        stargazers_count: response.stargazers_count,
        created_at: response.created_at,
        updated_at: response.updated_at
      },
      unique_by: :id
    )
  end

  def client
    @client ||= GithubApiClient.new
  end
end
