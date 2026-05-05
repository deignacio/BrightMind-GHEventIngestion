class PollGithubEventsJob < ApplicationJob
  queue_as :default

  retry_on GithubApiClient::RateLimitError, wait: :polynomially_longer, attempts: 10
  retry_on StandardError, wait: :polynomially_longer, attempts: 5

  PAGES = 3

  def perform
    PAGES.times do |i|
      page = i + 1
      response = client.get_events(page: page)

      if response == :not_modified
        Rails.logger.info("PollGithubEventsJob: page #{page} — 304 Not Modified (ETag matched, no new events)")
        next
      end

      Rails.logger.info("PollGithubEventsJob: page #{page} — #{response.events.size} PushEvent(s), poll_interval=#{response.poll_interval}s")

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
