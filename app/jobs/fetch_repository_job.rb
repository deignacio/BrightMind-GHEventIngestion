class FetchRepositoryJob < ApplicationJob
  queue_as :enrichment

  retry_on GithubApiClient::RateLimitError, wait: :polynomially_longer, attempts: 10
  retry_on StandardError, wait: :polynomially_longer, attempts: 5

  def perform(repo_id:, full_name:)
    raise NotImplementedError
  end

  private

  def fetch_and_upsert_repository(full_name)
    raise NotImplementedError
  end
end
