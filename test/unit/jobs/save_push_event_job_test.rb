require_relative "../../unit_test_helper"

class SavePushEventJobTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  # happy path

  test "saves push event when actor and repository are already persisted" do
    skip
  end

  test "saves push event with all payload fields" do
    skip
  end

  # FK retry behavior

  test "retries when actor has not been persisted yet" do
    skip
  end

  test "retries when repository has not been persisted yet" do
    skip
  end

  # idempotency

  test "is discarded rather than retried on duplicate event id" do
    skip
  end

  test "does not create a duplicate push event when performed twice" do
    skip
  end
end
