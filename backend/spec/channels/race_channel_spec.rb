require 'rails_helper'

RSpec.describe RaceChannel, type: :channel do
  include ActiveSupport::Testing::TimeHelpers
  include ActiveJob::TestHelper
  let(:user) { FactoryBot.create(:user) }
  let(:race) { FactoryBot.create(:race, host: user) }
  let!(:participant) { FactoryBot.create(:race_participant, race: race, user: user) }
  let(:counters) { { round_id: race.round_id, correct_chars: 100, total_keystrokes: 100, error_count: 0 } }
  before { stub_connection current_user: user }

  it 'rejects a new participant subscribing to an active race' do
    race.update!(status: 'in_progress', started_at: 20.seconds.ago)
    stub_connection current_user: FactoryBot.create(:user)
    subscribe room_code: race.room_code
    expect(subscription).to be_rejected
    expect(race.race_participants.count).to eq(1)
  end

  it 'sends the full race state on subscription' do
    subscribe room_code: race.room_code
    state = transmissions.last.deep_stringify_keys
    expect(state['action']).to eq('race_state')
    expect(state['race']['round_id']).to eq(race.round_id)

    perform :sync_state, sent_at: 123
    expect(transmissions.last.deep_stringify_keys).to include('action' => 'race_state', 'sent_at' => 123)
  end

  it 'does not allow finishes while waiting, before the start, or for an old round' do
    subscribe room_code: race.room_code
    perform :finish_race, counters
    expect(participant.reload.finished_at).to be_nil
    race.update!(status: 'countdown', started_at: 5.seconds.from_now)
    perform :finish_race, counters
    expect(participant.reload.finished_at).to be_nil
    race.update!(started_at: 20.seconds.ago)
    perform :finish_race, counters.merge(round_id: SecureRandom.uuid)
    expect(participant.reload.finished_at).to be_nil
  end

  it 'validates completion and does not overwrite a finished placement' do
    race.update!(status: 'in_progress', started_at: 20.seconds.ago)
    subscribe room_code: race.room_code
    perform :finish_race, counters.merge(correct_chars: 0)
    expect(participant.reload.finished_at).to be_nil
    expect(transmissions.last.deep_stringify_keys).to include('action' => 'race_error')
    perform :finish_race, counters
    finished_at = participant.reload.finished_at
    expect(finished_at).to be_present
    expect(race.reload.status).to eq('finished')
    travel 5.seconds do
      perform :finish_race, counters
      expect(participant.reload.finished_at).to eq(finished_at)
    end
  end

  it 'recomputes progress and drops excess updates' do
    allow(Process).to receive(:clock_gettime).and_call_original
    allow(Process).to receive(:clock_gettime).with(Process::CLOCK_MONOTONIC).and_return(100.0)
    race.update!(status: 'in_progress', started_at: 20.seconds.ago)
    subscribe room_code: race.room_code
    perform :update_progress, counters.merge(current_position: 20, wpm: 99999)
    expect(participant.reload.wpm).to be_within(0.1).of(12)
    perform :update_progress, counters.merge(current_position: 99)
    expect(participant.reload.current_position).to eq(20)
  end

  it 'transfers host control when the waiting host disconnects' do
    replacement = FactoryBot.create(:race_participant, race: race, connection_id: SecureRandom.uuid)
    subscribe room_code: race.room_code
    unsubscribe
    expect(race.reload.host_id).to eq(replacement.user_id)
    expect(race.race_participants.exists?(id: participant.id)).to be(false)
  end

  it 'forfeits disconnected unfinished participants after the grace period' do
    race.update!(status: 'in_progress', started_at: 20.seconds.ago)
    subscribe room_code: race.room_code
    unsubscribe
    participant.reload
    RaceDisconnectJob.perform_now(race.id, participant.id, participant.connection_id, race.round_id)
    expect(participant.reload.forfeited_at).to be_present
    expect(race.reload.status).to eq('finished')
  end

  it 'ignores a disconnect job after the player has reconnected' do
    participant.update!(connection_id: 'old', disconnected_at: Time.current)
    participant.update!(connection_id: 'new', disconnected_at: nil)
    RaceDisconnectJob.perform_now(race.id, participant.id, 'old', race.round_id)
    expect(participant.reload.forfeited_at).to be_nil
  end

  it 'changes the round ID even when a rematch uses the same snippet' do
    race.update!(status: 'finished')
    subscribe room_code: race.room_code
    old_round = race.round_id
    perform :rematch
    expect(race.reload.round_id).not_to eq(old_round)
    expect(race.status).to eq('countdown')
    expect(enqueued_jobs.last[:job]).to eq(RaceStartJob)
  end
  it 'enforces the reconnect deadline even when scheduled work is delayed' do
    race.update!(status: 'in_progress', started_at: 60.seconds.ago)
    participant.update!(connection_id: 'old', disconnected_at: 20.seconds.ago)
    subscribe room_code: race.room_code
    expect(subscription).to be_rejected
    expect(participant.reload.forfeited_at).to be_present
  end

  it 'does not let a stale countdown job start another round' do
    race.update!(status: 'countdown', started_at: 1.second.ago)
    RaceStartJob.perform_now(race.id, SecureRandom.uuid)
    expect(race.reload.status).to eq('countdown')
    RaceStartJob.perform_now(race.id, race.round_id)
    expect(race.reload.status).to eq('in_progress')
  end

  it 'does not expose subscription lifecycle callbacks as client actions' do
    expect(described_class.action_methods).not_to include('subscribed', 'unsubscribed')
  end

end
