# frozen_string_literal: true

class MatchSerializer < BaseSerializer
  # viewer: the User requesting the serialization, or nil for unauthenticated.
  # The invite_code is only emitted when the viewer is a participant (creator or
  # challenger) of the match.  All other callers receive nil, preventing
  # enumeration of codes by third parties.
  def initialize(record, viewer: nil)
    super(record)
    @viewer = viewer
  end

  def as_json
    {
      id: @record.id,
      slug: @record.slug,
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
      players: MatchPlayerSerializer.many(@record.match_players),
      private: @record.private?,
      invite_code: viewer_is_participant? ? @record.invite_code : nil,
      opponent_restrictions: @record.opponent_restrictions
    }
  end

  private

  def viewer_is_participant?
    return false unless @viewer && @record.invite_code.present?

    @record.match_players.any? { |mp| mp.user_id == @viewer.id }
  end
end
