class GithubApiClient
  BASE_URL = ENV.fetch("GITHUB_API_BASE_URL", "https://api.github.com")

  class RateLimitError < StandardError; end

  EventsResponse  = Data.define(:etag, :poll_interval, :events)
  UserResponse    = Data.define(:id, :login, :display_login, :avatar_url, :name,
                                :followers, :following, :created_at, :updated_at)
  RepoResponse    = Data.define(:id, :name, :full_name, :forks_count,
                                :watchers_count, :stargazers_count, :created_at, :updated_at)

  # connection is injectable for testing via Faraday::Adapter::Test
  def initialize(connection: nil)
    @connection = connection || build_connection
  end

  # Returns EventsResponse, or :not_modified when etag matches.
  def get_events(page: 1, etag: nil)
    raise NotImplementedError
  end

  # Returns UserResponse.
  def get_user(login)
    raise NotImplementedError
  end

  # Returns RepoResponse. full_name is "owner/repo".
  def get_repo(full_name)
    raise NotImplementedError
  end

  private

  def build_connection
    raise NotImplementedError
  end
end
