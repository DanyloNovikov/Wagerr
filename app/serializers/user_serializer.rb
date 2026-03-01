# frozen_string_literal: true

class UserSerializer < BaseSerializer
  # Compact version for nested use (inside match players, auth responses)
  def as_json
    {
      id: @record.id,
      starknet_address: @record.starknet_address,
      nickname: @record.nickname,
      display_name: @record.display_name,
      trust_score: @record.trust_score
    }
  end

  # Full version for /me endpoint
  def full
    defaults = @record.user_game_settings.includes(:game).each_with_object({}) do |s, h|
      h[s.game.slug] = s.default_in_game_name
    end

    as_json.merge(
      matches_won: @record.matches_won,
      matches_lost: @record.matches_lost,
      matches_drawn: @record.matches_drawn,
      avatar_url: avatar_url,
      game_defaults: defaults
    )
  end

  private

  def avatar_url
    return nil unless @record.avatar.attached?

    Rails.application.routes.url_helpers.rails_blob_url(@record.avatar, only_path: true)
  end
end
