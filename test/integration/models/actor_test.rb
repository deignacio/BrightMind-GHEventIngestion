require_relative "../../integration_test_helper"

class ActorIntegrationTest < ActiveSupport::TestCase
  self.fixture_paths = [INTEGRATION_FIXTURE_PATH]
  fixtures :actors, :repositories, :push_events

  test "persists actor with all fields" do
    actor = Actor.create!(
      id: 999999,
      login: "testuser",
      display_login: "testuser",
      avatar_url: "https://example.com/avatar.png",
      name: "Test User",
      followers: 42,
      following: 7,
      created_at: "2023-01-01 00:00:00",
      updated_at: "2023-01-01 00:00:00"
    )
    reloaded = Actor.find(999999)
    assert_equal "testuser", reloaded.login
    assert_equal "Test User", reloaded.name
    assert_equal 42, reloaded.followers
    assert_equal 7, reloaded.following
  end

  test "find_or_create_by actor_id is idempotent" do
    assert_difference("Actor.count", 1) do
      Actor.find_or_create_by!(id: 888888) do |a|
        a.login = "idempotent"
        a.display_login = "idempotent"
        a.avatar_url = "https://example.com/avatar.png"
        a.name = "Idempotent"
        a.followers = 1
        a.following = 1
        a.created_at = "2023-01-01 00:00:00"
        a.updated_at = "2023-01-01 00:00:00"
      end
    end
    assert_no_difference("Actor.count") do
      Actor.find_or_create_by!(id: 888888) do |a|
        a.login = "should-not-change"
        a.display_login = "should-not-change"
        a.avatar_url = "https://example.com/avatar.png"
        a.name = "Should Not Change"
        a.followers = 99
        a.following = 99
        a.created_at = "2023-01-01 00:00:00"
        a.updated_at = "2023-01-01 00:00:00"
      end
    end
    actor = Actor.find(888888)
    assert_equal "idempotent", actor.login
  end

  test "persisted actor has associations to push_events" do
    actor = actors(:octocat)
    push_event = PushEvent.create!(
      id: "99999999999",
      actor_id: actor.id,
      repository_id: repositories(:hello_world).id,
      push_id: 99999999999,
      ref: "refs/heads/test",
      head: "a" * 40,
      before: "b" * 40,
      created_at: "2022-01-01 00:00:00"
    )
    assert_includes actor.push_events, push_event
    assert_equal push_event, actor.push_events.find(push_event.id)
  end
end