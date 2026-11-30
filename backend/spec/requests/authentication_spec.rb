require 'rails_helper'

RSpec.describe 'Guest authentication', type: :request do
  let(:user) { FactoryBot.create(:user) }

  it 'rejects publicly visible user IDs as bearer credentials' do
    get '/api/v1/me', headers: { 'Authorization' => "Bearer #{user.id}" }
    expect(response).to have_http_status(:unauthorized)
  end

  it 'accepts the secret guest token' do
    get '/api/v1/me', headers: { 'Authorization' => "Bearer #{user.guest_token}" }
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['id']).to eq(user.id)
  end
end
