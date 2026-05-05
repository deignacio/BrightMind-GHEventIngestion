require_relative "../../unit_test_helper"

class FetchRepositoryJobTest < ActiveSupport::TestCase
  test "does not call GitHub API when repository is already enriched" do
    Repository.create!(
      id: 1296269,
      name: "Hello-World",
      full_name: "octocat/Hello-World",
      forks_count: 9,
      watchers_count: 80,
      stargazers_count: 80,
      enriched: true
    )

    GithubApiClient.any_instance.expects(:get_repo).never

    FetchRepositoryJob.perform_now(repo_id: 1296269, full_name: "octocat/Hello-World")
  end

  test "calls GitHub API when repository stub exists but is not yet enriched" do
    Repository.create!(id: 1296269, name: "Hello-World", full_name: "octocat/Hello-World")

    mock_response = Struct.new(:id, :name, :full_name, :forks_count, :watchers_count, :stargazers_count, :created_at, :updated_at).new(
      1296269, "Hello-World", "octocat/Hello-World", 9, 80, 80, "2011-01-26T19:01:12Z", "2022-01-01T19:01:12Z"
    )
    GithubApiClient.any_instance.expects(:get_repo).once.returns(mock_response)

    FetchRepositoryJob.perform_now(repo_id: 1296269, full_name: "octocat/Hello-World")
  end

  test "does not overwrite existing enriched repository record on cache hit" do
    original_forks = 9
    repo = Repository.create!(
      id: 1296269,
      name: "Hello-World",
      full_name: "octocat/Hello-World",
      forks_count: original_forks,
      watchers_count: 80,
      stargazers_count: 80,
      enriched: true
    )

    GithubApiClient.any_instance.expects(:get_repo).never

    FetchRepositoryJob.perform_now(repo_id: 1296269, full_name: "octocat/Hello-World")

    repo.reload
    assert_equal original_forks, repo.forks_count
  end

end
