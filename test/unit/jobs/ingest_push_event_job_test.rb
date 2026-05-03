require_relative "../../unit_test_helper"

class IngestPushEventJobTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  # S3

  test "saves raw event JSON to S3 under raw_events/PushEvent/YYYY-MM-DD/{created_at}-{id}.json" do
    skip
  end

  test "S3 key uses the event created_at date for the YYYY-MM-DD segment" do
    skip
  end

  # downstream job enqueuing

  test "enqueues FetchActorJob with actor_id and login from the event" do
    skip
  end

  test "enqueues FetchRepositoryJob with repo_id and full_name from the event" do
    skip
  end

  test "enqueues SavePushEventJob with all push_event fields" do
    skip
  end
end
