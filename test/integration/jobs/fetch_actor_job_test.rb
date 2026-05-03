require_relative "../../integration_test_helper"

class FetchActorJobIntegrationTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  test "fetches actor from GitHub and saves to database with all fields" do
    skip
  end

  test "downloads avatar from GitHub and saves to S3 under contributor_avatars/{actor_id}" do
    skip
  end

  test "preserves original Content-Type header when saving avatar to S3" do
    skip
  end

  test "is idempotent — second call does not re-fetch or overwrite existing record" do
    skip
  end

  test "retries on GitHub API rate limit error" do
    skip
  end
end
