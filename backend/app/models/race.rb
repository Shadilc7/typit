class Race < ApplicationRecord
  belongs_to :snippet
  belongs_to :host, class_name: 'User'
  has_many :race_participants, dependent: :destroy
  has_many :users, through: :race_participants

  validates :room_code, presence: true, uniqueness: true
  validates :status, inclusion: { in: %w[waiting countdown in_progress finished] }
  before_validation :generate_room_code, on: :create

  def state_payload
    {
      room_code: room_code, round_id: round_id, status: status,
      started_at: started_at&.iso8601(6), server_time: Time.current.iso8601(6),
      snippet: snippet.as_json(only: [:id, :title, :language, :difficulty, :body, :char_count]),
      host: { id: host.id, username: host.username },
      players: race_participants.includes(:user).order(:created_at, :id).map do |p|
        {
          id: p.id, user_id: p.user_id, username: p.user.username,
          is_host: p.user_id == host_id, current_position: p.current_position,
          wpm: p.wpm || 0, accuracy: p.accuracy,
          finished_at: p.finished_at&.iso8601(6),
          left: p.disconnected_at.present? || p.forfeited_at.present?,
          forfeited: p.forfeited_at.present?
        }
      end
    }
  end

  def broadcast_state!
    ActionCable.server.broadcast("race_#{room_code}", { action: 'race_state', race: state_payload })
  end

  # Call under the race lock to serialize joins, finishes, and disconnects.
  def finish_if_complete!
    if %w[countdown in_progress].include?(status) &&
        !race_participants.where(finished_at: nil, forfeited_at: nil).exists?
      update!(status: 'finished')
    end
  end

  def transfer_host_if_needed!
    replacement = race_participants.where(disconnected_at: nil, forfeited_at: nil).where.not(connection_id: nil).order(:created_at, :id).first
    update!(host_id: replacement.user_id) if replacement && !race_participants.exists?(user_id: host_id, disconnected_at: nil, forfeited_at: nil)
  end

  private

  def generate_room_code
    self.room_code ||= loop do
      code = SecureRandom.alphanumeric(6).upcase
      break code unless Race.exists?(room_code: code)
    end
  end
end
