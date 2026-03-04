# frozen_string_literal: true

class Matches::Creator
  def initialize(user:, game:, wager_amount_wei:, in_game_name:, token: nil, currency: nil, reserved_id: nil, deposit_tx_hash: nil, profile_data: nil, private_match: false, **_opts)
    @user = user
    @game = game
    @wager_amount_wei = wager_amount_wei
    @in_game_name = in_game_name
    @token = token || Token.available.find_by(code: currency || "STRK")
    @reserved_id = reserved_id
    @deposit_tx_hash = deposit_tx_hash
    @profile_data = profile_data || {}
    @private_match = private_match
  end

  def call
    MatchCreationValidator.new.validate!(
      user: @user,
      game_slug: @game,
      token: @token,
      wager_amount: @wager_amount_wei,
      in_game_name: @in_game_name
    )

    ActiveRecord::Base.transaction do
      attrs = {
        game: @game,
        wager_amount_wei: @wager_amount_wei,
        token: @token,
        private: @private_match
      }
      attrs[:id] = @reserved_id.to_i if @reserved_id.present?
      attrs[:invite_code] = Match.generate_unique_invite_code if @private_match

      match = Match.create!(attrs)

      mp = MatchPlayer.create!(
        match: match,
        user: @user,
        role: "creator",
        in_game_name: @in_game_name,
        deposited: @deposit_tx_hash.present?,
        deposit_tx_hash: @deposit_tx_hash,
        profile_data: @profile_data
      )

      # Confirm deposit on-chain if tx_hash provided
      if @deposit_tx_hash.present?
        ConfirmDepositJob.perform_later(match.id, @user.id, @deposit_tx_hash)
      end

      # Auto-update game default if in-game name changed
      update_game_default

      match
    end.tap do |match|
      match.broadcast_lobby_prepend if @deposit_tx_hash.present?
    end
  end

  private

  def update_game_default
    return unless @game && @in_game_name.present?

    setting = @user.user_game_settings.find_or_initialize_by(game: @game)
    return if setting.default_in_game_name == @in_game_name

    setting.update(default_in_game_name: @in_game_name)
  end
end
