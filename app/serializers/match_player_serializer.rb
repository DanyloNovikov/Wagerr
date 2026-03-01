# frozen_string_literal: true

class MatchPlayerSerializer < BaseSerializer
  def as_json
    {
      role: @record.role,
      in_game_name: @record.in_game_name,
      result: @record.result,
      user: {
        id: @record.user.id,
        display_name: @record.user.display_name,
        starknet_address: @record.user.starknet_address
      }
    }
  end
end
