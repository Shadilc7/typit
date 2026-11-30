require 'rails_helper'

RSpec.describe ApplicationCable::Connection, type: :channel do
  let(:user) { FactoryBot.create(:user) }

  it 'rejects a user ID used as a socket token' do
    expect { connect '/cable', params: { token: user.id } }.to have_rejected_connection
  end

  it 'accepts a guest token' do
    connect '/cable', params: { token: user.guest_token }
    expect(connection.current_user).to eq(user)
  end
end
