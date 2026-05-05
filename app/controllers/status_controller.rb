class StatusController < ApplicationController
  def index
    render json: {
      pipeline:       pipeline_stats,
      queue:          queue_stats,
      workers:        worker_stats,
      github_rate_limit: rate_limit_stats,
      etag_cache:     { entries: EtagRecord.count },
      recurring_jobs: recurring_job_stats
    }
  end

  def failures
    jobs = SolidQueue::FailedExecution
      .includes(:job)
      .order(created_at: :desc)
      .limit(50)

    render json: {
      total: SolidQueue::FailedExecution.count,
      jobs: jobs.map { |fe| serialize_failure(fe) }
    }
  end

  private

  def pipeline_stats
    {
      events_ingested_total:        PushEvent.count,
      actors_total:                 Actor.count,
      actors_enriched_total:        Actor.where(enriched: true).count,
      repositories_total:           Repository.count,
      repositories_enriched_total:  Repository.where(enriched: true).count
    }
  end

  def queue_stats
    ready_by_queue = SolidQueue::ReadyExecution
      .joins(:job)
      .group("solid_queue_jobs.queue_name")
      .count

    {
      ready:     SolidQueue::ReadyExecution.count,
      scheduled: SolidQueue::ScheduledExecution.count,
      claimed:   SolidQueue::ClaimedExecution.count,
      failed:    SolidQueue::FailedExecution.count,
      by_queue:  ready_by_queue
    }
  end

  def worker_stats
    cutoff = 1.minute.ago
    active  = SolidQueue::Process.where("last_heartbeat_at > ?", cutoff)
    stale   = SolidQueue::Process.where("last_heartbeat_at <= ?", cutoff)

    {
      active:    active.count,
      stale:     stale.count,
      processes: active.map { |p| serialize_process(p) }
    }
  end

  def rate_limit_stats
    record = RateLimitRecord.find_by(resource: "core")
    return nil unless record

    {
      resource:   record.resource,
      limit:      record.limit,
      remaining:  record.remaining,
      resets_at:  Time.at(record.reset).utc.iso8601
    }
  end

  def recurring_job_stats
    SolidQueue::RecurringExecution
      .joins(:task)
      .select("solid_queue_recurring_tasks.key, solid_queue_recurring_tasks.schedule, MAX(solid_queue_recurring_executions.run_at) AS last_run_at")
      .group("solid_queue_recurring_tasks.key, solid_queue_recurring_tasks.schedule")
      .map do |row|
        { name: row.key, schedule: row.schedule, last_run_at: row.last_run_at&.utc&.iso8601 }
      end
  rescue StandardError
    []
  end

  def serialize_process(process)
    {
      hostname:          process.hostname,
      pid:               process.pid,
      last_heartbeat_at: process.last_heartbeat_at&.utc&.iso8601
    }
  end

  def serialize_failure(failed_execution)
    job = failed_execution.job
    {
      id:         failed_execution.id,
      job_class:  job.class_name,
      queue:      job.queue_name,
      arguments:  job.arguments,
      failed_at:  failed_execution.created_at.utc.iso8601,
      error:      failed_execution.error&.lines&.first&.strip,
      executions: job.executions
    }
  end
end
