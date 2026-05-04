require_relative "../../integration_test_helper"

class FetchActorJobIntegrationTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @stubs = Faraday::Adapter::Test::Stubs.new
    stub_github_client(stubs: @stubs)

    @avatar_body = "\x89PNG\r\n\x1a\n" + "x" * 100
    Faraday.stubs(:get).returns(
      Struct.new(:body, :headers).new(@avatar_body, { "content-type" => "image/jpeg" })
    )
  end

  def user_body(id:, login:)
    {
      "id" => id, "login" => login, "display_login" => login,
      "avatar_url" => "https://avatars.githubusercontent.com/u/#{id}?v=4",
      "name" => "Test User #{id}", "followers" => 20, "following" => 0,
      "created_at" => "2008-01-14T04:33:35Z", "updated_at" => "2008-01-14T04:33:35Z"
    }
  end

  test "fetches actor from GitHub and saves to database with all fields" do
    @stubs.get("/users/user1") { [200, github_rate_limit_headers, user_body(id: 1000001, login: "user1").to_json] }

    assert_difference("Actor.count", 1) do
      FetchActorJob.perform_now(actor_id: 1000001, login: "user1")
    end

    actor = Actor.find(1000001)
    assert_equal "user1", actor.login
    assert_equal "Test User 1000001", actor.name
    assert_equal 20, actor.followers
    assert_equal 0, actor.following
  end

  test "downloads avatar from GitHub and saves to S3 under contributor_avatars/{actor_id}" do
    @stubs.get("/users/user2") { [200, github_rate_limit_headers, user_body(id: 1000002, login: "user2").to_json] }

    FetchActorJob.perform_now(actor_id: 1000002, login: "user2")

    result = S3_CLIENT.get_object(
      bucket: ENV.fetch("S3_ASSETS_BUCKET"),
      key: "contributor_avatars/1000002"
    )
    assert result.body.read.size > 0
  end

  test "preserves original Content-Type header when saving avatar to S3" do
    @stubs.get("/users/user3") { [200, github_rate_limit_headers, user_body(id: 1000003, login: "user3").to_json] }

    Faraday.stubs(:get).returns(
      Struct.new(:body, :headers).new(@avatar_body, { "content-type" => "image/png" })
    )

    FetchActorJob.perform_now(actor_id: 1000003, login: "user3")

    result = S3_CLIENT.get_object(
      bucket: ENV.fetch("S3_ASSETS_BUCKET"),
      key: "contributor_avatars/1000003"
    )
    assert_equal "image/png", result.content_type
  end

  test "is idempotent — second call does not re-fetch or overwrite existing record" do
    Actor.create!(
      id: 1000004, login: "user4", display_login: "user4",
      avatar_url: "https://avatars.githubusercontent.com/u/1000004?v=4",
      name: "Original Name", followers: 5, following: 5
    )

    @stubs.get("/users/user4") { raise "Should not be called" }

    FetchActorJob.perform_now(actor_id: 1000004, login: "user4")

    assert_equal "Original Name", Actor.find(1000004).name
  end

  test "raises rate limit error when GitHub API responds with 403 and zero remaining" do
    rate_limit_stubs = Faraday::Adapter::Test::Stubs.new
    rate_limit_stubs.get("/users/user5") do |_env|
      [403, { "x-ratelimit-remaining" => "0", "x-ratelimit-reset" => "1777442817" },
       { "message" => "API rate limit exceeded" }.to_json]
    end

    assert_raises(GithubApiClient::RateLimitError) do
      build_test_client(stubs: rate_limit_stubs).get_user("user5")
    end
  end
end
