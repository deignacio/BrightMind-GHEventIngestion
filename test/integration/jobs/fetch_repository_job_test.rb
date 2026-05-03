require_relative "../../integration_test_helper"

class FetchRepositoryJobIntegrationTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  test "fetches repository from GitHub and saves to database with all fields" do
    skip
  end

  test "is idempotent — second call does not re-fetch or overwrite existing record" do
    skip
  end

  test "retries on GitHub API rate limit error" do
    skip
  end
end
