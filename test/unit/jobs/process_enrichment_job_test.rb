require_relative "../../unit_test_helper"

class ProcessEnrichmentJobTest < ActiveSupport::TestCase
  setup do
    Actor.where(enriched: false).update_all(enriched: true)
    Repository.where(enriched: false).update_all(enriched: true)
  end

  test "enriches one actor when limit is 1 and actors are available" do
    actor = Actor.create!(id: 99991, login: "testuser")
    FetchActorJob.expects(:perform_now).with(actor_id: actor.id, login: actor.login).once
    FetchRepositoryJob.expects(:perform_now).never

    ProcessEnrichmentJob.perform_now(limit: 1)
  end

  test "enriches one repo when limit is 1 and no unenriched actors remain" do
    repo = Repository.create!(id: 99991, name: "test-repo", full_name: "testuser/test-repo")
    FetchActorJob.expects(:perform_now).never
    FetchRepositoryJob.expects(:perform_now).with(repo_id: repo.id, full_name: repo.full_name).once

    ProcessEnrichmentJob.perform_now(limit: 1)
  end

  test "enriches actors before repos up to the total limit" do
    actor = Actor.create!(id: 99991, login: "testuser")
    repo  = Repository.create!(id: 99991, name: "test-repo", full_name: "testuser/test-repo")
    FetchActorJob.expects(:perform_now).with(actor_id: actor.id, login: actor.login).once
    FetchRepositoryJob.expects(:perform_now).never

    ProcessEnrichmentJob.perform_now(limit: 1)
  end

  test "spills remaining budget into repos after exhausting actors" do
    actor = Actor.create!(id: 99991, login: "testuser")
    repo  = Repository.create!(id: 99991, name: "test-repo", full_name: "testuser/test-repo")
    FetchActorJob.expects(:perform_now).once
    FetchRepositoryJob.expects(:perform_now).once

    ProcessEnrichmentJob.perform_now(limit: 2)
  end

  test "does nothing when all records are already enriched" do
    FetchActorJob.expects(:perform_now).never
    FetchRepositoryJob.expects(:perform_now).never

    ProcessEnrichmentJob.perform_now(limit: 5)
  end

  test "processes up to limit actors when more are available" do
    Actor.create!(id: 99991, login: "user1")
    Actor.create!(id: 99992, login: "user2")
    Actor.create!(id: 99993, login: "user3")
    FetchActorJob.expects(:perform_now).twice

    ProcessEnrichmentJob.perform_now(limit: 2)
  end
end
