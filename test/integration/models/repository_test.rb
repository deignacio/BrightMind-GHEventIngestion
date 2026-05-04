require_relative "../../integration_test_helper"

class RepositoryIntegrationTest < ActiveSupport::TestCase
  self.fixture_paths = [INTEGRATION_FIXTURE_PATH]
  fixtures :actors, :repositories, :push_events

  test "persists repository with all fields" do
    repo = Repository.create!(
      id: 999999,
      full_name: "testuser/testrepo",
      name: "testrepo",
      forks_count: 5,
      watchers_count: 10,
      stargazers_count: 20,
      created_at: "2023-01-01 00:00:00",
      updated_at: "2023-01-01 00:00:00"
    )
    reloaded = Repository.find(999999)
    assert_equal "testuser/testrepo", reloaded.full_name
    assert_equal "testrepo", reloaded.name
    assert_equal 5, reloaded.forks_count
    assert_equal 10, reloaded.watchers_count
    assert_equal 20, reloaded.stargazers_count
  end

  test "find_or_create_by repo_id is idempotent" do
    assert_difference("Repository.count", 1) do
      Repository.find_or_create_by!(id: 777777) do |r|
        r.full_name = "test/repo777"
        r.name = "repo777"
        r.forks_count = 1
        r.watchers_count = 2
        r.stargazers_count = 3
        r.created_at = "2023-01-01 00:00:00"
        r.updated_at = "2023-01-01 00:00:00"
      end
    end
    assert_no_difference("Repository.count") do
      Repository.find_or_create_by!(id: 777777) do |r|
        r.full_name = "should-not-change"
        r.name = "should"
        r.forks_count = 99
        r.watchers_count = 99
        r.stargazers_count = 99
        r.created_at = "2023-01-01 00:00:00"
        r.updated_at = "2023-01-01 00:00:00"
      end
    end
    repo = Repository.find(777777)
    assert_equal "test/repo777", repo.full_name
  end

  test "persisted repository has associations to push_events" do
    repo = repositories(:hello_world)
    actor = actors(:octocat)
    push_event = PushEvent.create!(
      id: "88888888888",
      actor_id: actor.id,
      repository_id: repo.id,
      push_id: 88888888888,
      ref: "refs/heads/test",
      head: "a" * 40,
      before: "b" * 40,
      created_at: "2022-01-01 00:00:00"
    )
    assert_includes repo.push_events, push_event
    assert_equal push_event, repo.push_events.find(push_event.id)
  end
end