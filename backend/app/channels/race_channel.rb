class RaceChannel < ApplicationCable::Channel
  PROGRESS_INTERVAL = 0.15
  DISCONNECT_GRACE = 15.seconds

  def subscribed
    @race = Race.find_by(room_code: params[:room_code].to_s.upcase)
    return reject unless @race

    accepted = false
    @race.with_lock do
      participant = @race.race_participants.find_by(user: current_user)
      # Only waiting rooms admit new players. Existing players may reconnect.
      if @race.status == 'waiting'
        participant ||= @race.race_participants.create!(user: current_user)
      end
      if participant&.disconnected_at && !participant.finished_at? &&
          participant.disconnected_at <= Time.current - DISCONNECT_GRACE
        participant.update!(forfeited_at: Time.current)
        @race.finish_if_complete!
        @race.broadcast_state!
      end
      next unless participant && !participant.forfeited_at?

      @connection_id = SecureRandom.uuid
      participant.update!(connection_id: @connection_id, disconnected_at: nil)
      @race.transfer_host_if_needed!
      accepted = true
    end
    return reject unless accepted

    stream_from "race_#{@race.room_code}"
    @race.with_lock do
      transmit({ action: 'race_state', race: @race.state_payload })
      @race.broadcast_state!
    end
  end

  def sync_state(data)
    return unless @connection_id
    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    return if @last_state_sync && now - @last_state_sync < 1
    @last_state_sync = now
    @race.with_lock do
      transmit({ action: 'race_state', race: @race.state_payload, sent_at: data['sent_at'] })
    end
  end

  def unsubscribed
    return unless @race && @connection_id
    @race.with_lock do
      participant = @race.race_participants.find_by(user: current_user, connection_id: @connection_id)
      next unless participant

      if @race.status == 'waiting'
        participant.destroy!
        @race.update!(status: 'finished') unless @race.race_participants.exists?
      else
        participant.update!(disconnected_at: Time.current)
        unless participant.finished_at? || participant.forfeited_at?
          RaceDisconnectJob.set(wait: DISCONNECT_GRACE).perform_later(@race.id, participant.id, @connection_id, @race.round_id)
        end
      end
      @race.transfer_host_if_needed!
      @race.broadcast_state!
    end
  end

  def start_race
    start_round(rematch: false)
  end

  def rematch
    start_round(rematch: true)
  end

  def update_progress(data)
    # Reject excess messages before acquiring a database connection/row lock.
    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    return if @last_progress && now - @last_progress < PROGRESS_INTERVAL
    @last_progress = now
    return unless @connection_id

    @race.with_lock do
      next unless active_round?(data)
      participant = current_participant
      next unless participant && !participant.finished_at? && !participant.forfeited_at?
      next if participant.last_progress_at && Time.current - participant.last_progress_at < PROGRESS_INTERVAL

      position, total, errors = data.values_at('current_position', 'total_keystrokes', 'error_count')
      next unless [position, total, errors].all? { |v| v.is_a?(Integer) && v >= 0 }
      elapsed = Time.current - @race.started_at
      next unless position <= @race.snippet.char_count && total >= position && errors <= total - position
      wpm = position * 12.0 / elapsed
      next unless wpm.finite? && wpm <= WpmValidationService::MAX_WPM

      participant.update!(current_position: position, wpm: wpm.round(1),
        accuracy: total.positive? ? (position * 100.0 / total).round(1) : 100,
        last_progress_at: Time.current)
      ActionCable.server.broadcast("race_#{@race.room_code}", {
        action: 'progress_updated', round_id: @race.round_id, user_id: current_user.id,
        current_position: position, wpm: participant.wpm, accuracy: participant.accuracy
      })
    end
  end

  def finish_race(data)
    return unless @connection_id
    @race.with_lock do
      next unless active_round?(data)
      participant = current_participant
      next unless participant && !participant.finished_at? && !participant.forfeited_at?

      finished_at = Time.current
      result = TypingResult.new(snippet: @race.snippet, user: current_user,
        total_keystrokes: data['total_keystrokes'], correct_chars: data['correct_chars'], error_count: data['error_count'])
      WpmValidationService.new(result, started_at: @race.started_at, finished_at: finished_at).validate!
      participant.update!(current_position: @race.snippet.char_count, wpm: result.wpm,
        accuracy: result.accuracy, finished_at: finished_at)
      @race.finish_if_complete!
      @race.broadcast_state!
    end
  rescue WpmValidationService::InvalidResult => e
    transmit({ action: 'race_error', error: e.message })
  end

  protected :subscribed, :unsubscribed

  private

  def current_participant
    @race.race_participants.find_by(user: current_user, connection_id: @connection_id, disconnected_at: nil)
  end

  def active_round?(data)
    data['round_id'] == @race.round_id && %w[countdown in_progress].include?(@race.status) &&
      @race.started_at && Time.current > @race.started_at
  end

  def start_round(rematch:)
    return unless @connection_id
    @race.with_lock do
      next unless @race.host_id == current_user.id && current_participant
      next unless @race.status == (rematch ? 'finished' : 'waiting')

      # Disconnected/forfeited players do not block the next round.
      @race.race_participants.where(connection_id: nil).destroy_all
      @race.race_participants.where.not(disconnected_at: nil).destroy_all
      @race.race_participants.where.not(forfeited_at: nil).destroy_all
      next unless @race.race_participants.exists?

      snippet = rematch ? (Snippet.order('RANDOM()').first || @race.snippet) : @race.snippet
      @race.update!(snippet: snippet, status: 'countdown', started_at: Time.current + 5.seconds, round_id: SecureRandom.uuid)
      @race.race_participants.update_all(current_position: 0, wpm: 0, accuracy: nil, finished_at: nil, last_progress_at: nil)
      RaceStartJob.set(wait_until: @race.started_at).perform_later(@race.id, @race.round_id)
      @race.broadcast_state!
    end
  end
end
