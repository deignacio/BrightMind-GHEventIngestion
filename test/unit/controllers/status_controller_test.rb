require_relative "../../unit_test_helper"

class StatusControllerTest < ActionDispatch::IntegrationTest
  # GET /status

  test "GET /status returns 200" do
    get status_url
    assert_response :success
  end

  test "GET /status returns pipeline counts" do
    get status_url
    body = JSON.parse(response.body)
    assert body.key?("pipeline")
    %w[events_ingested_total actors_total actors_enriched_total repositories_total repositories_enriched_total].each do |key|
      assert body["pipeline"].key?(key), "expected pipeline.#{key} to be present"
    end
  end

  test "GET /status returns queue stats" do
    get status_url
    body = JSON.parse(response.body)
    assert body.key?("queue")
    %w[ready scheduled claimed failed by_queue].each do |key|
      assert body["queue"].key?(key), "expected queue.#{key} to be present"
    end
  end

  test "GET /status returns worker stats" do
    get status_url
    body = JSON.parse(response.body)
    assert body.key?("workers")
    %w[active stale processes].each do |key|
      assert body["workers"].key?(key), "expected workers.#{key} to be present"
    end
  end

  test "GET /status returns etag cache entry count" do
    get status_url
    body = JSON.parse(response.body)
    assert body.key?("etag_cache")
    assert body["etag_cache"].key?("entries")
  end

  test "GET /status returns nil github_rate_limit when no record exists" do
    get status_url
    body = JSON.parse(response.body)
    assert body.key?("github_rate_limit")
    assert_nil body["github_rate_limit"]
  end

  test "GET /status returns github_rate_limit fields when record exists" do
    RateLimitRecord.upsert(
      { resource: "core", limit: 60, remaining: 43, reset: Time.now.to_i + 300 },
      unique_by: :resource
    )

    get status_url
    body = JSON.parse(response.body)
    rl = body["github_rate_limit"]
    assert_equal "core", rl["resource"]
    assert_equal 60, rl["limit"]
    assert_equal 43, rl["remaining"]
    assert rl.key?("resets_at")
  end

  test "GET /status pipeline counts distinguish stubs from enriched records" do
    stub_actor = Actor.create!(id: 7000001, login: "statustest")
    enriched_actor = Actor.create!(
      id: 7000002, login: "statustest2", enriched: true,
      avatar_url: "https://example.com/avatar.png", followers: 1, following: 0
    )
    stub_repo = Repository.create!(id: 7000001, name: "status-repo", full_name: "statustest/status-repo")
    PushEvent.create!(
      id: "70000000001", actor_id: stub_actor.id, repository_id: stub_repo.id,
      push_id: 70000000001, ref: "refs/heads/main",
      head: "a" * 40, before: "b" * 40
    )

    get status_url
    body = JSON.parse(response.body)
    assert body["pipeline"]["events_ingested_total"] >= 1
    assert body["pipeline"]["actors_total"] >= 2
    assert body["pipeline"]["actors_enriched_total"] >= 1
    assert_operator body["pipeline"]["actors_enriched_total"], :<, body["pipeline"]["actors_total"]
    assert body["pipeline"]["repositories_total"] >= 1
    assert_equal 0, body["pipeline"]["repositories_enriched_total"]
  end

  # GET /status/failures

  test "GET /status/failures returns 200" do
    get status_failures_url
    assert_response :success
  end

  test "GET /status/failures returns total and jobs array" do
    get status_failures_url
    body = JSON.parse(response.body)
    assert body.key?("total")
    assert body.key?("jobs")
    assert_kind_of Integer, body["total"]
    assert_kind_of Array, body["jobs"]
  end

  test "GET /status/failures total reflects failed execution count" do
    get status_failures_url
    body = JSON.parse(response.body)
    assert_equal SolidQueue::FailedExecution.count, body["total"]
  end
end
