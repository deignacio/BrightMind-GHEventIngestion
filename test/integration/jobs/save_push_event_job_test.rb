require_relative "../../integration_test_helper"

class SavePushEventJobIntegrationTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @actor = Actor.create!(
      id: 3000001, login: "savetest", display_login: "savetest",
      avatar_url: "https://avatars.githubusercontent.com/u/3000001?v=4",
      followers: 100, following: 10
    )
    @repo = Repository.create!(
      id: 3000001, name: "save-test-repo", full_name: "savetest/save-test-repo",
      forks_count: 9, watchers_count: 80, stargazers_count: 80
    )
  end

  test "saves push event to database when actor and repository are available" do
    SavePushEventJob.perform_now(
      event_id: "30000000001",
      actor_id: @actor.id,
      repo_id: @repo.id,
      push_id: 30000000001,
      ref: "refs/heads/main",
      head: "a" * 40,
      before: "b" * 40,
      created_at: "2022-06-07T07:50:26Z"
    )

    event = PushEvent.find("30000000001")
    assert_equal @actor.id, event.actor_id
    assert_equal @repo.id, event.repository_id
    assert_equal 30000000001, event.push_id
    assert_equal "refs/heads/main", event.ref
  end

  test "does not persist event when actor has not been persisted yet" do
    assert_raises(ActiveRecord::RecordInvalid) do
      PushEvent.create!(
        id: "99999999999",
        actor_id: 999999999,
        repository_id: @repo.id,
        push_id: 99999999999,
        ref: "refs/heads/test",
        head: "a" * 40,
        before: "b" * 40,
        created_at: "2022-06-01T00:00:00"
      )
    end
    assert_equal 0, PushEvent.where(id: "99999999999").count
  end

  test "does not persist event when repository has not been persisted yet" do
    assert_raises(ActiveRecord::RecordInvalid) do
      PushEvent.create!(
        id: "88888888888",
        actor_id: @actor.id,
        repository_id: 999999999,
        push_id: 88888888888,
        ref: "refs/heads/test",
        head: "a" * 40,
        before: "b" * 40,
        created_at: "2022-06-01T00:00:00"
      )
    end
    assert_equal 0, PushEvent.where(id: "88888888888").count
  end

  test "is idempotent — duplicate event ids are discarded not retried" do
    args = {
      event_id: "30000000002",
      actor_id: @actor.id,
      repo_id: @repo.id,
      push_id: 30000000002,
      ref: "refs/heads/main",
      head: "x" * 40,
      before: "y" * 40,
      created_at: "2022-06-01T00:00:00"
    }
    SavePushEventJob.perform_now(**args)
    SavePushEventJob.perform_now(**args)

    assert_equal 1, PushEvent.where(id: "30000000002").count
  end
end