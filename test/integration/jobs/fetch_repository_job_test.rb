require_relative "../../integration_test_helper"

class FetchRepositoryJobIntegrationTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @stubs = Faraday::Adapter::Test::Stubs.new
    stub_github_client(stubs: @stubs)
  end

  def repo_body(id:, name:, full_name:)
    {
      "id" => id, "name" => name, "full_name" => full_name,
      "forks_count" => 9, "watchers_count" => 80, "stargazers_count" => 80,
      "created_at" => "2011-01-26T19:01:12Z", "updated_at" => "2011-01-26T19:14:43Z"
    }
  end

  test "fetches repository from GitHub and saves to database with all fields" do
    @stubs.get("/repos/testorg/repo1") do
      [200, github_rate_limit_headers, repo_body(id: 2000001, name: "repo1", full_name: "testorg/repo1").to_json]
    end

    assert_difference("Repository.count", 1) do
      FetchRepositoryJob.perform_now(repo_id: 2000001, full_name: "testorg/repo1")
    end

    repo = Repository.find(2000001)
    assert_equal "repo1", repo.name
    assert_equal "testorg/repo1", repo.full_name
    assert_equal 9, repo.forks_count
    assert_equal 80, repo.watchers_count
    assert_equal 80, repo.stargazers_count
  end

  test "is idempotent — second call does not re-fetch or overwrite existing record" do
    Repository.create!(
      id: 2000002, name: "repo2", full_name: "testorg/repo2",
      forks_count: 5, watchers_count: 10, stargazers_count: 15
    )

    @stubs.get("/repos/testorg/repo2") { raise "Should not be called" }

    FetchRepositoryJob.perform_now(repo_id: 2000002, full_name: "testorg/repo2")

    assert_equal "repo2", Repository.find(2000002).name
  end

  test "raises rate limit error when GitHub API responds with 403 and zero remaining" do
    rate_limit_stubs = Faraday::Adapter::Test::Stubs.new
    rate_limit_stubs.get("/repos/testorg/repo3") do |_env|
      [403, { "x-ratelimit-remaining" => "0", "x-ratelimit-reset" => "1777442817" },
       { "message" => "API rate limit exceeded" }.to_json]
    end

    assert_raises(GithubApiClient::RateLimitError) do
      build_test_client(stubs: rate_limit_stubs).get_repo("testorg/repo3")
    end
  end
end
