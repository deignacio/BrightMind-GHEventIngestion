require_relative "../../integration_test_helper"

class IngestPushEventJobIntegrationTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @raw_event = {
      "id" => "22249084964",
      "type" => "PushEvent",
      "created_at" => "2022-06-07T07:50:26Z",
      "actor" => { "id" => 583231, "login" => "octocat" },
      "repo" => { "id" => 1296269, "name" => "octocat/Hello-World" },
      "payload" => {
        "push_id" => 10115855396,
        "ref" => "refs/heads/master",
        "head" => "7a8f3ac80e2ad2f6842cb86f576d4bfe2c03e300",
        "before" => "883efe034920928c47fe18598c01249d1a9fdabd"
      }
    }
  end

  teardown do
    clear_enqueued_jobs
    clear_performed_jobs
  end

  test "saves raw event JSON to S3 under raw_events/PushEvent/YYYY-MM-DD/{created_at}-{id}.json" do
    IngestPushEventJob.perform_now(@raw_event)

    s3_client = S3_CLIENT
    result = s3_client.get_object(
      bucket: ENV.fetch("S3_EVENTS_BUCKET"),
      key: "raw_events/PushEvent/2022-06-07/2022-06-07T07:50:26Z-22249084964.json"
    )
    body = JSON.parse(result.body.read)
    assert_equal "22249084964", body["id"]
    assert_equal "PushEvent", body["type"]
  end

  test "enqueues FetchActorJob with actor_id and login from event" do
    assert_enqueued_with(job: FetchActorJob, args: [{ actor_id: 583231, login: "octocat" }]) do
      IngestPushEventJob.perform_now(@raw_event)
    end
  end

  test "enqueues FetchRepositoryJob with repo_id and full_name from event" do
    assert_enqueued_with(job: FetchRepositoryJob, args: [{ repo_id: 1296269, full_name: "octocat/Hello-World" }]) do
      IngestPushEventJob.perform_now(@raw_event)
    end
  end

  test "enqueues SavePushEventJob with all push_event fields" do
    expected_args = {
      event_id: "22249084964",
      actor_id: 583231,
      repo_id: 1296269,
      push_id: 10115855396,
      ref: "refs/heads/master",
      head: "7a8f3ac80e2ad2f6842cb86f576d4bfe2c03e300",
      before: "883efe034920928c47fe18598c01249d1a9fdabd",
      created_at: "2022-06-07T07:50:26Z"
    }
    assert_enqueued_with(job: SavePushEventJob, args: [expected_args]) do
      IngestPushEventJob.perform_now(@raw_event)
    end
  end
end
