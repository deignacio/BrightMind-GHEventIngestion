class Repository < ApplicationRecord
  self.primary_key = "id"

  has_many :push_events

  validates :id, presence: true
  validates :full_name, presence: true
  validates :name, presence: true
  validates :forks_count, presence: true, if: :enriched?
  validates :watchers_count, presence: true, if: :enriched?
  validates :stargazers_count, presence: true, if: :enriched?
end
