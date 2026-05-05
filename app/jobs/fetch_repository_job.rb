class FetchRepositoryJob < ApplicationJob
  queue_as :enrichment

  retry_on GithubApiClient::RateLimitError, wait: :polynomially_longer, attempts: 10
  retry_on StandardError, wait: :polynomially_longer, attempts: 5

  def perform(repo_id:, full_name:)
    if Repository.where(id: repo_id, enriched: true).exists?
      Rails.logger.info("FetchRepositoryJob: repo=#{full_name} (#{repo_id}) — already enriched, skipping fetch")
      return
    end
    fetch_and_upsert_repository(full_name)
  end

  private

  def fetch_and_upsert_repository(full_name)
    Rails.logger.info("FetchRepositoryJob: fetching repo=#{full_name} from GitHub API")
    response = client.get_repo(full_name)
    Repository.upsert(
      {
        id: response.id,
        name: response.name,
        full_name: response.full_name,
        forks_count: response.forks_count,
        watchers_count: response.watchers_count,
        stargazers_count: response.stargazers_count,
        enriched: true,
        created_at: response.created_at,
        updated_at: response.updated_at
      },
      unique_by: :id
    )
    Rails.logger.info("FetchRepositoryJob: persisted repo=#{full_name} (#{response.id})")
  end

  def client
    @client ||= GithubApiClient.new
  end
end
