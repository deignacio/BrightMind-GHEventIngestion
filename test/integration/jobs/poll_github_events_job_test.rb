require_relative "../../integration_test_helper"

class PollGithubEventsJobIntegrationTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @stubs = Faraday::Adapter::Test::Stubs.new
    stub_github_client(stubs: @stubs)

    @push_event = {
      "id" => "22249084964",
      "type" => "PushEvent",
      "actor" => { "id" => 583231, "login" => "octocat" },
      "repo" => { "id" => 1296269, "name" => "octocat/Hello-World" },
      "payload" => {
        "push_id" => 10115855396,
        "ref" => "refs/heads/master",
        "head" => "7a8f3ac80e2ad2f6842cb86f576d4bfe2c03e300",
        "before" => "883efe034920928c47fe18598c01249d1a9fdabd"
      },
      "created_at" => "2022-06-07T07:50:26Z"
    }

    @watch_event = {
      "id" => "22249084947",
      "type" => "WatchEvent",
      "actor" => { "id" => 583231, "login" => "octocat" },
      "repo" => { "id" => 1296269, "name" => "octocat/Hello-World" },
      "created_at" => "2022-06-07T07:50:26Z"
    }

    @stubs.get("/events?page=1") { [200, poll_headers(etag: "abc123"), [@push_event, @watch_event].to_json] }
    @stubs.get("/events?page=2") { [200, poll_headers(etag: "def456"), [].to_json] }
    @stubs.get("/events?page=3") { [200, poll_headers(etag: "ghi789"), [].to_json] }
  end

  teardown do
    clear_enqueued_jobs
    clear_performed_jobs
  end

  test "polls all three pages of GitHub events endpoint" do
    PollGithubEventsJob.perform_now

    assert_equal "abc123", EtagRecord.find_by(endpoint: "/events?page=1").etag
    assert_equal "def456", EtagRecord.find_by(endpoint: "/events?page=2").etag
    assert_equal "ghi789", EtagRecord.find_by(endpoint: "/events?page=3").etag
  end

  test "enqueues IngestPushEventJob for each PushEvent in response" do
    assert_enqueued_with(job: IngestPushEventJob, args: [@push_event]) do
      PollGithubEventsJob.perform_now
    end
  end

  test "does not enqueue jobs for non-PushEvent event types" do
    PollGithubEventsJob.perform_now

    # Only 1 PushEvent in page 1; WatchEvent is filtered out by GithubApiClient
    assert_equal 1, enqueued_jobs.count
  end

  test "saves etag after all jobs are successfully enqueued" do
    PollGithubEventsJob.perform_now

    assert_equal "abc123", EtagRecord.find_by(endpoint: "/events?page=1").etag
    assert_equal "def456", EtagRecord.find_by(endpoint: "/events?page=2").etag
    assert_equal "ghi789", EtagRecord.find_by(endpoint: "/events?page=3").etag
  end

  test "sends current etag as If-None-Match on subsequent polls" do
    EtagRecord.upsert({ endpoint: "/events?page=1", etag: "existing-etag-123" }, unique_by: :endpoint)

    received_etag = nil
    etag_stubs = Faraday::Adapter::Test::Stubs.new
    etag_stubs.get("/events?page=1") do |env|
      received_etag = env.request_headers["If-None-Match"]
      [304, {}, ""]
    end
    etag_stubs.get("/events?page=2") { [200, poll_headers(etag: "def456"), [].to_json] }
    etag_stubs.get("/events?page=3") { [200, poll_headers(etag: "ghi789"), [].to_json] }
    stub_github_client(stubs: etag_stubs)

    PollGithubEventsJob.perform_now

    assert_equal "existing-etag-123", received_etag
  end

  test "does not enqueue jobs on 304 Not Modified response" do
    all_304_stubs = Faraday::Adapter::Test::Stubs.new
    all_304_stubs.get("/events?page=1") { [304, {}, ""] }
    all_304_stubs.get("/events?page=2") { [304, {}, ""] }
    all_304_stubs.get("/events?page=3") { [304, {}, ""] }
    stub_github_client(stubs: all_304_stubs)

    PollGithubEventsJob.perform_now

    assert_equal 0, enqueued_jobs.count
  end

  test "raises server error when GitHub API returns 500" do
    error_stubs = Faraday::Adapter::Test::Stubs.new
    error_stubs.get("/events?page=1") { [500, {}, { "message" => "Internal Server Error" }.to_json] }

    assert_raises(Faraday::ServerError) do
      build_test_client(stubs: error_stubs).get_events(page: 1)
    end
  end
end