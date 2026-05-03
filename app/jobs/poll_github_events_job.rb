class PollGithubEventsJob < ApplicationJob
  queue_as :default

  PAGES = 3

  def perform
    raise NotImplementedError
  end

  private

  def client
    @client ||= GithubApiClient.new
  end

  def current_etag(endpoint)
    raise NotImplementedError
  end

  def save_etag(endpoint, etag)
    raise NotImplementedError
  end
end
