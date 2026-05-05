require_relative "../../unit_test_helper"

class GithubApiClientTest < ActiveSupport::TestCase
  setup do
    @stubs = Faraday::Adapter::Test::Stubs.new
    @connection = Faraday.new(url: GithubApiClient::BASE_URL) do |f|
      f.response :json
      f.adapter :test, @stubs
    end
    @client = GithubApiClient.new(connection: @connection)
  end

  # get_events

  test "get_events sends If-None-Match header when etag is provided" do
    endpoint = "/events?page=1"
    etag = "test-etag-123"
    EtagRecord.create!(endpoint:, etag:)

    @stubs.get("/events") do |env|
      assert_equal etag, env.request_headers["If-None-Match"]
      [200, { "x-poll-interval" => "60" }, [].to_json]
    end

    @client.get_events(page: 1)
  end

  test "get_events omits If-None-Match header when no etag is provided" do
    @stubs.get("/events") do |env|
      refute env.request_headers.key?("If-None-Match")
      [200, { "x-poll-interval" => "60" }, [].to_json]
    end

    @client.get_events(page: 1)
  end

  test "get_events returns EventsResponse with parsed events on 200" do
    events = [
      { "id" => "1", "type" => "PushEvent", "payload" => {} },
      { "id" => "2", "type" => "PullRequestEvent", "payload" => {} },
      { "id" => "3", "type" => "PushEvent", "payload" => {} }
    ]

    @stubs.get("/events") do |_env|
      [200, { "x-poll-interval" => "60" }, events.to_json]
    end

    result = @client.get_events(page: 1)

    assert_instance_of GithubApiClient::EventsResponse, result
    assert_equal 60, result.poll_interval
    assert_equal 2, result.events.length
    assert_equal "1", result.events[0]["id"]
    assert_equal "3", result.events[1]["id"]
  end

  test "get_events returns :not_modified on 304" do
    @stubs.get("/events") do |_env|
      [304, {}, ""]
    end

    result = @client.get_events(page: 1)

    assert_equal :not_modified, result
  end

  test "get_events only includes PushEvent type in returned events" do
    events = [
      { "id" => "1", "type" => "PushEvent" },
      { "id" => "2", "type" => "IssuesEvent" },
      { "id" => "3", "type" => "PushEvent" },
      { "id" => "4", "type" => "WatchEvent" }
    ]

    @stubs.get("/events") do |_env|
      [200, { "x-poll-interval" => "60" }, events.to_json]
    end

    result = @client.get_events(page: 1)

    assert_equal 2, result.events.length
    assert result.events.all? { |e| e["type"] == "PushEvent" }
  end

  test "get_events captures etag from response headers" do
    etag = "new-etag-456"

    @stubs.get("/events") do |_env|
      [200, { "etag" => etag, "x-poll-interval" => "60" }, [].to_json]
    end

    @client.get_events(page: 1)

    stored = EtagRecord.find_by(endpoint: "/events?page=1")
    assert_not_nil stored
    assert_equal etag, stored.etag
  end

  test "get_events captures x-poll-interval from response headers" do
    @stubs.get("/events") do |_env|
      [200, { "x-poll-interval" => "120" }, [].to_json]
    end

    result = @client.get_events(page: 1)

    assert_equal 120, result.poll_interval
  end

  test "get_events stores rate-limit headers on 200" do
    @stubs.get("/events") do |_env|
      [
        200,
        {
          "x-ratelimit-resource" => "core",
          "x-ratelimit-limit" => "60",
          "x-ratelimit-remaining" => "59",
          "x-ratelimit-reset" => "1234567890",
          "x-poll-interval" => "60"
        },
        [].to_json
      ]
    end

    @client.get_events(page: 1)

    stored = RateLimitRecord.find_by(resource: "core")
    assert_not_nil stored
    assert_equal 60, stored.limit
    assert_equal 59, stored.remaining
    assert_equal 1234567890, stored.reset
  end

  # get_user

  test "get_user returns UserResponse with all fields on 200" do
    user_data = {
      "id" => 583231,
      "login" => "octocat",
      "display_login" => "octocat",
      "avatar_url" => "https://avatars.githubusercontent.com/u/583231?v=4",
      "name" => "The Octocat",
      "followers" => 3938,
      "following" => 9,
      "created_at" => "2011-01-25T18:44:36Z",
      "updated_at" => "2022-01-01T19:01:12Z"
    }

    @stubs.get("/users/octocat") do |_env|
      [200, {}, user_data.to_json]
    end

    result = @client.get_user("octocat")

    assert_instance_of GithubApiClient::UserResponse, result
    assert_equal 583231, result.id
    assert_equal "octocat", result.login
    assert_equal "The Octocat", result.name
    assert_equal 3938, result.followers
    assert_equal 9, result.following
  end

  test "get_user raises on non-200 response" do
    @stubs.get("/users/octocat") do |_env|
      [404, {}, { "message" => "Not Found" }.to_json]
    end

    assert_raises(Faraday::ResourceNotFound) do
      @client.get_user("octocat")
    end
  end

  # get_repo

  test "get_repo returns RepoResponse with all fields on 200" do
    repo_data = {
      "id" => 1296269,
      "name" => "Hello-World",
      "full_name" => "octocat/Hello-World",
      "forks_count" => 9,
      "watchers_count" => 80,
      "stargazers_count" => 80,
      "created_at" => "2011-01-26T19:01:12Z",
      "updated_at" => "2011-01-26T19:14:43Z"
    }

    @stubs.get("/repos/octocat/Hello-World") do |_env|
      [200, {}, repo_data.to_json]
    end

    result = @client.get_repo("octocat/Hello-World")

    assert_instance_of GithubApiClient::RepoResponse, result
    assert_equal 1296269, result.id
    assert_equal "Hello-World", result.name
    assert_equal "octocat/Hello-World", result.full_name
    assert_equal 9, result.forks_count
    assert_equal 80, result.stargazers_count
  end

  test "get_repo raises on non-200 response" do
    @stubs.get("/repos/octocat/Hello-World") do |_env|
      [404, {}, { "message" => "Not Found" }.to_json]
    end

    assert_raises(Faraday::ResourceNotFound) do
      @client.get_repo("octocat/Hello-World")
    end
  end

  # pre-flight rate limit check

  test "get_events raises RateLimitError without making an HTTP request when rate limit is exhausted" do
    RateLimitRecord.create!(resource: "core", limit: 60, remaining: 0, reset: 5.minutes.from_now.to_i)

    assert_raises(GithubApiClient::RateLimitError) { @client.get_events(page: 1) }
  end

  test "get_events proceeds when rate limit is exhausted but reset has passed" do
    RateLimitRecord.create!(resource: "core", limit: 60, remaining: 0, reset: 5.minutes.ago.to_i)
    @stubs.get("/events") { |_| [200, { "x-poll-interval" => "60" }, [].to_json] }

    result = @client.get_events(page: 1)
    assert_instance_of GithubApiClient::EventsResponse, result
  end

  test "get_events proceeds when no rate limit record exists" do
    @stubs.get("/events") { |_| [200, { "x-poll-interval" => "60" }, [].to_json] }

    result = @client.get_events(page: 1)
    assert_instance_of GithubApiClient::EventsResponse, result
  end

  test "get_user raises RateLimitError without making an HTTP request when rate limit is exhausted" do
    RateLimitRecord.create!(resource: "core", limit: 60, remaining: 0, reset: 5.minutes.from_now.to_i)

    assert_raises(GithubApiClient::RateLimitError) { @client.get_user("octocat") }
  end

  test "get_user proceeds when rate limit is exhausted but reset has passed" do
    RateLimitRecord.create!(resource: "core", limit: 60, remaining: 0, reset: 5.minutes.ago.to_i)
    @stubs.get("/users/octocat") { |_| [200, {}, { "id" => 1, "login" => "octocat" }.to_json] }

    result = @client.get_user("octocat")
    assert_instance_of GithubApiClient::UserResponse, result
  end

  test "get_user proceeds when no rate limit record exists" do
    @stubs.get("/users/octocat") { |_| [200, {}, { "id" => 1, "login" => "octocat" }.to_json] }

    result = @client.get_user("octocat")
    assert_instance_of GithubApiClient::UserResponse, result
  end

  test "get_repo raises RateLimitError without making an HTTP request when rate limit is exhausted" do
    RateLimitRecord.create!(resource: "core", limit: 60, remaining: 0, reset: 5.minutes.from_now.to_i)

    assert_raises(GithubApiClient::RateLimitError) { @client.get_repo("octocat/Hello-World") }
  end

  test "get_repo proceeds when rate limit is exhausted but reset has passed" do
    RateLimitRecord.create!(resource: "core", limit: 60, remaining: 0, reset: 5.minutes.ago.to_i)
    @stubs.get("/repos/octocat/Hello-World") { |_| [200, {}, { "id" => 1, "name" => "Hello-World", "full_name" => "octocat/Hello-World" }.to_json] }

    result = @client.get_repo("octocat/Hello-World")
    assert_instance_of GithubApiClient::RepoResponse, result
  end

  test "get_repo proceeds when no rate limit record exists" do
    @stubs.get("/repos/octocat/Hello-World") { |_| [200, {}, { "id" => 1, "name" => "Hello-World", "full_name" => "octocat/Hello-World" }.to_json] }

    result = @client.get_repo("octocat/Hello-World")
    assert_instance_of GithubApiClient::RepoResponse, result
  end

  # retry behavior

  test "raises ServerError on transient 5xx errors" do
    @stubs.get("/events") do |_env|
      [500, {}, { "message" => "Server Error" }.to_json]
    end

    assert_raises(Faraday::ServerError) do
      @client.get_events(page: 1)
    end
  end

  test "raises RateLimitError on 403 with rate limit headers" do
    @stubs.get("/events") do |_env|
      [
        403,
        {
          "x-ratelimit-resource" => "core",
          "x-ratelimit-limit" => "60",
          "x-ratelimit-remaining" => "0",
          "x-ratelimit-reset" => "1234567890"
        },
        { "message" => "API rate limit exceeded" }.to_json
      ]
    end

    assert_raises(GithubApiClient::RateLimitError) do
      @client.get_events(page: 1)
    end
  end

  test "get_events stores rate-limit headers even when RateLimitError is raised" do
    @stubs.get("/events") do |_env|
      [
        403,
        {
          "x-ratelimit-resource" => "core",
          "x-ratelimit-limit" => "60",
          "x-ratelimit-remaining" => "0",
          "x-ratelimit-reset" => "1234567890"
        },
        { "message" => "API rate limit exceeded" }.to_json
      ]
    end

    assert_raises(GithubApiClient::RateLimitError) { @client.get_events(page: 1) }

    stored = RateLimitRecord.find_by(resource: "core")
    assert_not_nil stored
    assert_equal 0, stored.remaining
  end

  test "get_user stores rate-limit headers even when an error is raised" do
    @stubs.get("/users/octocat") do |_env|
      [
        403,
        {
          "x-ratelimit-resource" => "core",
          "x-ratelimit-limit" => "60",
          "x-ratelimit-remaining" => "0",
          "x-ratelimit-reset" => "1234567890"
        },
        { "message" => "API rate limit exceeded" }.to_json
      ]
    end

    assert_raises(GithubApiClient::RateLimitError) { @client.get_user("octocat") }

    stored = RateLimitRecord.find_by(resource: "core")
    assert_not_nil stored
    assert_equal 0, stored.remaining
  end

  test "get_repo stores rate-limit headers even when an error is raised" do
    @stubs.get("/repos/octocat/Hello-World") do |_env|
      [
        403,
        {
          "x-ratelimit-resource" => "core",
          "x-ratelimit-limit" => "60",
          "x-ratelimit-remaining" => "0",
          "x-ratelimit-reset" => "1234567890"
        },
        { "message" => "API rate limit exceeded" }.to_json
      ]
    end

    assert_raises(GithubApiClient::RateLimitError) { @client.get_repo("octocat/Hello-World") }

    stored = RateLimitRecord.find_by(resource: "core")
    assert_not_nil stored
    assert_equal 0, stored.remaining
  end
end
