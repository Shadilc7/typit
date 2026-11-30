class Api::V1::RacesController < ApplicationController
  before_action :authenticate_user!
  before_action :set_race, only: [:show, :join]

  def create
    # Find a random snippet for the race, optionally filtering by difficulty and language
    difficulty = params[:difficulty].presence
    language = params[:language].presence
    snippets = Snippet.all
    snippets = snippets.where(difficulty: difficulty) if difficulty
    snippets = snippets.where(language: language.downcase) if language

    snippet = snippets.order("RANDOM()").first || Snippet.order("RANDOM()").first
    
    race = Race.new(
      snippet: snippet,
      host: current_user,
      status: 'waiting'
    )

    Race.transaction do
      race.save!
      race.race_participants.create!(user: current_user)
    end
    render json: render_race(race), status: :created
  rescue ActiveRecord::RecordInvalid => e
    render json: { errors: e.record.errors.full_messages }, status: :unprocessable_entity
  rescue ActiveRecord::RecordNotUnique
    render json: { error: 'Room code collision, please retry' }, status: :conflict
  end

  def show
    render json: render_race(@race)
  end

  def join
    @race.with_lock do
      participant = @race.race_participants.find_by(user: current_user)
      unless participant && !participant.forfeited_at?
        unless @race.status == 'waiting'
          return render json: { error: 'Race has already started or finished' }, status: :unprocessable_entity
        end
        @race.race_participants.create!(user: current_user)
      end
      render json: render_race(@race)
    end
  end

  private

  def set_race
    @race = Race.find_by!(room_code: params[:room_code].upcase)
  rescue ActiveRecord::RecordNotFound
    render json: { error: 'Race not found' }, status: :not_found
  end

  def render_race(race)
    race.state_payload
  end
end
