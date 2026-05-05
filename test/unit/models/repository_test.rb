require_relative "../../unit_test_helper"

class RepositoryTest < ActiveSupport::TestCase
  test "stub is valid with only id, name, and full_name" do
    repo = Repository.new(id: 1296269, name: "Hello-World", full_name: "octocat/Hello-World")
    assert repo.valid?
  end

  test "is invalid without full_name" do
    repo = Repository.new(id: 1296269, name: "Hello-World")
    assert_not repo.valid?
  end

  test "is invalid without name" do
    repo = Repository.new(id: 1296269, full_name: "octocat/Hello-World")
    assert_not repo.valid?
  end

  test "enriched repository is invalid without forks_count" do
    repo = Repository.new(
      id: 1296269, name: "Hello-World", full_name: "octocat/Hello-World",
      enriched: true, watchers_count: 80, stargazers_count: 80
    )
    assert_not repo.valid?
  end

  test "enriched repository is invalid without watchers_count" do
    repo = Repository.new(
      id: 1296269, name: "Hello-World", full_name: "octocat/Hello-World",
      enriched: true, forks_count: 9, stargazers_count: 80
    )
    assert_not repo.valid?
  end

  test "enriched repository is invalid without stargazers_count" do
    repo = Repository.new(
      id: 1296269, name: "Hello-World", full_name: "octocat/Hello-World",
      enriched: true, forks_count: 9, watchers_count: 80
    )
    assert_not repo.valid?
  end

  test "enriched repository is valid with all enrichment fields" do
    repo = Repository.new(
      id: 1296269, name: "Hello-World", full_name: "octocat/Hello-World",
      enriched: true, forks_count: 9, watchers_count: 80, stargazers_count: 80
    )
    assert repo.valid?
  end

  test "has many push_events" do
    actor = Actor.create!(id: 583231, login: "octocat")
    repo = Repository.create!(id: 1296269, name: "Hello-World", full_name: "octocat/Hello-World")
    event = PushEvent.create!(
      id: "22249084964",
      actor_id: actor.id,
      repository_id: repo.id,
      push_id: 10115855396,
      ref: "refs/heads/master",
      head: "7a8f3ac80e2ad2f6842cb86f576d4bfe2c03e300",
      before: "883efe034920928c47fe18598c01249d1a9fdabd"
    )
    assert_equal [event], repo.push_events
  end
end
