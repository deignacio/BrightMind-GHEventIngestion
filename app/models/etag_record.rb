class EtagRecord < ApplicationRecord
  validates :endpoint, presence: true, uniqueness: true
  validates :etag, presence: true
end
