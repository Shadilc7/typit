class RaceStartJob < ApplicationJob
  def perform(race_id, round_id)
    race = Race.find_by(id: race_id)
    return unless race
    race.with_lock do
      if race.round_id == round_id && race.status == 'countdown' && race.started_at <= Time.current
        race.update!(status: 'in_progress')
        race.broadcast_state!
      end
    end
  end
end
