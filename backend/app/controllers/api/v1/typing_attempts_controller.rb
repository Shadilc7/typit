class Api::V1::TypingAttemptsController < ApplicationController
  before_action :authenticate_user!

  def create
    snippet = Snippet.find(params[:snippet_id])
    attempt = TypingAttempt.create!(user: current_user, snippet: snippet, started_at: Time.current)
    render json: { id: attempt.id }, status: :created
  rescue ActiveRecord::RecordNotFound
    render json: { error: 'Snippet not found' }, status: :not_found
  end
end
