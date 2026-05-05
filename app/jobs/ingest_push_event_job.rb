class IngestPushEventJob < ApplicationJob
  queue_as :default

  def perform(raw_event)
    actor   = raw_event["actor"]
    repo    = raw_event["repo"]
    payload = raw_event["payload"]

    Rails.logger.info("IngestPushEventJob: event=#{raw_event["id"]} actor=#{actor["login"]} repo=#{repo["name"]}")

    upsert_actor_stub(actor)
    upsert_repository_stub(repo)

    FetchActorJob.perform_later(actor_id: actor["id"], login: actor["login"])
    FetchRepositoryJob.perform_later(repo_id: repo["id"], full_name: repo["name"])
    SavePushEventJob.perform_later(
      event_id:   raw_event["id"],
      actor_id:   actor["id"],
      repo_id:    repo["id"],
      push_id:    payload["push_id"],
      ref:        payload["ref"],
      head:       payload["head"],
      before:     payload["before"],
      created_at: raw_event["created_at"]
    )

    S3_CLIENT.put_object(
      bucket: ENV.fetch("S3_EVENTS_BUCKET"),
      key: s3_key(raw_event),
      body: raw_event.to_json,
      content_type: "application/json"
    )
  end

  private

  def upsert_actor_stub(actor)
    Actor.upsert(
      { id: actor["id"], login: actor["login"], enriched: false, created_at: Time.current, updated_at: Time.current },
      unique_by: :id,
      update_only: [:updated_at]
    )
  end

  def upsert_repository_stub(repo)
    full_name = repo["name"]
    Repository.upsert(
      { id: repo["id"], name: full_name.split("/").last, full_name:, enriched: false, created_at: Time.current, updated_at: Time.current },
      unique_by: :id,
      update_only: [:updated_at]
    )
  end

  def s3_key(raw_event)
    date = raw_event["created_at"].split('T').first
    "raw_events/PushEvent/#{date}/#{raw_event["created_at"]}-#{raw_event["id"]}.json"
  end
end
