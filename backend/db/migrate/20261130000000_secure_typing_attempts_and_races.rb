class SecureTypingAttemptsAndRaces < ActiveRecord::Migration[8.0]
  def change
    create_table :typing_attempts, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :user, null: false, type: :uuid, foreign_key: true
      t.references :snippet, null: false, type: :uuid, foreign_key: true
      t.datetime :started_at, null: false
      t.datetime :finished_at
      t.timestamps
    end
    add_reference :typing_results, :typing_attempt, type: :uuid, foreign_key: true, index: { unique: true }
    add_column :races, :round_id, :uuid, null: false, default: -> { "gen_random_uuid()" }
    add_column :race_participants, :connection_id, :string
    add_column :race_participants, :disconnected_at, :datetime
    add_column :race_participants, :forfeited_at, :datetime
    add_column :race_participants, :last_progress_at, :datetime
    remove_index :races, :room_code
    add_index :races, :room_code, unique: true
    add_index :race_participants, [:race_id, :user_id], unique: true
  end
end
