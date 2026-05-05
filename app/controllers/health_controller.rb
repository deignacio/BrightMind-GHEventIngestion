class HealthController < ApplicationController
  def shallow
    render json: { status: "ok" }
  end

  def deep
    ActiveRecord::Base.connection.execute("SELECT 1")

    worker_counts = SolidQueue::Process
      .where("last_heartbeat_at > ?", 1.minute.ago)
      .group(:metadata)
      .count
      .transform_keys { |meta| JSON.parse(meta.to_s).fetch("queue", "unknown") rescue "unknown" }

    s3_events  = s3_reachable?(ENV.fetch("S3_EVENTS_BUCKET", nil))
    s3_assets  = s3_reachable?(ENV.fetch("S3_ASSETS_BUCKET", nil))

    worker_ok  = worker_counts.values.sum > 0
    s3_ok      = s3_events && s3_assets
    overall    = (worker_ok && s3_ok) ? "ok" : "degraded"

    render json: {
      status:     overall,
      database:   "connected",
      s3_events:  s3_events ? "reachable" : "unreachable",
      s3_assets:  s3_assets ? "reachable" : "unreachable",
      workers:    worker_counts,
      worker_status: worker_ok ? "ok" : "no_workers"
    }, status: (overall == "ok" ? :ok : :service_unavailable)
  rescue PG::ConnectionBad, ActiveRecord::StatementInvalid, ActiveRecord::NoDatabaseError, StandardError => e
    Rails.logger.error("Deep health check failed: #{e.message}")
    render json: { status: "error", database: "unavailable", error: e.message }, status: :service_unavailable
  end

  private

  def s3_reachable?(bucket)
    return false if bucket.nil?
    S3_CLIENT.head_bucket(bucket: bucket)
    true
  rescue StandardError
    false
  end
end
