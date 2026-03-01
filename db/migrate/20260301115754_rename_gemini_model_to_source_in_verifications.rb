class RenameGeminiModelToSourceInVerifications < ActiveRecord::Migration[8.1]
  def change
    rename_column :verifications, :gemini_model, :source
    remove_column :verifications, :screenshot_id, :integer
    remove_column :verifications, :nickname_match, :boolean
    remove_column :verifications, :fraud_detected, :boolean
    remove_column :verifications, :fraud_reasons, :jsonb
    remove_column :verifications, :processing_time_ms, :integer
  end
end
