class ProcessEnrichmentJob < ApplicationJob
  queue_as :enrichment

  # Process up to +limit+ unenriched actors and repositories synchronously.
  # Defaults to 1 if no limit is provided.
  #
  # Example:
  #   ProcessEnrichmentJob.perform_now(limit: 5)
  def perform(limit: 1)
    actors_processed = process_actors(limit)
    repos_processed = process_repositories(limit)

    Rails.logger.info("ProcessEnrichmentJob complete — actors: #{actors_processed}, repositories: #{repos_processed}")
  end

  private

  def process_actors(limit)
    actors = Actor.where(enriched: false).limit(limit)

    actors.find_each do |actor|
      FetchActorJob.perform_now(actor_id: actor.id, login: actor.login)
    end

    actors.size
  end

  def process_repositories(limit)
    repos = Repository.where(enriched: false).limit(limit)

    repos.find_each do |repo|
      FetchRepositoryJob.perform_now(repo_id: repo.id, full_name: repo.full_name)
    end

    repos.size
  end
end
