require "test_helper"

class FetchActorJobTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  # cache behavior

  test "does not call GitHub API when actor already exists in the database" do
    skip
  end

  test "does not overwrite existing actor record on cache hit" do
    skip
  end

  # cache miss

  test "fetches actor from GitHub API when actor is not in the database" do
    skip
  end

  test "saves actor to the database after fetching from GitHub" do
    skip
  end

  test "saves actor with all fields from the GitHub user response" do
    skip
  end

  # avatar

  test "downloads avatar and saves it to S3 under contributor_avatars/{actor_id}" do
    skip
  end

  test "preserves original Content-Type header when saving avatar to S3" do
    skip
  end

  # idempotency

  test "is idempotent when performed twice with the same actor_id" do
    skip
  end

  # error handling

  test "retries on GitHub API rate limit error" do
    skip
  end
end
