require_relative "../../integration_test_helper"

class EtagRecordIntegrationTest < ActiveSupport::TestCase

  test "persists etag with endpoint and etag value" do
    record = EtagRecord.create!(
      endpoint: "/events?page=5",
      etag: "etag-555"
    )
    reloaded = EtagRecord.find_by(endpoint: "/events?page=5")
    assert_not_nil reloaded
    assert_equal "etag-555", reloaded.etag
  end

  test "upsert updates etag value for existing endpoint" do
    EtagRecord.create!(
      endpoint: "/events?page=99",
      etag: "old-etag"
    )
    EtagRecord.upsert(
      { endpoint: "/events?page=99", etag: "new-etag" },
      unique_by: :endpoint
    )
    record = EtagRecord.find_by(endpoint: "/events?page=99")
    assert_equal "new-etag", record.etag
  end

  test "etag record enforces endpoint uniqueness" do
    EtagRecord.create!(
      endpoint: "/events?page=100",
      etag: "first"
    )
    duplicate = EtagRecord.new(
      endpoint: "/events?page=100",
      etag: "second"
    )
    assert_not duplicate.save
    assert_not_empty duplicate.errors[:endpoint]
  end
end