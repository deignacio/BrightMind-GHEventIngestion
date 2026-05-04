require_relative "../../unit_test_helper"

class SavePushEventJobTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @actor = Actor.create!(
      id: 583231,
      login: "octocat",
      display_login: "octocat",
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

  # happy path

  test "saves push event when actor and repository are already persisted" do
    SavePushEventJob.perform_now(
      event_id: "22249084964",
      actor_id: @actor.id,
      repo_id: @repo.id,
      push_id: 10115855396,
      ref: "refs/heads/master",
      head: "7a8f3ac80e2ad2f6842cb86f576d4bfe2c03e300",
      before: "883efe034920928c47fe18598c01249d1a9fdabd",
      created_at: "2022-06-07 07:50:26"
    )

    event = PushEvent.find("22249084964")
    assert_equal @actor.id, event.actor_id
    assert_equal @repo.id, event.repository_id
  end

  test "saves push event with all payload fields" do
    SavePushEventJob.perform_now(
      event_id: "22249084964",
      actor_id: @actor.id,
      repo_id: @repo.id,
      push_id: 10115855396,
      ref: "refs/heads/master",
      head: "7a8f3ac80e2ad2f6842cb86f576d4bfe2c03e300",
      before: "883efe034920928c47fe18598c01249d1a9fdabd",
      created_at: "2022-06-07 07:50:26"
    )

    event = PushEvent.find("22249084964")
    assert_equal "22249084964", event.id
    assert_equal @actor.id, event.actor_id
    assert_equal @repo.id, event.repository_id
    assert_equal 10115855396, event.push_id
    assert_equal "refs/heads/master", event.ref
    assert_equal "7a8f3ac80e2ad2f6842cb86f576d4bfe2c03e300", event.head
    assert_equal "883efe034920928c47fe18598c01249d1a9fdabd", event.before
  end

  # FK retry behavior

  test "raises validation error when actor does not exist" do
    assert_raises(ActiveRecord::RecordInvalid) do
      PushEvent.create!(
        id: "22249084964",
        actor_id: 999999,
        repository_id: @repo.id,
        push_id: 10115855396,
        ref: "refs/heads/master",
        head: "7a8f3ac80e2ad2f6842cb86f576d4bfe2c03e300",
        before: "883efe034920928c47fe18598c01249d1a9fdabd",
        created_at: "2022-06-07 07:50:26"
      )
    end
  end

  test "raises validation error when repository does not exist" do
    assert_raises(ActiveRecord::RecordInvalid) do
      PushEvent.create!(
        id: "22249084964",
        actor_id: @actor.id,
        repository_id: 999999,
        push_id: 10115855396,
        ref: "refs/heads/master",
        head: "7a8f3ac80e2ad2f6842cb86f576d4bfe2c03e300",
        before: "883efe034920928c47fe18598c01249d1a9fdabd",
        created_at: "2022-06-07 07:50:26"
      )
    end
  end

  # idempotency

  test "is discarded rather than retried on duplicate event id" do
    SavePushEventJob.perform_now(
      event_id: "22249084964",
      actor_id: @actor.id,
      repo_id: @repo.id,
      push_id: 10115855396,
      ref: "refs/heads/master",
      head: "7a8f3ac80e2ad2f6842cb86f576d4bfe2c03e300",
      before: "883efe034920928c47fe18598c01249d1a9fdabd",
      created_at: "2022-06-07 07:50:26"
    )

    assert_no_changes -> { PushEvent.count } do
      SavePushEventJob.perform_now(
        event_id: "22249084964",
        actor_id: @actor.id,
        repo_id: @repo.id,
        push_id: 10115855396,
        ref: "refs/heads/master",
        head: "7a8f3ac80e2ad2f6842cb86f576d4bfe2c03e300",
        before: "883efe034920928c47fe18598c01249d1a9fdabd",
        created_at: "2022-06-07 07:50:26"
      )
    end
  end

  test "does not create a duplicate push event when performed twice" do
    SavePushEventJob.perform_now(
      event_id: "22249084964",
      actor_id: @actor.id,
      repo_id: @repo.id,
      push_id: 10115855396,
      ref: "refs/heads/master",
      head: "7a8f3ac80e2ad2f6842cb86f576d4bfe2c03e300",
      before: "883efe034920928c47fe18598c01249d1a9fdabd",
      created_at: "2022-06-07 07:50:26"
    )

    SavePushEventJob.perform_now(
      event_id: "22249084964",
      actor_id: @actor.id,
      repo_id: @repo.id,
      push_id: 10115855396,
      ref: "refs/heads/master",
      head: "7a8f3ac80e2ad2f6842cb86f576d4bfe2c03e300",
      before: "883efe034920928c47fe18598c01249d1a9fdabd",
      created_at: "2022-06-07 07:50:26"
    )

    assert_equal 1, PushEvent.where(id: "22249084964").count
  end
end
