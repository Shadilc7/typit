class TypingResult < ApplicationRecord
  belongs_to :user
  belongs_to :snippet
  belongs_to :typing_attempt, optional: true
end
