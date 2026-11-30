FactoryBot.define do
  factory :snippet do
    title { 'Test snippet' }
    language { 'ruby' }
    difficulty { 1 }
    body { 'a' * 100 }
  end
end
