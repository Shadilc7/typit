class Api::V1::TypingResultsController < ApplicationController
  before_action :authenticate_user!

  def create
    attempt = current_user.typing_attempts.find(typing_result_params[:typing_attempt_id])
    attempt.with_lock do
      if attempt.finished_at?
        return render json: attempt.typing_result, status: :ok
      end

      finished_at = Time.current
      result = current_user.typing_results.build(
        typing_result_params.except(:typing_attempt_id).merge(snippet: attempt.snippet, typing_attempt: attempt)
      )
      WpmValidationService.new(result, started_at: attempt.started_at, finished_at: finished_at).validate!
      result.save!
      attempt.update!(finished_at: finished_at)
      render json: result, status: :created
    end
  rescue ActiveRecord::RecordNotFound
    render json: { error: 'Typing attempt not found' }, status: :not_found
  rescue WpmValidationService::InvalidResult, ActiveRecord::RecordInvalid => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  private

  def typing_result_params
    params.require(:typing_result).permit(:typing_attempt_id, :total_keystrokes, :correct_chars, :error_count)
  end
end
