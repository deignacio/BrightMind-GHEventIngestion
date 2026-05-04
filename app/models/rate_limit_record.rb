class RateLimitRecord < ApplicationRecord
  validates :resource, presence: true, uniqueness: true
  validates :limit, :remaining, :reset, presence: true
end
