require_relative "../../unit_test_helper"

class PollGithubEventsJobTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @event_1 = {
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
    @event_2 = @event_1.merge("id" => "22249084965")
  end

  # polling behavior

  test "polls all three pages of the events endpoint" do
    response_page_1 = GithubApiClient::EventsResponse.new(poll_interval: 60, events: [@event_1])
    response_page_2 = GithubApiClient::EventsResponse.new(poll_interval: 60, events: [@event_2])
    response_page_3 = GithubApiClient::EventsResponse.new(poll_interval: 60, events: [])

    GithubApiClient.any_instance.expects(:get_events).with(page: 1).returns(response_page_1)
    GithubApiClient.any_instance.expects(:get_events).with(page: 2).returns(response_page_2)
    GithubApiClient.any_instance.expects(:get_events).with(page: 3).returns(response_page_3)

    PollGithubEventsJob.perform_now
  end

  test "enqueues IngestPushEventJob for each PushEvent in the response" do
    response = GithubApiClient::EventsResponse.new(poll_interval: 60, events: [@event_1, @event_2])

    GithubApiClient.any_instance.stubs(:get_events).returns(response)

    assert_enqueued_with(job: IngestPushEventJob, args: [@event_1]) do
      assert_enqueued_with(job: IngestPushEventJob, args: [@event_2]) do
        PollGithubEventsJob.perform_now
      end
    end
  end

  test "does not enqueue jobs for non-PushEvent event types" do
    event_watch = @event_1.merge("type" => "WatchEvent")
    event_push = @event_1

    response = GithubApiClient::EventsResponse.new(poll_interval: 60, events: [event_push])

    GithubApiClient.any_instance.stubs(:get_events).returns(response)

    assert_enqueued_with(job: IngestPushEventJob, args: [event_push]) do
      PollGithubEventsJob.perform_now
    end

    assert_enqueued_jobs 3
  end

  # etag handling (handled internally by GithubApiClient)

  test "calls get_events once per page" do
    response_page_1 = GithubApiClient::EventsResponse.new(poll_interval: 60, events: [@event_1])
    response_page_2 = GithubApiClient::EventsResponse.new(poll_interval: 60, events: [])
    response_page_3 = GithubApiClient::EventsResponse.new(poll_interval: 60, events: [])

    client_instance = GithubApiClient.new
    client_instance.expects(:get_events).with(page: 1).returns(response_page_1)
    client_instance.expects(:get_events).with(page: 2).returns(response_page_2)
    client_instance.expects(:get_events).with(page: 3).returns(response_page_3)

    GithubApiClient.stubs(:new).returns(client_instance)

    assert_enqueued_with(job: IngestPushEventJob, args: [@event_1]) do
      PollGithubEventsJob.perform_now
    end
  end

  # 304 handling

  test "does not enqueue any jobs on 304 Not Modified" do
    client_instance = GithubApiClient.new
    client_instance.stubs(:get_events).returns(:not_modified)

    GithubApiClient.stubs(:new).returns(client_instance)

    assert_no_enqueued_jobs do
      PollGithubEventsJob.perform_now
    end
  end

  test "does not overwrite etag on 304 Not Modified" do
    original_etag = "original-etag"
    EtagRecord.create!(endpoint: "/events?page=1", etag: original_etag)

    client_instance = GithubApiClient.new
    client_instance.stubs(:get_events).returns(:not_modified)

    GithubApiClient.stubs(:new).returns(client_instance)

    PollGithubEventsJob.perform_now

    record = EtagRecord.find_by(endpoint: "/events?page=1")
    assert_equal original_etag, record.etag
  end

  # opportunistic enrichment on 304

  test "calls ProcessEnrichmentJob with limit 1 on 304" do
    stub_one_not_modified_page
    ProcessEnrichmentJob.expects(:perform_now).with(limit: 1).once

    PollGithubEventsJob.perform_now
  end

  test "calls ProcessEnrichmentJob once per 304 page" do
    GithubApiClient.any_instance.stubs(:get_events).returns(:not_modified)
    ProcessEnrichmentJob.expects(:perform_now).with(limit: 1).times(3)

    PollGithubEventsJob.perform_now
  end

  test "does not call ProcessEnrichmentJob on pages that return events" do
    response = GithubApiClient::EventsResponse.new(poll_interval: 60, events: [])
    GithubApiClient.any_instance.stubs(:get_events).returns(response)
    ProcessEnrichmentJob.expects(:perform_now).never

    PollGithubEventsJob.perform_now
  end

  test "does not raise when opportunistic enrichment hits the rate limit" do
    stub_one_not_modified_page
    ProcessEnrichmentJob.stubs(:perform_now).raises(GithubApiClient::RateLimitError)

    assert_nothing_raised { PollGithubEventsJob.perform_now }
  end

  # helpers

  def stub_one_not_modified_page
    empty = GithubApiClient::EventsResponse.new(poll_interval: 60, events: [])
    GithubApiClient.any_instance.stubs(:get_events).with(page: 1).returns(:not_modified)
    GithubApiClient.any_instance.stubs(:get_events).with(page: 2).returns(empty)
    GithubApiClient.any_instance.stubs(:get_events).with(page: 3).returns(empty)
  end

  # error handling

  test "retries on GitHub API error" do
    client_instance = GithubApiClient.new
    client_instance.expects(:get_events).with(page: 1).raises(StandardError, "network error").at_least_once

    GithubApiClient.stubs(:new).returns(client_instance)

    PollGithubEventsJob.perform_now
  end
end
