require_relative "../../unit_test_helper"

class HealthControllerTest < ActionDispatch::IntegrationTest
  test "GET /health returns 200" do
    get health_url
    assert_response :success
    assert_equal({ "status" => "ok" }, JSON.parse(response.body))
  end

  test "GET /deep_health returns database connected when DB is connected" do
    get deep_health_url
    body = JSON.parse(response.body)
    assert_equal "connected", body["database"]
    assert_includes %w[ok degraded], body["status"]
    assert body.key?("workers")
    assert body.key?("worker_status")
    assert body.key?("s3_events")
    assert body.key?("s3_assets")
  end
end
