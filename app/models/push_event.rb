class PushEvent < ApplicationRecord
  self.primary_key = "id"

  belongs_to :actor
  belongs_to :repository

  validates :id, presence: true
  validates :push_id, presence: true
  validates :ref, presence: true
  validates :head, presence: true
  validates :before, presence: true
end
