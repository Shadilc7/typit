FactoryBot.define do
  factory :race_participant do
    race
    user
    current_position { 0 }
    wpm { 0 }
    accuracy { 100 }
    finished_at { nil }
  end
end
