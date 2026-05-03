require_relative "../../unit_test_helper"

class PollGithubEventsJobTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  # polling behavior

  test "polls all three pages of the events endpoint" do
    skip
  end

  test "enqueues IngestPushEventJob for each PushEvent in the response" do
    skip
  end

  test "does not enqueue jobs for non-PushEvent event types" do
    skip
  end

  # etag handling

  test "saves etag after all jobs are successfully enqueued" do
    skip
  end

  test "does not save etag if job enqueue fails" do
    skip
  end

  test "sends current etag as If-None-Match on subsequent polls" do
    skip
  end

  # 304 handling

  test "does not enqueue any jobs on 304 Not Modified" do
    skip
  end

  test "does not overwrite etag on 304 Not Modified" do
    skip
  end

  # error handling

  test "retries on GitHub API error" do
    skip
  end
end
