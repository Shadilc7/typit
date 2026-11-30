FactoryBot.define do
  factory :race do
    association :host, factory: :user
    snippet
    status { 'waiting' }
  end
end
