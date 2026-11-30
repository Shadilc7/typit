class WpmValidationService
  class InvalidResult < StandardError; end
  MAX_WPM = 250

  # Timing must come from an attempt/race recorded by the server.
  def initialize(typing_result, started_at:, finished_at: Time.current)
    @typing_result = typing_result
    @started_at = started_at
    @finished_at = finished_at
  end

  def validate!
    result = @typing_result
    raise InvalidResult, 'Snippet is required' unless result.snippet
    raise InvalidResult, 'Invalid attempt timing' unless @started_at && @finished_at > @started_at

    chars = result.snippet.body.to_s.length
    [:correct_chars, :total_keystrokes, :error_count].each do |name|
      raw = result.public_send("#{name}_before_type_cast")
      raise InvalidResult, "Invalid #{name}" unless raw.is_a?(Integer) && raw.between?(0, 2_147_483_647)
    end
    unless chars.positive? && result.correct_chars == chars &&
        result.total_keystrokes >= chars && result.error_count <= result.total_keystrokes - chars
      raise InvalidResult, 'Incomplete or inconsistent typing counters'
    end

    elapsed = @finished_at - @started_at
    wpm = chars * 12.0 / elapsed
    raise InvalidResult, 'Result exceeds 250 WPM' unless wpm.finite? && wpm <= MAX_WPM

    result.time_taken_seconds = elapsed
    result.wpm = wpm.round(1)
    result.raw_wpm = (result.total_keystrokes * 12.0 / elapsed).round(1)
    result.accuracy = (chars * 100.0 / result.total_keystrokes).round(1)
    result
  end
end
