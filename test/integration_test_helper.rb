ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require "mocha/minitest"

INTEGRATION_FIXTURE_PATH = File.expand_path("integration/fixtures", __dir__)

def build_test_client(stubs:)
  connection = Faraday.new(url: GithubApiClient::BASE_URL) do |f|
    f.response :json
    f.adapter :test, stubs
  end
  client = GithubApiClient.allocate
  client.send(:initialize, connection: connection)
  client
end

def stub_github_client(stubs:)
  GithubApiClient.stubs(:new).returns(build_test_client(stubs: stubs))
end

def github_rate_limit_headers
  { "content-type" => "application/json",
    "x-ratelimit-resource" => "core", "x-ratelimit-limit" => "60",
    "x-ratelimit-remaining" => "55", "x-ratelimit-reset" => "1777442817" }
end

def poll_headers(etag:)
  github_rate_limit_headers.merge("etag" => etag, "x-poll-interval" => "60")
end
