require_relative "../../integration_test_helper"

class SavePushEventJobIntegrationTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  test "saves push event to database when actor and repository are available" do
    skip
  end

  test "retries when actor has not been persisted yet" do
    skip
  end

  test "retries when repository has not been persisted yet" do
    skip
  end

  test "is idempotent — duplicate event ids are discarded not retried" do
    skip
  end
end
