require_relative "../../unit_test_helper"

class HealthControllerTest < ActionDispatch::IntegrationTest
  test "GET /health returns 200" do
    get health_url
    assert_response :success
    assert_equal({ "status" => "ok" }, JSON.parse(response.body))
  end

  test "GET /deep_health returns 200 when DB is connected" do
    get deep_health_url
    assert_response :success
    assert_equal "ok", JSON.parse(response.body)["status"]
    assert_equal "connected", JSON.parse(response.body)["database"]
  end
end
