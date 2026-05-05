class ProcessEnrichmentJob < ApplicationJob
  queue_as :enrichment

  # Enrich up to +limit+ unenriched stubs in total, actors before repositories.
  #
  # Examples:
  #   ProcessEnrichmentJob.perform_now            # enrich 1 item
  #   ProcessEnrichmentJob.perform_now(limit: 10) # enrich up to 10 items total
  def perform(limit: 1)
    actors_processed = process_actors(limit)
    repos_processed  = process_repositories(limit - actors_processed)

    Rails.logger.info("ProcessEnrichmentJob complete — actors: #{actors_processed}, repositories: #{repos_processed}")
  end

  private

  def process_actors(limit)
    return 0 if limit <= 0

    actors = Actor.where(enriched: false).order(:id).limit(limit)
    actors.find_each { |actor| FetchActorJob.perform_now(actor_id: actor.id, login: actor.login) }
    actors.size
  end

  def process_repositories(limit)
    return 0 if limit <= 0

    repos = Repository.where(enriched: false).order(:id).limit(limit)
    repos.find_each { |repo| FetchRepositoryJob.perform_now(repo_id: repo.id, full_name: repo.full_name) }
    repos.size
  end
end
