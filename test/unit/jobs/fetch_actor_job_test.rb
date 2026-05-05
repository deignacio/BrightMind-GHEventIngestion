require_relative "../../unit_test_helper"

class FetchActorJobTest < ActiveSupport::TestCase
  test "does not call GitHub API when actor is already enriched" do
    Actor.create!(
      id: 583231,
      login: "octocat",
      display_login: "octocat",
      avatar_url: "https://avatars.githubusercontent.com/u/583231?v=4",
      followers: 100,
      following: 10,
      enriched: true
    )

    GithubApiClient.any_instance.expects(:get_user).never

    FetchActorJob.perform_now(actor_id: 583231, login: "octocat")
  end

  test "calls GitHub API when actor stub exists but is not yet enriched" do
    Actor.create!(id: 583231, login: "octocat")

    mock_response = Struct.new(:id, :login, :display_login, :avatar_url, :name, :followers, :following, :created_at, :updated_at).new(
      583231, "octocat", "octocat", "https://avatars.githubusercontent.com/u/583231?v=4",
      "The Octocat", 100, 10, "2011-01-25T18:44:36Z", "2022-01-01T19:01:12Z"
    )
    GithubApiClient.any_instance.expects(:get_user).once.returns(mock_response)
    Faraday.stubs(:get).raises(StandardError, "avatar skip")

    FetchActorJob.perform_now(actor_id: 583231, login: "octocat")
  end

  test "does not overwrite existing enriched actor record on cache hit" do
    original_name = "Original Name"
    actor = Actor.create!(
      id: 583231,
      login: "octocat",
      display_login: "octocat",
      avatar_url: "https://avatars.githubusercontent.com/u/583231?v=4",
      name: original_name,
      followers: 100,
      following: 10,
      enriched: true
    )

    GithubApiClient.any_instance.expects(:get_user).never

    FetchActorJob.perform_now(actor_id: 583231, login: "octocat")

    actor.reload
    assert_equal original_name, actor.name
  end

  # resilience: avatar failure doesn't prevent actor persistence

  test "saves actor to database even if avatar download fails" do
    # Mock GitHub API to return user data
    mock_response = Struct.new(:id, :login, :display_login, :avatar_url, :name, :followers, :following, :created_at, :updated_at).new(
      583231, "octocat", "octocat", "https://avatars.githubusercontent.com/u/583231?v=4",
      "The Octocat", 100, 10, "2011-01-25T18:44:36Z", "2022-01-01T19:01:12Z"
    )
    GithubApiClient.any_instance.stubs(:get_user).returns(mock_response)

    # Avatar download fails
    Faraday.stubs(:get).raises(StandardError, "Network error")

    # Job completes without raising
    FetchActorJob.perform_now(actor_id: 583231, login: "octocat")

    # Actor is persisted
    actor = Actor.find(583231)
    assert_equal "octocat", actor.login
    assert_equal "The Octocat", actor.name
  end

  test "saves actor to database even if S3 upload fails" do
    # Mock GitHub API
    mock_response = Struct.new(:id, :login, :display_login, :avatar_url, :name, :followers, :following, :created_at, :updated_at).new(
      583231, "octocat", "octocat", "https://avatars.githubusercontent.com/u/583231?v=4",
      "The Octocat", 100, 10, "2011-01-25T18:44:36Z", "2022-01-01T19:01:12Z"
    )
    GithubApiClient.any_instance.stubs(:get_user).returns(mock_response)

    # Avatar download succeeds but S3 upload fails
    avatar_response = Struct.new(:body, :headers).new(
      "image-data",
      { "content-type" => "image/png" }
    )
    Faraday.stubs(:get).returns(avatar_response)
    ::S3_CLIENT.stubs(:put_object).raises(StandardError, "S3 upload failed")

    # Job completes without raising
    FetchActorJob.perform_now(actor_id: 583231, login: "octocat")

    # Actor is persisted despite avatar upload failure
    actor = Actor.find(583231)
    assert_equal "octocat", actor.login
    assert_equal "The Octocat", actor.name
  end

  test "completes without raising when avatar download fails" do
    mock_response = Struct.new(:id, :login, :display_login, :avatar_url, :name, :followers, :following, :created_at, :updated_at).new(
      583231, "octocat", "octocat", "https://avatars.githubusercontent.com/u/583231?v=4",
      "The Octocat", 100, 10, "2011-01-25T18:44:36Z", "2022-01-01T19:01:12Z"
    )
    GithubApiClient.any_instance.stubs(:get_user).returns(mock_response)

    Faraday.stubs(:get).raises(StandardError, "Network timeout")

    # Should complete without raising
    FetchActorJob.perform_now(actor_id: 583231, login: "octocat")

    # Actor still persisted and enriched
    assert Actor.where(id: 583231, enriched: true).exists?
  end

  test "completes without raising when S3 upload fails" do
    mock_response = Struct.new(:id, :login, :display_login, :avatar_url, :name, :followers, :following, :created_at, :updated_at).new(
      583231, "octocat", "octocat", "https://avatars.githubusercontent.com/u/583231?v=4",
      "The Octocat", 100, 10, "2011-01-25T18:44:36Z", "2022-01-01T19:01:12Z"
    )
    GithubApiClient.any_instance.stubs(:get_user).returns(mock_response)

    avatar_response = Struct.new(:body, :headers).new(
      "image-data",
      { "content-type" => "image/png" }
    )
    Faraday.stubs(:get).returns(avatar_response)
    ::S3_CLIENT.stubs(:put_object).raises(StandardError, "S3 bucket not accessible")

    # Should complete without raising
    FetchActorJob.perform_now(actor_id: 583231, login: "octocat")

    # Actor still persisted
    assert Actor.exists?(583231)
  end
end
