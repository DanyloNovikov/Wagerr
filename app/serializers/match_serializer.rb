# frozen_string_literal: true

class MatchSerializer < BaseSerializer
  def as_json
    {
      id: @record.id,
      status: @record.status,
      wager_display: @record.wager_display,
      wager_amount_wei: @record.wager_amount_wei,
      currency: @record.token&.code,
      token: @record.token ? TokenSerializer.new(@record.token).as_json : nil,
      commission_rate: @record.commission_rate,
      created_at: @record.created_at,
      game: {
        name: @record.game.name,
        slug: @record.game.slug
      },
      players: MatchPlayerSerializer.many(@record.match_players)
    }
  end
end
