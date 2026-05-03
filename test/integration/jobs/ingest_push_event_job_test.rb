require_relative "../../integration_test_helper"

class IngestPushEventJobIntegrationTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  test "saves raw event JSON to S3 under raw_events/PushEvent/YYYY-MM-DD/{created_at}-{id}.json" do
    skip
  end

  test "enqueues FetchActorJob with actor_id and login from event" do
    skip
  end

  test "enqueues FetchRepositoryJob with repo_id and full_name from event" do
    skip
  end

  test "enqueues SavePushEventJob with all push_event fields" do
    skip
  end
end
