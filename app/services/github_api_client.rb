class GithubApiClient
  BASE_URL = ENV.fetch("GITHUB_API_BASE_URL", "https://api.github.com")

  class RateLimitError < StandardError; end

  EventsResponse  = Data.define(:poll_interval, :events)
  UserResponse    = Data.define(:id, :login, :display_login, :avatar_url, :name,
                                :followers, :following, :created_at, :updated_at)
  RepoResponse    = Data.define(:id, :name, :full_name, :forks_count,
                                :watchers_count, :stargazers_count, :created_at, :updated_at)

  def initialize(connection: nil)
    @connection = connection || build_connection
  end

  def get_events(page: 1)
    check_rate_limit!
    endpoint = "/events?page=#{page}"
    stored_etag = EtagRecord.find_by(endpoint:)&.etag

    headers = { "If-None-Match" => stored_etag }.compact

    response = @connection.get("/events", { page: }) do |req|
      req.headers.merge!(headers) if headers.any?
    end

    return :not_modified if response.status == 304

    store_rate_limit(response)
    raise_for_status(response)
    upsert_etag(endpoint, response.headers["etag"])

    body = response.body.is_a?(String) ? JSON.parse(response.body) : response.body
    events = body.filter { |event| event["type"] == "PushEvent" }
    poll_interval = response.headers["x-poll-interval"]&.to_i

    EventsResponse.new(poll_interval:, events:)
  end

  def get_user(login)
    check_rate_limit!
    response = @connection.get("/users/#{login}")

    store_rate_limit(response)
    raise_for_status(response)

    body = response.body.is_a?(String) ? JSON.parse(response.body) : response.body
    UserResponse.new(
      id: body["id"],
      login: body["login"],
      display_login: body["display_login"],
      avatar_url: body["avatar_url"],
      name: body["name"],
      followers: body["followers"],
      following: body["following"],
      created_at: body["created_at"],
      updated_at: body["updated_at"]
    )
  end

  def get_repo(full_name)
    check_rate_limit!
    response = @connection.get("/repos/#{full_name}")

    store_rate_limit(response)
    raise_for_status(response)

    body = response.body.is_a?(String) ? JSON.parse(response.body) : response.body
    RepoResponse.new(
      id: body["id"],
      name: body["name"],
      full_name: body["full_name"],
      forks_count: body["forks_count"],
      watchers_count: body["watchers_count"],
      stargazers_count: body["stargazers_count"],
      created_at: body["created_at"],
      updated_at: body["updated_at"]
    )
  end

  private

  def build_connection
    Faraday.new(url: BASE_URL) do |f|
      f.headers["Accept"] = "application/vnd.github+json"
      f.headers["X-GitHub-Api-Version"] = "2026-03-10"
      f.response :raise_error
      f.response :json
      f.request :retry, max: 3, interval: 0.5, backoff_factor: 2,
                        exceptions: [Faraday::ServerError, Faraday::TimeoutError]
      f.adapter :net_http
    end
  end

  def check_rate_limit!
    record = RateLimitRecord.find_by(resource: "core")
    return unless record

    Rails.logger.info(
      "GithubApiClient: rate limit — #{record.remaining}/#{record.limit} remaining, " \
      "resets at #{Time.at(record.reset).utc.iso8601}"
    )

    if record.remaining == 0 && Time.now.to_i < record.reset
      raise RateLimitError, "rate limit exhausted, resets at #{Time.at(record.reset).utc.iso8601}"
    end
  end

  def store_rate_limit(response)
    resource  = response.headers["x-ratelimit-resource"]
    limit     = response.headers["x-ratelimit-limit"]&.to_i
    remaining = response.headers["x-ratelimit-remaining"]&.to_i
    reset     = response.headers["x-ratelimit-reset"]&.to_i

    return unless resource && limit && remaining && reset

    RateLimitRecord.upsert(
      { resource:, limit:, remaining:, reset: },
      unique_by: :resource
    )
  end

  def upsert_etag(endpoint, etag)
    return unless etag

    EtagRecord.upsert(
      { endpoint:, etag: },
      unique_by: :endpoint
    )
  end

  def raise_for_status(response)
    return if response.success?

    if response.status == 403 && response.headers["x-ratelimit-remaining"] == "0"
      raise RateLimitError, "GitHub API rate limit exceeded"
    end

    case response.status
    when 400
      raise Faraday::BadRequestError.new("#{response.status}", response)
    when 401
      raise Faraday::UnauthorizedError.new("#{response.status}", response)
    when 403
      raise Faraday::ForbiddenError.new("#{response.status}", response)
    when 404
      raise Faraday::ResourceNotFound.new("#{response.status}", response)
    when 422
      raise Faraday::UnprocessableEntityError.new("#{response.status}", response)
    when 400...500
      raise Faraday::ClientError.new("#{response.status}", response)
    when 500...600
      raise Faraday::ServerError.new("#{response.status}", response)
    else
      raise Faraday::ClientError.new("#{response.status}", response)
    end
  end
end
