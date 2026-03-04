# frozen_string_literal: true

class Matches::Joiner
  def initialize(user:, match:, in_game_name:, profile_data: nil)
    @user = user
    @match = match
    @in_game_name = in_game_name
    @profile_data = profile_data || {}
  end

  def call
    MatchJoinValidator.new.validate!(
      user: @user,
      match: @match,
      in_game_name: @in_game_name
    )

    ActiveRecord::Base.transaction do
      match = Match.lock.find(@match.id)

      MatchPlayer.create!(
        match: match,
        user: @user,
        role: "challenger",
        in_game_name: @in_game_name,
        profile_data: @profile_data
      )

      match.join_match!
      @match = match
    end

    update_game_default
    @match.broadcast_lobby_remove
    broadcast_update
    @match
  end

  private

  def update_game_default
    return unless @match.game && @in_game_name.present?

    setting = @user.user_game_settings.find_or_initialize_by(game: @match.game)
    return if setting.default_in_game_name == @in_game_name

    setting.update(default_in_game_name: @in_game_name)
  end

  def broadcast_update
    @match.broadcast_replace_to(
      "match_#{@match.id}",
      target: "match_content",
      partial: "matches/match_content",
      locals: { match: @match.reload }
    )
  end
end
