Rails.application.routes.draw do
  get "/health",      to: "health#shallow"
  get "/deep_health", to: "health#deep"
end
