require_relative "../../integration_test_helper"

class PushEventIntegrationTest < ActiveSupport::TestCase
  self.fixture_paths = [INTEGRATION_FIXTURE_PATH]
  fixtures :actors, :repositories

  test "persists push event with all fields" do
    actor = actors(:octocat)
    repo = repositories(:hello_world)
    push_event = PushEvent.create!(
      id: "11111111111",
      actor_id: actor.id,
      repository_id: repo.id,
      push_id: 11111111111,
      ref: "refs/heads/feature",
      head: "abc123" * 10,
      before: "def456" * 10,
      created_at: "2022-06-01 00:00:00"
    )
    reloaded = PushEvent.find("11111111111")
    assert_equal 11111111111, reloaded.push_id
    assert_equal "refs/heads/feature", reloaded.ref
    assert_equal actor.id, reloaded.actor_id
    assert_equal repo.id, reloaded.repository_id
  end

  test "push event requires valid actor association" do
    repo = repositories(:hello_world)
    assert_raises(ActiveRecord::RecordInvalid) do
      PushEvent.create!(
        id: "22222222222",
        actor_id: 999999999,
        repository_id: repo.id,
        push_id: 22222222222,
        ref: "refs/heads/test",
        head: "a" * 40,
        before: "b" * 40,
        created_at: "2022-06-01 00:00:00"
      )
    end
  end

  test "push event requires valid repository association" do
    actor = actors(:octocat)
    assert_raises(ActiveRecord::RecordInvalid) do
      PushEvent.create!(
        id: "33333333333",
        actor_id: actor.id,
        repository_id: 999999999,
        push_id: 33333333333,
        ref: "refs/heads/test",
        head: "a" * 40,
        before: "b" * 40,
        created_at: "2022-06-01 00:00:00"
      )
    end
  end

  test "push event is idempotent by event id" do
    actor = actors(:octocat)
    repo = repositories(:hello_world)
    attrs = {
      id: "44444444444",
      actor_id: actor.id,
      repository_id: repo.id,
      push_id: 44444444444,
      ref: "refs/heads/main",
      head: "x" * 40,
      before: "y" * 40,
      created_at: "2022-06-01 00:00:00"
    }
    result1 = PushEvent.upsert(attrs, unique_by: :id)
    result2 = PushEvent.upsert(attrs, unique_by: :id)
    assert_equal 1, PushEvent.where(id: "44444444444").count
  end
end