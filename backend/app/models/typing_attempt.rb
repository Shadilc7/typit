class TypingAttempt < ApplicationRecord
  belongs_to :user
  belongs_to :snippet
  has_one :typing_result

  validates :started_at, presence: true
end
