require_relative "../../unit_test_helper"

class PushEventTest < ActiveSupport::TestCase
  setup do
    @actor = Actor.create!(
      id: 583231,
      login: "octocat",
      avatar_url: "https://avatars.githubusercontent.com/u/583231?v=4",
      followers: 100,
      following: 10
    )
    @repo = Repository.create!(
      id: 1296269,
      name: "Hello-World",
      full_name: "octocat/Hello-World",
      forks_count: 9,
      watchers_count: 80,
      stargazers_count: 80
    )
  end

  test "is valid with all required fields" do
    event = PushEvent.new(
      id: "22249084964",
      actor_id: @actor.id,
      repository_id: @repo.id,
      push_id: 10115855396,
      ref: "refs/heads/master",
      head: "7a8f3ac80e2ad2f6842cb86f576d4bfe2c03e300",
      before: "883efe034920928c47fe18598c01249d1a9fdabd"
    )
    assert event.valid?
  end

  test "is invalid without actor" do
    event = PushEvent.new(
      id: "22249084964",
      repository_id: @repo.id,
      push_id: 10115855396,
      ref: "refs/heads/master",
      head: "7a8f3ac80e2ad2f6842cb86f576d4bfe2c03e300",
      before: "883efe034920928c47fe18598c01249d1a9fdabd"
    )
    assert_not event.valid?
  end

  test "is invalid without repository" do
    event = PushEvent.new(
      id: "22249084964",
      actor_id: @actor.id,
      push_id: 10115855396,
      ref: "refs/heads/master",
      head: "7a8f3ac80e2ad2f6842cb86f576d4bfe2c03e300",
      before: "883efe034920928c47fe18598c01249d1a9fdabd"
    )
    assert_not event.valid?
  end

  test "is invalid without push_id" do
    event = PushEvent.new(
      id: "22249084964",
      actor_id: @actor.id,
      repository_id: @repo.id,
      ref: "refs/heads/master",
      head: "7a8f3ac80e2ad2f6842cb86f576d4bfe2c03e300",
      before: "883efe034920928c47fe18598c01249d1a9fdabd"
    )
    assert_not event.valid?
  end

  test "is invalid without ref" do
    event = PushEvent.new(
      id: "22249084964",
      actor_id: @actor.id,
      repository_id: @repo.id,
      push_id: 10115855396,
      head: "7a8f3ac80e2ad2f6842cb86f576d4bfe2c03e300",
      before: "883efe034920928c47fe18598c01249d1a9fdabd"
    )
    assert_not event.valid?
  end

  test "is invalid without head" do
    event = PushEvent.new(
      id: "22249084964",
      actor_id: @actor.id,
      repository_id: @repo.id,
      push_id: 10115855396,
      ref: "refs/heads/master",
      before: "883efe034920928c47fe18598c01249d1a9fdabd"
    )
    assert_not event.valid?
  end

  test "is invalid without before" do
    event = PushEvent.new(
      id: "22249084964",
      actor_id: @actor.id,
      repository_id: @repo.id,
      push_id: 10115855396,
      ref: "refs/heads/master",
      head: "7a8f3ac80e2ad2f6842cb86f576d4bfe2c03e300"
    )
    assert_not event.valid?
  end

  test "belongs to actor" do
    event = PushEvent.create!(
      id: "22249084964",
      actor_id: @actor.id,
      repository_id: @repo.id,
      push_id: 10115855396,
      ref: "refs/heads/master",
      head: "7a8f3ac80e2ad2f6842cb86f576d4bfe2c03e300",
      before: "883efe034920928c47fe18598c01249d1a9fdabd"
    )
    assert_equal @actor, event.actor
  end

  test "belongs to repository" do
    event = PushEvent.create!(
      id: "22249084964",
      actor_id: @actor.id,
      repository_id: @repo.id,
      push_id: 10115855396,
      ref: "refs/heads/master",
      head: "7a8f3ac80e2ad2f6842cb86f576d4bfe2c03e300",
      before: "883efe034920928c47fe18598c01249d1a9fdabd"
    )
    assert_equal @repo, event.repository
  end
end
