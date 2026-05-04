require_relative "../../unit_test_helper"

class IngestPushEventJobTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @raw_event = {
      "id" => "11310409173",
      "type" => "PushEvent",
      "created_at" => "2026-05-01T22:32:41Z",
      "actor" => { "id" => 274773156, "login" => "testuser" },
      "repo" => { "id" => 1220750679, "name" => "testuser/test-repo" },
      "payload" => {
        "push_id" => 33601796939,
        "ref" => "refs/heads/main",
        "head" => "fa92a2c5b3517dd83ea19ab09f237ce07fd17885",
        "before" => "2180efd784fa09c2cbdc4b397fa8bcd56fe5c707"
      }
    }
  end

  test "enqueues FetchActorJob with actor_id and login from the event" do
    assert_enqueued_with(job: FetchActorJob, args: [{ actor_id: 274773156, login: "testuser" }]) do
      stub_s3_put
      IngestPushEventJob.perform_now(@raw_event)
    end
  end

  test "enqueues FetchRepositoryJob with repo_id and full_name from the event" do
    assert_enqueued_with(job: FetchRepositoryJob, args: [{ repo_id: 1220750679, full_name: "testuser/test-repo" }]) do
      stub_s3_put
      IngestPushEventJob.perform_now(@raw_event)
    end
  end

  test "enqueues SavePushEventJob with all push_event fields" do
    expected_args = {
      event_id: "11310409173",
      actor_id: 274773156,
      repo_id: 1220750679,
      push_id: 33601796939,
      ref: "refs/heads/main",
      head: "fa92a2c5b3517dd83ea19ab09f237ce07fd17885",
      before: "2180efd784fa09c2cbdc4b397fa8bcd56fe5c707",
      created_at: "2026-05-01T22:32:41Z"
    }
    assert_enqueued_with(job: SavePushEventJob, args: [expected_args]) do
      stub_s3_put
      IngestPushEventJob.perform_now(@raw_event)
    end
  end

  test "S3 key uses the event created_at date for the YYYY-MM-DD segment" do
    event_with_date = @raw_event.merge("created_at" => "2026-03-15T12:34:56Z")

    s3_called_with_key = nil
    ::S3_CLIENT.define_singleton_method(:put_object) do |kwargs|
      s3_called_with_key = kwargs[:key]
    end

    IngestPushEventJob.perform_now(event_with_date)

    assert_equal "raw_events/PushEvent/2026-03-15/2026-03-15T12:34:56Z-11310409173.json",
                 s3_called_with_key
  end

  # resilience: jobs enqueued even if S3 fails

  test "enqueues all downstream jobs even if S3 write fails" do
    ::S3_CLIENT.define_singleton_method(:put_object) do |_kwargs|
      raise "S3 error"
    end

    assert_enqueued_with(job: FetchActorJob, args: [{ actor_id: 274773156, login: "testuser" }]) do
      assert_enqueued_with(job: FetchRepositoryJob, args: [{ repo_id: 1220750679, full_name: "testuser/test-repo" }]) do
        assert_enqueued_with(job: SavePushEventJob) do
          assert_raises(StandardError) do
            IngestPushEventJob.perform_now(@raw_event)
          end
        end
      end
    end
  end

  test "enqueues jobs even if event structure is missing payload (jobs are enqueued before S3)" do
    # Even if the event structure is incomplete, jobs that are enqueued first won't be affected
    malformed_event = @raw_event.except("payload")

    # FetchActorJob and FetchRepositoryJob should be enqueued successfully
    assert_enqueued_with(job: FetchActorJob) do
      assert_enqueued_with(job: FetchRepositoryJob) do
        # SavePushEventJob will fail due to missing payload, but earlier jobs are already enqueued
        assert_raises(NoMethodError) do
          IngestPushEventJob.perform_now(malformed_event)
        end
      end
    end
  end

  private

  def stub_s3_put
    ::S3_CLIENT.define_singleton_method(:put_object) { |_kwargs| }
  end
end
