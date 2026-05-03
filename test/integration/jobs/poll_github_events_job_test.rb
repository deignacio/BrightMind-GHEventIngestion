require_relative "../../integration_test_helper"

class PollGithubEventsJobIntegrationTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  test "polls all three pages of GitHub events endpoint" do
    skip
  end

  test "enqueues IngestPushEventJob for each PushEvent in response" do
    skip
  end

  test "does not enqueue jobs for non-PushEvent event types" do
    skip
  end

  test "saves etag after all jobs are successfully enqueued" do
    skip
  end

  test "sends current etag as If-None-Match on subsequent polls" do
    skip
  end

  test "does not enqueue jobs on 304 Not Modified response" do
    skip
  end

  test "retries on GitHub API error" do
    skip
  end
end
