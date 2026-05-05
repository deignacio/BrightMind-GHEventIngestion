Rails.application.routes.draw do
  get "/health",      to: "health#shallow"
  get "/deep_health", to: "health#deep"

  get "/status",          to: "status#index"
  get "/status/failures", to: "status#failures"
end
