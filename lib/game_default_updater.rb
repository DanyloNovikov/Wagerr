# frozen_string_literal: true

module GameDefaultUpdater
  module_function

  # Persist the in-game name as the default for a given user+game pair.
  #
  # This is best-effort — failures are logged but not raised so that the
  # calling transaction (match creation, join) is never blocked by a
  # settings save failure.
  def call(user:, game:, in_game_name:)
    return unless game && in_game_name.present?

    setting = user.user_game_settings.find_or_initialize_by(game: game)
    return if setting.default_in_game_name == in_game_name

    unless setting.update(default_in_game_name: in_game_name)
      Rails.logger.warn(
        "[GameDefaultUpdater] Failed to save default for user=#{user.id} game=#{game.id}: " \
        "#{setting.errors.full_messages.join(', ')}"
      )
    end
  end
end
