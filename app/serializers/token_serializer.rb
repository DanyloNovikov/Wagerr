# frozen_string_literal: true

class TokenSerializer < BaseSerializer
  def as_json
    {
      id: @record.id,
      code: @record.code,
      symbol: @record.symbol,
      decimals: @record.decimals,
      logo_url: @record.logo_url,
      contract_address: @record.contract_address
    }
  end

  # Minimal version for validate endpoint (pre-deposit)
  def compact
    {
      code: @record.code,
      symbol: @record.symbol,
      decimals: @record.decimals,
      contract_address: @record.contract_address
    }
  end
end
