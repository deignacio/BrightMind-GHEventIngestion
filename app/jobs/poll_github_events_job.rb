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
end
