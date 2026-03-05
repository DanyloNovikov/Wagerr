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

    GameDefaultUpdater.call(user: @user, game: @match.game, in_game_name: @in_game_name)
    @match.broadcast_lobby_remove
    @match.broadcast_match_content
    @match
  end
end
