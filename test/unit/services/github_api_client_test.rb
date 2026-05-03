require_relative "../../unit_test_helper"

class GithubApiClientTest < ActiveSupport::TestCase
  # get_events

  test "get_events sends If-None-Match header when etag is provided" do
    skip
  end

  test "get_events omits If-None-Match header when no etag is provided" do
    skip
  end

  test "get_events returns EventsResponse with parsed events on 200" do
    skip
  end

  test "get_events returns :not_modified on 304" do
    skip
  end

  test "get_events only includes PushEvent type in returned events" do
    skip
  end

  test "get_events captures etag from response headers" do
    skip
  end

  test "get_events captures x-poll-interval from response headers" do
    skip
  end

  # get_user

  test "get_user returns UserResponse with all fields on 200" do
    skip
  end

  test "get_user raises on non-200 response" do
    skip
  end

  # get_repo

  test "get_repo returns RepoResponse with all fields on 200" do
    skip
  end

  test "get_repo raises on non-200 response" do
    skip
  end

  # retry behavior

  test "retries on transient 5xx errors" do
    skip
  end

  test "raises RateLimitError on 403 with rate limit headers" do
    skip
  end
end
