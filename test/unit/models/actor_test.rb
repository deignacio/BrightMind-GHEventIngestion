require_relative "../../unit_test_helper"

class ActorTest < ActiveSupport::TestCase
  test "is valid with all required fields" do
    actor = Actor.new(
      id: 583231,
      login: "octocat",
      avatar_url: "https://avatars.githubusercontent.com/u/583231?v=4",
      followers: 100,
      following: 10
    )
    assert actor.valid?
  end

  test "is invalid without login" do
    actor = Actor.new(
      id: 583231,
      avatar_url: "https://avatars.githubusercontent.com/u/583231?v=4",
      followers: 100,
      following: 10
    )
    assert_not actor.valid?
  end

  test "is invalid without avatar_url" do
    actor = Actor.new(
      id: 583231,
      login: "octocat",
      followers: 100,
      following: 10
    )
    assert_not actor.valid?
  end

  test "is invalid without followers" do
    actor = Actor.new(
      id: 583231,
      login: "octocat",
      avatar_url: "https://avatars.githubusercontent.com/u/583231?v=4",
      following: 10
    )
    assert_not actor.valid?
  end

  test "is invalid without following" do
    actor = Actor.new(
      id: 583231,
      login: "octocat",
      avatar_url: "https://avatars.githubusercontent.com/u/583231?v=4",
      followers: 100
    )
    assert_not actor.valid?
  end

  test "has many push_events" do
    actor = Actor.create!(
      id: 583231,
      login: "octocat",
      avatar_url: "https://avatars.githubusercontent.com/u/583231?v=4",
      followers: 100,
      following: 10
    )
    repo = Repository.create!(
      id: 1296269,
      name: "Hello-World",
      full_name: "octocat/Hello-World",
      forks_count: 9,
      watchers_count: 80,
      stargazers_count: 80
    )
    event = PushEvent.create!(
      id: "22249084964",
      actor_id: actor.id,
      repository_id: repo.id,
      push_id: 10115855396,
      ref: "refs/heads/master",
      head: "7a8f3ac80e2ad2f6842cb86f576d4bfe2c03e300",
      before: "883efe034920928c47fe18598c01249d1a9fdabd"
    )
    assert_equal [event], actor.push_events
  end
end
