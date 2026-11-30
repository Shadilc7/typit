require 'rails_helper'

RSpec.describe 'Typing results', type: :request do
  include ActiveSupport::Testing::TimeHelpers
  let(:user) { FactoryBot.create(:user) }
  let(:snippet) { FactoryBot.create(:snippet) }
  let(:headers) { { 'Authorization' => "Bearer #{user.guest_token}" } }
  let(:attempt) { TypingAttempt.create!(user: user, snippet: snippet, started_at: 60.seconds.ago) }
  let(:payload) { { typing_result: { typing_attempt_id: attempt.id, correct_chars: 100, total_keystrokes: 100, error_count: 0, time_taken_seconds: 0.1 } } }

  it 'saves a server-timed result and makes retries idempotent' do
    freeze_time do
      post '/api/v1/typing_results', params: payload, headers: headers, as: :json
      expect(response).to have_http_status(:created)
      expect(response.parsed_body['wpm']).to eq(20)
      id = response.parsed_body['id']
      post '/api/v1/typing_results', params: payload, headers: headers, as: :json
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['id']).to eq(id)
      expect(user.typing_results.count).to eq(1)
    end
  end

  it "does not permit submitting another player's attempt" do
    attempt.update!(user: FactoryBot.create(:user))
    post '/api/v1/typing_results', params: payload, headers: headers, as: :json
    expect(response).to have_http_status(:not_found)
  end

  it 'returns an error for missing counters instead of crashing' do
    post '/api/v1/typing_results', params: { typing_result: { typing_attempt_id: attempt.id } }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(attempt.reload.finished_at).to be_nil
  end
end
