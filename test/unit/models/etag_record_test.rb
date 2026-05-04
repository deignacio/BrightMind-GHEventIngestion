require_relative "../../unit_test_helper"

class EtagRecordTest < ActiveSupport::TestCase
  test "is valid with endpoint and etag" do
    record = EtagRecord.new(
      endpoint: "/events?page=1",
      etag: "abc123"
    )
    assert record.valid?
  end

  test "is invalid without endpoint" do
    record = EtagRecord.new(
      etag: "abc123"
    )
    assert_not record.valid?
  end

  test "is invalid without etag" do
    record = EtagRecord.new(
      endpoint: "/events?page=1"
    )
    assert_not record.valid?
  end

  test "endpoint must be unique" do
    EtagRecord.create!(
      endpoint: "/events?page=1",
      etag: "abc123"
    )
    duplicate = EtagRecord.new(
      endpoint: "/events?page=1",
      etag: "xyz789"
    )
    assert_not duplicate.valid?
  end

  test "upsert updates etag value for existing endpoint" do
    EtagRecord.create!(
      endpoint: "/events?page=1",
      etag: "old-etag"
    )
    EtagRecord.upsert(
      { endpoint: "/events?page=1", etag: "new-etag" },
      unique_by: :endpoint
    )
    record = EtagRecord.find_by(endpoint: "/events?page=1")
    assert_equal "new-etag", record.etag
  end
end
