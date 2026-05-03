class Actor < ApplicationRecord
  self.primary_key = "id"

  has_many :push_events

  validates :id, presence: true
  validates :login, presence: true
  validates :avatar_url, presence: true
  validates :followers, presence: true
  validates :following, presence: true
end
