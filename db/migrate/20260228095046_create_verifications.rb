class CreateVerifications < ActiveRecord::Migration[8.1]
  def change
    create_table :verifications do |t|
      t.references :screenshot, null: false, foreign_key: true, index: false
      t.references :match, null: false, foreign_key: true
      t.string :status, null: false, default: "pending"
      t.string :winner_detected
      t.references :winner_user, foreign_key: { to_table: :users }
      t.decimal :confidence_score, precision: 5, scale: 2
      t.boolean :nickname_match
      t.boolean :fraud_detected, default: false
      t.json :fraud_reasons
      t.text :raw_ai_response
      t.integer :processing_time_ms
      t.string :gemini_model
      t.string :error_message
      t.datetime :verified_at

      t.timestamps
    end

    add_index :verifications, :screenshot_id, unique: true
  end
end
