require_relative "../../unit_test_helper"

class FetchRepositoryJobTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  # cache behavior

  test "does not call GitHub API when repository already exists in the database" do
    skip
  end

  test "does not overwrite existing repository record on cache hit" do
    skip
  end

  # cache miss

  test "fetches repository from GitHub API when repository is not in the database" do
    skip
  end

  test "saves repository to the database after fetching from GitHub" do
    skip
  end

  test "saves repository with all fields from the GitHub repo response" do
    skip
  end

  # idempotency

  test "is idempotent when performed twice with the same repo_id" do
    skip
  end

  # error handling

  test "retries on GitHub API rate limit error" do
    skip
  end
end
