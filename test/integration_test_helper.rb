ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

module ActiveSupport
  class TestCase
    parallelize(workers: :number_of_processors)

    # Integration tests load fixtures from test/integration/fixtures/
    self.fixture_path = File.expand_path("../integration/fixtures", __dir__)
    fixtures :all
  end
end
