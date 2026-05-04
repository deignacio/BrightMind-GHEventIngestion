require_relative "../../unit_test_helper"

class FetchRepositoryJobTest < ActiveSupport::TestCase
  test "does not call GitHub API when repository already exists in the database" do
    Repository.create!(
      id: 1296269,
      name: "Hello-World",
      full_name: "octocat/Hello-World",
      forks_count: 9,
      watchers_count: 80,
      stargazers_count: 80
    )

    GithubApiClient.any_instance.expects(:get_repo).never

    FetchRepositoryJob.perform_now(repo_id: 1296269, full_name: "octocat/Hello-World")
  end

  test "does not overwrite existing repository record on cache hit" do
    original_forks = 9
    repo = Repository.create!(
      id: 1296269,
      name: "Hello-World",
      full_name: "octocat/Hello-World",
      forks_count: original_forks,
      watchers_count: 80,
      stargazers_count: 80
    )

    GithubApiClient.any_instance.expects(:get_repo).never

    FetchRepositoryJob.perform_now(repo_id: 1296269, full_name: "octocat/Hello-World")

    repo.reload
    assert_equal original_forks, repo.forks_count
  end

end
