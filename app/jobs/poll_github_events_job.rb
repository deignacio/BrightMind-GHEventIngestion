class PollGithubEventsJob < ApplicationJob
  queue_as :default

  retry_on GithubApiClient::RateLimitError, wait: :polynomially_longer, attempts: 10
  retry_on StandardError, wait: :polynomially_longer, attempts: 5

  PAGES = 3

  def perform
    PAGES.times do |i|
      response = client.get_events(page: i + 1)
      next if response == :not_modified

      response.events.each do |event|
        IngestPushEventJob.perform_later(event)
      end
    end
  end

  private

  def client
    @client ||= GithubApiClient.new
  end
end
