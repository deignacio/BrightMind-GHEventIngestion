class HealthController < ApplicationController
  def shallow
    render json: { status: "ok" }
  end

  def deep
    ActiveRecord::Base.connection.execute("SELECT 1")
    render json: { status: "ok", database: "connected" }
  rescue PG::ConnectionBad, ActiveRecord::StatementInvalid, ActiveRecord::NoDatabaseError, StandardError => e
    Rails.logger.error("Deep health check failed: #{e.message}")
    render json: { status: "error", database: "unavailable", error: e.message }, status: :service_unavailable
  end
end
