# frozen_string_literal: true

class Oracle::PayloadBuilder
  def initialize(match:, action:)
    @match = match
    @action = action
  end

  def call
    {
      match_id: @match.contract_match_id || @match.id.to_s,
      winner_address: @match.winner&.starknet_address,
      wager_amount: @match.wager_amount_wei,
      commission_rate: @match.commission_rate.to_s,
      action: @action.to_s,
      timestamp: Time.current.to_i
    }
  end
end
