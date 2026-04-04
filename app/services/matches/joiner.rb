# frozen_string_literal: true

class Matches::Joiner
  def initialize(user:, match:, in_game_name:, profile_data: nil, deposit_tx_hash: nil, invite_code: nil)
    @user = user
    @match = match
    @in_game_name = in_game_name
    @profile_data = profile_data || {}
    @deposit_tx_hash = deposit_tx_hash
    @invite_code = invite_code
  end

  def call
    if @match.private? && @match.invite_code != @invite_code
      raise ::BaseValidator::ValidationError.new({ general: "Invalid invite code for this private match" })
    end

    ActiveRecord::Base.transaction do
      match = Match.lock.find(@match.id)

      MatchJoinValidator.new.validate!(
        user: @user,
        match: match,
        in_game_name: @in_game_name,
        profile_data: @profile_data
      )

      MatchPlayer.create!(
        match: match,
        user: @user,
        role: "challenger",
        in_game_name: @in_game_name,
        profile_data: @profile_data,
        deposit_tx_hash: @deposit_tx_hash
      )

      match.join_match!
      @match = match
    rescue AASM::InvalidTransition
      raise ::BaseValidator::ValidationError.new({ general: "This match was just joined by another player" })
    end

    ConfirmDepositJob.perform_later(@match.id, @user.id, @deposit_tx_hash) if @deposit_tx_hash.present?

    begin
      GameDefaultUpdater.call(user: @user, game: @match.game, in_game_name: @in_game_name)
    rescue StandardError => e
      Rails.logger.warn("[Joiner] GameDefaultUpdater failed for match #{@match.id}: #{e.message}")
    ensure
      @match.broadcast_lobby_remove
      @match.broadcast_match_content
    end

    @match
  end
end
