class RaceDisconnectJob < ApplicationJob
  def perform(race_id, participant_id, connection_id, round_id)
    race = Race.find_by(id: race_id)
    return unless race
    race.with_lock do
      next unless race.round_id == round_id
      participant = race.race_participants.find_by(id: participant_id, connection_id: connection_id)
      next unless participant&.disconnected_at? && !participant.finished_at? && !participant.forfeited_at?
      participant.update!(forfeited_at: Time.current)
      race.transfer_host_if_needed!
      race.finish_if_complete!
      race.broadcast_state!
    end
  end
end
