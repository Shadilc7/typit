FactoryBot.define do
  factory :user do
    sequence(:username) { |n| "Player_#{n}" }
    is_guest { true }
  end
end
