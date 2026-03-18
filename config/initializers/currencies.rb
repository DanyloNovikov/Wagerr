# frozen_string_literal: true

STARKNET_NETWORK = Rails.application.credentials.dig(:starknet, :network) || "sepolia"

# Legacy compatibility — these constants now delegate to the Token model.
# Use Token.available in new code instead.
SUPPORTED_CURRENCIES = ActiveSupport::OrderedOptions.new
ACTIVE_CURRENCIES = ActiveSupport::OrderedOptions.new

Rails.application.config.after_initialize do
  if ActiveRecord::Base.connection.table_exists?(:tokens)
    Token.all.each do |t|
      SUPPORTED_CURRENCIES[t.code] = t.to_currency_hash
    end
    Token.available.each do |t|
      ACTIVE_CURRENCIES[t.code] = t.to_currency_hash
    end
  end
rescue ActiveRecord::NoDatabaseError, ActiveRecord::StatementInvalid, ActiveRecord::ConnectionNotEstablished, PG::ConnectionBad
  # DB not ready yet (migrations pending, docker build, etc.)
end
