FactoryBot.define do
  factory :typing_result do
    user
    snippet
    wpm { 20 }
    accuracy { 100 }
    raw_wpm { 20 }
    total_keystrokes { 100 }
    correct_chars { 100 }
    error_count { 0 }
    time_taken_seconds { 60 }
  end
end
